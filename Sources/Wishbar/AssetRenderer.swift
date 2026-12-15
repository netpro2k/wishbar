#if DEBUG
import AppKit
import SwiftUI

/// Debug-only: renders the README / app icon artwork from the real views.
/// Run via `scripts/render-assets.sh`, which then encodes GIF/MP4/ICNS with ffmpeg.
@MainActor
enum AssetRenderer {
    static func run(outputDir out: URL) {
        Keychain.isEnabled = false
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let wallpaper = Wallpaper.load()

        // App icon + hero banner.
        write(renderSwiftUI(AppIconView(), size: CGSize(width: 1024, height: 1024), scale: 1), to: out.appendingPathComponent("icon-1024.png"))
        let iconImage = renderSwiftUI(AppIconView(), size: CGSize(width: 1024, height: 1024), scale: 1)
        if let iconImage { NSApp.applicationIconImage = NSImage(cgImage: iconImage, size: NSSize(width: 512, height: 512)) }
        write(renderSwiftUI(HeroView(icon: iconImage.map { NSImage(cgImage: $0, size: .zero) }),
                            size: CGSize(width: 1280, height: 420), scale: 2),
              to: out.appendingPathComponent("hero.png"))

        // Popover + settings, light and dark, composited onto a desktop.
        for dark in [false, true] {
            let suffix = dark ? "dark" : "light"
            let model = demoModel()
            let popover = PopoverView(model: model, openSettings: {}, quit: {})
            if let content = snapshot(popover, dark: dark) {
                write(Composer.popoverShot(content: content, wallpaper: wallpaper, dark: dark, displayed: model.displayed ?? 0),
                      to: out.appendingPathComponent("popover-\(suffix).png"))
            }
            // A background process can't draw switches in their active state, so stand in a lookalike.
            let settings = SettingsView(prefs: model.prefs, model: model, fitAllContent: true).toggleStyle(ActiveSwitchStyle())
            if let content = snapshot(settings, dark: dark) {
                write(Composer.windowShot(content: content, title: "Wishbar Settings", wallpaper: wallpaper, dark: dark),
                      to: out.appendingPathComponent("settings-\(suffix).png"))
            }
        }

        // Menu bar celebration animation frames + audio timeline.
        MenuBarAnimation.render(to: out.appendingPathComponent("frames", isDirectory: true), wallpaper: wallpaper)
        print("Rendered assets to \(out.path)")
    }

    static func demoModel() -> AppModel {
        let defaults = UserDefaults(suiteName: "wishbar-readme-demo")!
        defaults.removePersistentDomain(forName: "wishbar-readme-demo")
        let prefs = Preferences(defaults: defaults)
        prefs.appID = 5691830
        let model = AppModel(prefs: prefs)
        model.hasAPIKey = true
        model.appName = "Loose Ends: A Space Station Wiring Game"
        // A plausible month: steady trickle with a couple of festival/announcement spikes.
        let shape = [14, 11, 9, 12, 18, 16, 13, 10, 9, 15, 22, 61, 148, 93, 47, 33, 28, 24, 19, 21, 17, 15, 26, 31, 22, 18, 16, 20, 24, 11]
        var days: [String: DaySummary] = [:]
        for (i, adds) in shape.reversed().enumerated() {
            days[Dates.daysAgo(i)] = DaySummary(adds: adds + 2, deletes: 2, purchases: 0, gifts: 0)
        }
        model.days = days
        model.total = 2431
        model.displayed = 2431
        model.lastUpdated = Date().addingTimeInterval(-120)
        return model
    }

    // MARK: - Rendering helpers

    static func renderSwiftUI<V: View>(_ view: V, size: CGSize, scale: CGFloat) -> CGImage? {
        let r = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        r.scale = scale
        return r.cgImage
    }

