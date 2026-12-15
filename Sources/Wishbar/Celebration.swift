import AVFoundation
import Foundation

/// How a batch of N new wishlists is turned into a payout.
///
/// - Up to 8: one tick per wishlist.
/// - Beyond that the tick count grows logarithmically (8 + 4·log2(N/8)), capped at 24,
///   so 20 → 13 ticks, 100 → 22, 1,000 → 24.
/// - Ticks speed up and climb in pitch (a semitone each, up to an octave), like a
///   slot machine paying out.
/// - `jackpotAt` or more (default 10) ends with the jackpot sound, louder for bigger batches.
struct CelebrationPlan {
    let count: Int
    let ticks: Int
    let intervals: [Double]      // delay before each tick (the first is ignored)
    let semitones: [Float]
    let jackpot: Bool
    let jackpotVolume: Float

    init(count n: Int, jackpotAt: Int? = 10) {
        count = n
        let ticks = n <= 8 ? max(n, 1) : min(24, 8 + Int((4 * log2(Double(n) / 8)).rounded()))
        self.ticks = ticks
        // Start relaxed, accelerate toward a fast roll.
        let slow = 0.17, fast = ticks > 12 ? 0.065 : 0.09
        intervals = (0..<ticks).map { i in
            let t = ticks > 1 ? Double(i) / Double(ticks - 1) : 0
            return slow + (fast - slow) * (1 - pow(1 - t, 2))
        }
        semitones = (0..<ticks).map { Float(min($0, 12)) }
        jackpot = jackpotAt.map { n >= $0 } ?? false
        jackpotVolume = n >= 100 ? 1.0 : (n >= 30 ? 0.85 : 0.7)
    }

    /// Seconds from the start of the celebration to each tick.
    var tickTimes: [Double] {
        var t = 0.0
        return intervals.enumerated().map { i, d in
            if i > 0 { t += d }
            return t
        }
    }
}

enum Sound: String, CaseIterable {
    case tick, jackpot, milestone, milestoneMajor = "milestone-major"
}

@MainActor
final class SoundPlayer {
    private let engine = AVAudioEngine()
    /// Voice 0 is reserved for long finale sounds so rapid ticks never cut them off.
    private var voices: [(player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)] = []
    private var nextVoice = 0
    private var buffers: [Sound: AVAudioPCMBuffer] = [:]
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    private var currentRun: Task<Void, Never>?

    var masterVolume: Float = 0.8 {
        didSet { engine.mainMixerNode.outputVolume = masterVolume }
    }
    private let tickVolume: Float = 0.55

    init() {
        for _ in 0..<10 {
            let p = AVAudioPlayerNode(), v = AVAudioUnitVarispeed()
            engine.attach(p); engine.attach(v)
            engine.connect(p, to: v, format: format)
            engine.connect(v, to: engine.mainMixerNode, format: format)
            voices.append((p, v))
        }
        engine.mainMixerNode.outputVolume = masterVolume
        for s in Sound.allCases { buffers[s] = Self.load(s, format: format) }
    }

    private static func load(_ sound: Sound, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav", subdirectory: "Sounds"),
              let file = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buf)) != nil,
              buf.format == format
        else {
            NSLog("Wishbar: couldn't load sound \(sound.rawValue)")
            return nil
        }
        return buf
    }

    func play(_ sound: Sound, semitones: Float = 0, volume: Float = 1, finale: Bool = false) {
        guard let buf = buffers[sound] else { return }
        if !engine.isRunning {
            do { try engine.start() } catch { NSLog("Wishbar: audio engine failed: \(error)"); return }
        }
        let voice: (player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)
        if finale {
            voice = voices[0]
        } else {
            nextVoice = nextVoice % (voices.count - 1) + 1
            voice = voices[nextVoice]
        }
        voice.player.stop()
        voice.speed.rate = pow(2, semitones / 12)
        voice.player.volume = volume
        voice.player.scheduleBuffer(buf, at: nil)
        voice.player.play()
    }

    /// Runs the plan's timeline, calling `onTick(i)` (1-based) on each tick so the
    /// counter can roll up in sync. With `silent`, the timing and callbacks still run.
    /// `finale` replaces the plan's jackpot; nil with `allowJackpot == false` plays neither.
    func celebrate(_ plan: CelebrationPlan,
                   silent: Bool,
                   finale: (sound: Sound, volume: Float)?,
                   onTick: @escaping @MainActor (Int) -> Void) async {
        currentRun?.cancel()
        let run = Task { @MainActor in
            for i in 0..<plan.ticks {
                if Task.isCancelled { return }
                if i > 0 { try? await Task.sleep(for: .seconds(plan.intervals[i])) }
                if !silent { play(.tick, semitones: plan.semitones[i], volume: tickVolume) }
                onTick(i + 1)
            }
            guard !Task.isCancelled else { return }
            if let finale {
                try? await Task.sleep(for: .seconds(0.15))
                if !silent { play(finale.sound, volume: finale.volume, finale: true) }
            } else if plan.jackpot {
                try? await Task.sleep(for: .seconds(0.12))
                if !silent { play(.jackpot, volume: plan.jackpotVolume, finale: true) }
            }
        }
        currentRun = run
        await run.value
    }
}
