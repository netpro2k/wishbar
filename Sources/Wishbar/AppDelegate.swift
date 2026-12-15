import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = Preferences()
    private lazy var model = AppModel(prefs: prefs)
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ note: Notification) {
        // `Wishbar --set-api-key < keyfile` stores a key without the UI (e.g. for scripted setups).
        if CommandLine.arguments.contains("--set-api-key") {
            let key = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            do {
                guard !key.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                try Keychain.saveAPIKey(key)
                print("Saved Steam API key to the Keychain.")
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("Couldn't save key: \(error.localizedDescription)\n".utf8))
                exit(1)
            }
        }

        #if DEBUG
        if let i = CommandLine.arguments.firstIndex(of: "--render-assets"), i + 1 < CommandLine.arguments.count {
            AssetRenderer.run(outputDir: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            exit(0)
        }
        #endif

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let img = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: "Wishlists")
            img?.isTemplate = true
            button.image = img
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(togglePopover)
        }

        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: PopoverView(
            model: model,
            openSettings: { [weak self] in self?.showSettings() },
            quit: { NSApp.terminate(nil) }
        ))

        model.onConfetti = { [weak self] major in
            Confetti.burst(from: self?.statusItem.button, major: major)
        }
        observeStatusItem()
        model.start()

        if !model.isConfigured { showSettings() }
    }

    // MARK: - Status item

    /// Re-renders the menu bar title whenever the model values it reads change.
    private func observeStatusItem() {
        withObservationTracking {
            renderStatusItem()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeStatusItem() }
        }
    }

    private func renderStatusItem() {
        guard let button = statusItem.button else { return }
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        let countText = model.displayed.map(Format.number) ?? (model.isConfigured ? "—" : "Set up")
        let title = NSMutableAttributedString(string: " " + countText, attributes: [.font: font])

        if let m = model.milestoneBanner {
            title.append(NSAttributedString(string: "  🎉 \(Format.number(m))!", attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .bold),
                .foregroundColor: NSColor(Theme.accent),
            ]))
        } else if let flash = model.flash, flash > 0 {
            title.append(NSAttributedString(string: "  +\(Format.number(flash))", attributes: [
                .font: font, .foregroundColor: NSColor.systemGreen,
            ]))
        }
        if model.lastError != nil && !model.celebrating {
            title.append(NSAttributedString(string: " ⚠︎", attributes: [.font: font, .foregroundColor: NSColor.systemOrange]))
        }
        button.attributedTitle = title
        button.toolTip = model.lastError ?? "Wishbar"
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    // MARK: - Settings

    private func showSettings() {
        popover.performClose(nil)
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView(prefs: prefs, model: model))
            host.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: host)
            window.title = "Wishbar Settings"
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

@main
struct WishbarMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