    /// Snapshots an AppKit-hosted SwiftUI view (so real controls render) at 2x.
    static func snapshot<V: View>(_ view: V, dark: Bool) -> CGImage? {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        host.appearance = appearance
        let size = host.fittingSize
        host.frame = CGRect(origin: .zero, size: size)
        // A key window, so controls render in their active (accent-colored) state.
        let window = KeyableWindow(contentRect: CGRect(x: -4000, y: -4000, width: size.width, height: size.height),
                                   styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        host.layoutSubtreeIfNeeded()
        host.display()
        defer { window.orderOut(nil) }

        let w = Int(size.width * 2), h = Int(size.height * 2)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep.cgImage
    }

    static func write(_ image: CGImage?, to url: URL) {
        guard let image else { print("render failed: \(url.lastPathComponent)"); return }
        let rep = NSBitmapImageRep(cgImage: image)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}

private final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

/// Mimics the active-window macOS switch (used only for README renders).
private struct ActiveSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? Color.accentColor : Color.secondary.opacity(0.25))
                    .frame(width: 26, height: 15)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 0.5, y: 0.5)
                    .frame(width: 13, height: 13)
                    .padding(1)
            }
        } label: {
            configuration.label
        }
    }
}

// MARK: - Artwork views

struct AppIconView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.11, blue: 0.47),
                                              Color(red: 0.85, green: 0.25, blue: 0.50),
                                              Color(red: 1.0, green: 0.62, blue: 0.40)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 6)
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 20, y: 12)

            Image(systemName: "heart.fill")
                .font(.system(size: 420, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [.white, Color(red: 1.0, green: 0.86, blue: 0.9)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(red: 0.5, green: 0.05, blue: 0.25).opacity(0.55), radius: 24, y: 14)
                .offset(y: 18)

            sparkle(size: 120, x: 250, y: -250)
            sparkle(size: 70, x: 310, y: -130)
            sparkle(size: 60, x: -285, y: 245)
        }
        .frame(width: 1024, height: 1024)
    }

    private func sparkle(size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.95, blue: 0.6), Color(red: 1, green: 0.75, blue: 0.2)],
                                            startPoint: .top, endPoint: .bottom))
            .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            .offset(x: x, y: y)
    }
}

struct HeroView: View {
    let icon: NSImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.09, green: 0.06, blue: 0.18), Color(red: 0.22, green: 0.08, blue: 0.30)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            ConfettiField(seed: 7)
                .opacity(0.5)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.3),
                                             .init(color: .black.opacity(0.15), location: 0.42),
                                             .init(color: .black.opacity(0.15), location: 0.9), .init(color: .black, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
            HStack(spacing: 44) {
                if let icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 250, height: 250)
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Wishbar")
                        .font(.system(size: 96, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Your Steam wishlists, live in the menu bar.\nA little jackpot every time someone hits ♥ Wishlist.")
                        .font(.system(size: 30, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineSpacing(4)
                }
            }
        }
    }
}

/// Deterministic scattered confetti for static artwork.
struct ConfettiField: View {
    let seed: UInt64

    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRNG(seed: seed)
            let colors: [Color] = [.pink, .yellow, .green, .blue, .orange, .purple, .teal]
            for _ in 0..<120 {
                let x = CGFloat.random(in: 0...size.width, using: &rng)
                let y = CGFloat.random(in: 0...size.height, using: &rng)
                let angle = Angle.degrees(Double.random(in: 0...360, using: &rng))
                let color = colors.randomElement(using: &rng)!
                var c = ctx
                c.translateBy(x: x, y: y)
                c.rotate(by: angle)
                let rect = Bool.random(using: &rng) ? CGRect(x: -8, y: -4, width: 16, height: 8) : CGRect(x: -5, y: -5, width: 10, height: 10)
                c.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color.opacity(Double.random(in: 0.3...0.9, using: &rng))))
            }
        }
    }
}

struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Desktop compositing

