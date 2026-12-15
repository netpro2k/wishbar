import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var prefs: Preferences
    let model: AppModel
    /// Size to fit everything (README renders) instead of scrolling in a screen-sized window.
    var fitAllContent = false

    @State private var appIDText = ""
    @State private var keyText = ""
    @State private var hasSavedKey = false
    @State private var connecting = false
    @State private var connectionMessage: (text: String, ok: Bool)?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                TextField("App ID", text: $appIDText, prompt: Text("e.g. 5691830"))
                SecureField("Financial API key", text: $keyText,
                            prompt: Text(hasSavedKey ? "Saved in Keychain" : "Paste your key"))
                HStack {
                    Link("How do I get a key?", destination: Links.financialKeyHelp)
                        .font(.callout)
                    Spacer()
                    if connecting { ProgressView().controlSize(.small) }
                    Button("Save & Connect", action: connect)
                        .keyboardShortcut(.defaultAction)
                        .disabled(connecting || Int(appIDText.trimmingCharacters(in: .whitespaces)) == nil
                                  || (keyText.isEmpty && !hasSavedKey))
                }
                if let msg = connectionMessage {
                    Label(msg.text, systemImage: msg.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(msg.ok ? .green : .orange)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Steam")
            } footer: {
                Text("Wishbar uses the key of a **Financial API Group** (Steamworks → Users & Permissions → Manage Groups). It's stored in your Keychain and only ever sent to Steam.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Updates") {
                Picker("Check for new wishlists every", selection: $prefs.pollMinutes) {
                    ForEach(Preferences.pollChoices, id: \.self) { Text("\($0) minutes").tag($0) }
                }
                .onChange(of: prefs.pollMinutes) { model.schedulePolling() }
            }

            Section {
                Toggle("Sound effects", isOn: $prefs.soundEnabled)
                LabeledContent("Volume") {
                    Slider(value: $prefs.volume, in: 0...1)
                        .frame(maxWidth: 200)
                }
                .disabled(!prefs.soundEnabled)
                Toggle(isOn: $prefs.holdWhileAway) {
                    Text("Save celebrations until I'm back")
                    Text("If you're idle or the screen is locked, wait and play them when you return.")
                }
                HStack {
                    Spacer()
                    Button("Preview Payout") { model.preview(milestone: false) }
                    Button("Preview Milestone") { model.preview(milestone: true) }
                        .disabled(prefs.milestoneMode == .off)
                }
            } header: {
                Text("Celebrations")
            }

            Section {
                Picker(selection: $prefs.payoutMinimum) {
                    ForEach(Preferences.payoutChoices, id: \.self) { n in
                        Text(n == 1 ? "Every wishlist" : "\(n)+ at once").tag(n)
                    }
                } label: {
                    Text("Play a payout for")
                    Text("Smaller batches update the count quietly.")
                }
                Picker(selection: $prefs.jackpotAt) {
                    ForEach(Preferences.jackpotChoices, id: \.self) { n in
                        Text(n == 0 ? "Never" : "\(Format.number(n))+ at once").tag(n)
                    }
                } label: {
                    Text("Jackpot")
                    Text("A bigger payout sound for a big batch.")
                }
                Picker(selection: $prefs.milestoneMode) {
                    Text("All (100, 150, 200, 250…)").tag(MilestoneRule.Mode.all)
                    Text("Major (100, 250, 500, 1,000…)").tag(MilestoneRule.Mode.major)
                    Text("Off").tag(MilestoneRule.Mode.off)
                } label: {
                    Text("Milestones")
                    Text("A fanfare and a 🎉 in the menu bar. Always celebrated, even in a quiet batch.")
                }
                Picker("Starting at", selection: $prefs.milestoneStart) {
                    ForEach(MilestoneRule.startChoices, id: \.self) { Text(Format.number($0)).tag($0) }
                }
                .disabled(prefs.milestoneMode == .off)
                Toggle("Confetti on milestones", isOn: $prefs.confettiEnabled)
                    .disabled(prefs.milestoneMode == .off)
            } header: {
                Text("Thresholds")
            } footer: {
                Text("Just launched your page? Celebrate everything. Already getting hundreds a day? Raise these so only the big moments make noise.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }

            Section {
                HStack(spacing: 12) {
                    Image(nsImage: Brand.drone ?? NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 60, height: 60)
                        .help("The drone from Loose Ends")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(["Wishbar", Bundle.main.shortVersion].compactMap { $0 }.joined(separator: " "))
                            .fontWeight(.semibold)
                        // Literal link target (markdown is parsed before interpolation, so a
                        // `\(url)` here would yield a broken link); routed via openURL below.
                        Text("Made by SOL3 Games, the team behind **[Loose Ends](wishbar://loose-ends)**.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .environment(\.openURL, OpenURLAction { _ in
                                NSWorkspace.shared.open(Links.looseEnds)
                                return .handled
                            })
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .frame(minHeight: fitAllContent ? nil : 420, idealHeight: fitAllContent ? nil : 760)
        .fixedSize(horizontal: false, vertical: fitAllContent)
        .onAppear(perform: loadFields)
    }

    private func loadFields() {
        appIDText = prefs.appID.map(String.init) ?? ""
        hasSavedKey = Keychain.readAPIKey() != nil
        keyText = ""
    }

    private func connect() {
        guard let appID = Int(appIDText.trimmingCharacters(in: .whitespaces)) else { return }
        let typed = keyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let key = typed.isEmpty ? Keychain.readAPIKey() : typed else { return }
        connecting = true
        connectionMessage = nil
        Task {
            defer { connecting = false }
            do {
                let report = try await SteamClient(apiKey: key, appID: appID).fetch(date: Dates.string(Date()))
                if !typed.isEmpty { try Keychain.saveAPIKey(typed) }
                keyText = ""
                hasSavedKey = true
                model.configure(appID: appID)
                if let since = report.appMinDate {
                    connectionMessage = ("Connected. Wishlist data since \(since).", true)
                } else {
                    connectionMessage = ("Connected, but Steam has no wishlist data for this app yet.", true)
                }
            } catch {
                connectionMessage = (error.localizedDescription, false)
            }
        }
    }
}

enum Brand {
    /// The drone from Loose Ends, shown in the About section.
    static let drone: NSImage? = {
        if let url = Bundle.main.url(forResource: "drone", withExtension: "png") { return NSImage(contentsOf: url) }
        #if DEBUG
        // Unbundled debug runs (README renders) read it from the repo.
        return NSImage(contentsOfFile: FileManager.default.currentDirectoryPath + "/Resources/drone.png")
        #else
        return nil
        #endif
    }()
}

extension Bundle {
    var shortVersion: String? { object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String }
}
