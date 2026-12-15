import AppKit
import QuartzCore

/// A brief confetti burst that falls from the status item. Click-through, auto-closes.
@MainActor
enum Confetti {
    private static var windows: [NSWindow] = []

    static func burst(from button: NSStatusBarButton?, major: Bool) {
        guard let button, let buttonWindow = button.window, let screen = buttonWindow.screen ?? NSScreen.main else { return }
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let width: CGFloat = major ? 900 : 520
        let height: CGFloat = major ? 700 : 420
        var frame = NSRect(x: anchor.midX - width / 2, y: anchor.minY - height, width: width, height: height)
        frame.origin.x = min(max(frame.minX, screen.frame.minX), screen.frame.maxX - width)

        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false

        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        window.contentView = view

        let emitter = CAEmitterLayer()
        emitter.frame = view.bounds
        emitter.emitterPosition = CGPoint(x: anchor.midX - frame.minX, y: frame.height - 4)
        emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: 40, height: 1)
        emitter.birthRate = 1

        let colors: [NSColor] = [.systemPink, .systemYellow, .systemGreen, .systemBlue, .systemOrange, .systemPurple, .systemTeal]
        emitter.emitterCells = colors.flatMap { color in
            [confettiCell(color: color, shape: .rect, major: major),
             confettiCell(color: color, shape: .circle, major: major)]
        }
        view.layer?.addSublayer(emitter)
        window.orderFrontRegardless()
        windows.append(window)

        // Burst, then stop emitting and let pieces fall away.
        DispatchQueue.main.asyncAfter(deadline: .now() + (major ? 0.9 : 0.35)) { emitter.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + (major ? 5.5 : 3.5)) {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.6
                window.animator().alphaValue = 0
            }, completionHandler: {
                MainActor.assumeIsolated {
                    window.orderOut(nil)
                    windows.removeAll { $0 === window }
                }
            })
        }
    }

    private enum Shape { case rect, circle }

    private static func confettiCell(color: NSColor, shape: Shape, major: Bool) -> CAEmitterCell {
        let c = CAEmitterCell()
        c.contents = image(shape)
        c.color = color.cgColor
        c.birthRate = major ? 22 : 14
        c.lifetime = major ? 6 : 4
        c.velocity = major ? 260 : 190
        c.velocityRange = 120
        c.emissionLongitude = -.pi / 2          // downward (layer y is up)
        c.emissionRange = major ? .pi / 2.2 : .pi / 3
        c.yAcceleration = -260
        c.spin = 3
        c.spinRange = 8
        c.scale = 0.9
        c.scaleRange = 0.4
        c.alphaSpeed = major ? -0.18 : -0.25
        return c
    }

    private static func image(_ shape: Shape) -> CGImage? {
        let size = shape == .rect ? CGSize(width: 10, height: 5) : CGSize(width: 6, height: 6)
        let img = NSImage(size: size, flipped: false) { r in
            NSColor.white.setFill()
            if shape == .rect { r.fill() } else { NSBezierPath(ovalIn: r).fill() }
            return true
        }
        return img.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}