enum Wallpaper {
    /// A soft, blurred desktop made from the Loose Ends capsule art.
    static func load() -> CGImage? {
        let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/images/loose-ends-capsule.jpg")
        guard let ci = CIImage(contentsOf: url) else { return nil }
        let blurred = ci.clampedToExtent()
            .applyingGaussianBlur(sigma: 18)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.15, kCIInputBrightnessKey: -0.06])
            .cropped(to: ci.extent)
        return CIContext().createCGImage(blurred, from: ci.extent)
    }
}

/// Draws fake-but-faithful desktop chrome around rendered content (2x pixel scale).
@MainActor
enum Composer {
    static let scale: CGFloat = 2
    static let menuBarHeight: CGFloat = 30

    static func makeContext(width: CGFloat, height: CGFloat) -> CGContext {
        let ctx = CGContext(data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        // Flip to top-left origin, in points.
        ctx.translateBy(x: 0, y: height * scale)
        ctx.scaleBy(x: scale, y: -scale)
        return ctx
    }

    static func withNSContext(_ ctx: CGContext, _ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        body()
        NSGraphicsContext.restoreGraphicsState()
    }

    static func drawWallpaper(_ ctx: CGContext, _ wallpaper: CGImage?, in rect: CGRect) {
        guard let wallpaper else {
            ctx.setFillColor(NSColor.systemIndigo.cgColor); ctx.fill(rect); return
        }
        // Aspect-fill, drawn upright in our flipped context.
        let iw = CGFloat(wallpaper.width), ih = CGFloat(wallpaper.height)
        let s = max(rect.width / iw, rect.height / ih)
        let dw = iw * s, dh = ih * s
        let dest = CGRect(x: rect.midX - dw / 2, y: rect.midY - dh / 2, width: dw, height: dh)
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.translateBy(x: 0, y: dest.maxY + dest.minY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(wallpaper, in: dest)
        ctx.restoreGState()
    }

    static func drawImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: 0, y: rect.maxY + rect.minY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: rect)
        ctx.restoreGState()
    }

    /// Draws the menu bar; returns the frame of the Wishbar item (for anchoring).
    @discardableResult
    static func drawMenuBar(_ ctx: CGContext, width: CGFloat, dark: Bool, itemTitle: NSAttributedString,
                            highlighted: Bool = false) -> CGRect {
        let bar = CGRect(x: 0, y: 0, width: width, height: menuBarHeight)
        ctx.setFillColor((dark ? NSColor.black.withAlphaComponent(0.38) : NSColor.white.withAlphaComponent(0.42)).cgColor)
        ctx.fill(bar)
        let fg: NSColor = dark ? .white : .black
        let font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
        var itemFrame = CGRect.zero

        withNSContext(ctx) {
            // Left: app menus.
            var x: CGFloat = 16
            symbol("apple.logo", size: 15, color: fg).draw(in: CGRect(x: x, y: 7, width: 14, height: 16))
            x += 34
            for (i, title) in ["Finder", "File", "Edit", "View", "Go", "Window", "Help"].enumerated() {
                let s = NSAttributedString(string: title, attributes: [
                    .font: i == 0 ? NSFont.systemFont(ofSize: 13.5, weight: .bold) : font, .foregroundColor: fg,
                ])
                s.draw(at: CGPoint(x: x, y: 6.5))
                x += s.size().width + 20
                if x > width * 0.36 { break }
            }

            // Right: clock, control center, wifi, battery, then Wishbar.
            var right = width - 14
            let clock = NSAttributedString(string: "Mon Dec 14  9:41 AM", attributes: [.font: font, .foregroundColor: fg])
            right -= clock.size().width
            clock.draw(at: CGPoint(x: right, y: 6.5))
            for name in ["switch.2", "wifi", "battery.75percent"] {
                let img = symbol(name, size: 14, color: fg)
                let w = img.size.width
                right -= 18 + w
                img.draw(in: CGRect(x: right, y: (menuBarHeight - img.size.height) / 2, width: w, height: img.size.height))
            }

            // Wishbar item: heart + title, right-aligned like a real status item.
            let heart = symbol("heart.fill", size: 13, color: fg)
            let titleColored = NSMutableAttributedString(attributedString: itemTitle)
            titleColored.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: titleColored.length)) { v, r, _ in
                if v == nil { titleColored.addAttribute(.foregroundColor, value: fg, range: r) }
            }
            let tw = titleColored.size().width
            right -= 20 + tw + heart.size.width
            itemFrame = CGRect(x: right - 7, y: 3, width: heart.size.width + tw + 14, height: menuBarHeight - 6)
            if highlighted {
                ctx.setFillColor(fg.withAlphaComponent(0.16).cgColor)
                ctx.addPath(CGPath(roundedRect: itemFrame, cornerWidth: 5, cornerHeight: 5, transform: nil))
                ctx.fillPath()
            }
            heart.draw(in: CGRect(x: right, y: (menuBarHeight - heart.size.height) / 2, width: heart.size.width, height: heart.size.height))
            titleColored.draw(at: CGPoint(x: right + heart.size.width, y: 6.5))
        }
        return itemFrame
    }

    static func symbol(_ name: String, size: CGFloat, color: NSColor) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
            .applying(.init(paletteColors: [color]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) ?? NSImage()
    }

    static func statusTitle(count: Int, flash: Int? = nil, milestone: Int? = nil) -> NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .medium)
        let s = NSMutableAttributedString(string: " " + Format.number(count), attributes: [.font: font])
        if let milestone {
            s.append(NSAttributedString(string: "  🎉 \(Format.number(milestone))!", attributes: [
                .font: NSFont.systemFont(ofSize: 13.5, weight: .bold), .foregroundColor: NSColor(Theme.accent),
            ]))
        } else if let flash {
            s.append(NSAttributedString(string: "  +\(Format.number(flash))", attributes: [
                .font: font, .foregroundColor: NSColor.systemGreen,
            ]))
        }
        return s
    }

    static func shadowed(_ ctx: CGContext, radius: CGFloat = 28, opacity: CGFloat = 0.35, _ body: () -> Void) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: radius, color: NSColor.black.withAlphaComponent(opacity).cgColor)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        body()
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    static func popoverShot(content: CGImage, wallpaper: CGImage?, dark: Bool, displayed: Int) -> CGImage? {
        let cw = CGFloat(content.width) / scale, ch = CGFloat(content.height) / scale
        let width: CGFloat = 760, height = menuBarHeight + 14 + ch + 60
        let ctx = makeContext(width: width, height: height)
        drawWallpaper(ctx, wallpaper, in: CGRect(x: 0, y: 0, width: width, height: height))
        let item = drawMenuBar(ctx, width: width, dark: dark, itemTitle: statusTitle(count: displayed), highlighted: true)

        let panel = CGRect(x: min(item.midX - cw / 2, width - cw - 12), y: menuBarHeight + 10, width: cw, height: ch)
        let path = CGPath(roundedRect: panel, cornerWidth: 12, cornerHeight: 12, transform: nil)
        shadowed(ctx) {
            ctx.addPath(path); ctx.clip()
            drawImage(ctx, content, in: panel)
        }
        ctx.addPath(path)
        ctx.setStrokeColor((dark ? NSColor.white.withAlphaComponent(0.12) : NSColor.black.withAlphaComponent(0.12)).cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()
        return ctx.makeImage()
    }

    static func windowShot(content: CGImage, title: String, wallpaper: CGImage?, dark: Bool) -> CGImage? {
        let cw = CGFloat(content.width) / scale, ch = CGFloat(content.height) / scale
        let titleBar: CGFloat = 32, margin: CGFloat = 48
        let width = cw + margin * 2, height = ch + titleBar + margin * 2
        let ctx = makeContext(width: width, height: height)
        drawWallpaper(ctx, wallpaper, in: CGRect(x: 0, y: 0, width: width, height: height))

        let frame = CGRect(x: margin, y: margin, width: cw, height: ch + titleBar)
        let path = CGPath(roundedRect: frame, cornerWidth: 12, cornerHeight: 12, transform: nil)
        let bg: NSColor = dark ? NSColor(white: 0.17, alpha: 1) : NSColor(white: 0.93, alpha: 1)
        shadowed(ctx, radius: 36, opacity: 0.45) {
            ctx.addPath(path); ctx.clip()
            ctx.setFillColor(bg.cgColor); ctx.fill(frame)
            drawImage(ctx, content, in: CGRect(x: frame.minX, y: frame.minY + titleBar, width: cw, height: ch))
        }
        withNSContext(ctx) {
            for (i, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
                color.setFill()
                NSBezierPath(ovalIn: CGRect(x: frame.minX + 14 + CGFloat(i) * 20, y: frame.minY + 10, width: 12, height: 12)).fill()
            }
            let t = NSAttributedString(string: title, attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: dark ? NSColor.white.withAlphaComponent(0.85) : NSColor.black.withAlphaComponent(0.8),
            ])
            t.draw(at: CGPoint(x: frame.midX - t.size().width / 2, y: frame.minY + 8))
        }
        ctx.addPath(path)
        ctx.setStrokeColor((dark ? NSColor.white.withAlphaComponent(0.14) : NSColor.black.withAlphaComponent(0.14)).cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()
        return ctx.makeImage()
    }
}

// MARK: - Menu bar celebration animation

@MainActor
enum MenuBarAnimation {
    static let fps = 30.0
    static let size = CGSize(width: 760, height: 300)

    struct Scene {
        let start: Double
        let from: Int
        let to: Int
        var plan: CelebrationPlan { CelebrationPlan(count: to - from) }
        var milestone: Milestone? { Milestone.crossed(from: from, to: to) }
        var tickTimes: [Double] { plan.tickTimes.map { start + $0 } }
        var finaleTime: Double? {
            if milestone != nil || plan.jackpot { return tickTimes.last! + 0.15 }
            return nil
        }
        var end: Double { (finaleTime ?? tickTimes.last!) }
    }

    // A small payout, then a big batch that crosses a major milestone.
    static let scenes = [
        Scene(start: 0.6, from: 2478, to: 2481),
        Scene(start: 3.0, from: 2481, to: 2502),
    ]
    static let duration = 10.5

    static func render(to dir: URL, wallpaper: CGImage?) {
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var confetti: ConfettiSim?
        let frameCount = Int(duration * fps)
        for f in 0..<frameCount {
            let t = Double(f) / fps
            let ctx = Composer.makeContext(width: size.width, height: size.height)
            Composer.drawWallpaper(ctx, wallpaper, in: CGRect(origin: .zero, size: size))
            let item = Composer.drawMenuBar(ctx, width: size.width, dark: true, itemTitle: title(at: t))

            if confetti == nil, let s = scenes.last, let ft = s.finaleTime, t >= ft {
                confetti = ConfettiSim(origin: CGPoint(x: item.midX, y: Composer.menuBarHeight), major: s.milestone?.isMajor ?? false, startTime: ft)
            }
            confetti?.draw(in: ctx, at: t)
            Composer.write(ctx.makeImage(), to: dir.appendingPathComponent(String(format: "f%04d.png", f)))
        }

        // Audio timeline for the MP4 soundtrack.
        var events: [[String: Any]] = []
        for s in scenes {
            for (i, time) in s.tickTimes.enumerated() {
                events.append(["sound": "tick", "time": time, "semitones": s.plan.semitones[i], "volume": 0.55])
            }
            if let ft = s.finaleTime {
                if let m = s.milestone {
                    events.append(["sound": m.isMajor ? "milestone-major" : "milestone", "time": ft, "semitones": 0, "volume": m.isMajor ? 1.0 : 0.9])
                } else {
                    events.append(["sound": "jackpot", "time": ft, "semitones": 0, "volume": Double(s.plan.jackpotVolume)])
                }
            }
        }
        let json = try? JSONSerialization.data(withJSONObject: ["fps": fps, "duration": duration, "events": events], options: .prettyPrinted)
        try? json?.write(to: dir.appendingPathComponent("timeline.json"))
    }

    /// The status item title at time t, mirroring AppModel.celebrate.
    static func title(at t: Double) -> NSAttributedString {
        var count = scenes[0].from
        var flash: Int?
        var banner: Int?
        for s in scenes where t >= s.start {
            let delta = s.to - s.from
            let ticked = s.tickTimes.filter { $0 <= t }.count
            count = s.from + Int((Double(delta) * Double(ticked) / Double(s.plan.ticks)).rounded())
            flash = delta
            banner = nil
            if t >= s.end {
                count = s.to
                banner = s.milestone?.value
            }
        }
        return Composer.statusTitle(count: count, flash: flash, milestone: banner)
    }
}

extension Composer {
    static func write(_ image: CGImage?, to url: URL) { AssetRenderer.write(image, to: url) }
}

/// Deterministic particle sim mirroring the CAEmitter settings in `Confetti`.
struct ConfettiSim {
    struct Particle {
        var p0: CGPoint, v: CGVector, born: Double, life: Double
        var color: NSColor, isRect: Bool, spin: Double, angle0: Double, scale: CGFloat
    }
    let particles: [Particle]
    let startTime: Double
    let major: Bool

    init(origin: CGPoint, major: Bool, startTime: Double) {
        self.major = major
        self.startTime = startTime
        var rng = SeededRNG(seed: 42)
        let colors: [NSColor] = [.systemPink, .systemYellow, .systemGreen, .systemBlue, .systemOrange, .systemPurple, .systemTeal]
        let emitDuration = major ? 0.9 : 0.35
        let rate = Double(colors.count * 2) * (major ? 22 : 14)
        let count = Int(rate * emitDuration)
        let spread = major ? Double.pi / 2.2 : Double.pi / 3
        var ps: [Particle] = []
        for i in 0..<count {
            let speed = (major ? 260.0 : 190.0) + Double.random(in: -60...60, using: &rng)
            let angle = Double.pi / 2 + Double.random(in: -spread...spread, using: &rng) // downward in flipped coords
            ps.append(Particle(
                p0: CGPoint(x: origin.x + CGFloat.random(in: -20...20, using: &rng), y: origin.y),
                v: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                born: Double(i) / rate,
                life: major ? 6 : 4,
                color: colors[i % colors.count],
                isRect: i % 2 == 0,
                spin: 3 + Double.random(in: -4...4, using: &rng),
                angle0: Double.random(in: 0...(2 * .pi), using: &rng),
                scale: 0.9 + CGFloat.random(in: -0.2...0.2, using: &rng)
            ))
        }
        particles = ps
    }

    func draw(in ctx: CGContext, at t: Double) {
        let local = t - startTime
        let fadeStart = major ? 5.5 : 3.5
        let windowAlpha = local < fadeStart ? 1 : max(0, 1 - (local - fadeStart) / 0.6)
        guard windowAlpha > 0 else { return }
        let gravity = 260.0
        let alphaSpeed = major ? 0.18 : 0.25
        for p in particles {
            let age = local - p.born
            guard age >= 0, age < p.life else { continue }
            let x = p.p0.x + p.v.dx * age
            let y = p.p0.y + p.v.dy * age + 0.5 * gravity * age * age
            let alpha = max(0, 1 - alphaSpeed * age) * windowAlpha
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: p.angle0 + p.spin * age)
            ctx.setFillColor(p.color.withAlphaComponent(alpha).cgColor)
            let s = p.scale
            if p.isRect {
                ctx.fill(CGRect(x: -5 * s, y: -2.5 * s, width: 10 * s, height: 5 * s))
            } else {
                ctx.fillEllipse(in: CGRect(x: -3 * s, y: -3 * s, width: 6 * s, height: 6 * s))
            }
            ctx.restoreGState()
        }
    }
}
#endif
