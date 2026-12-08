import SwiftUI

/// Settings, in a popover of its own beside the remote: a grouped form like the Mac's own
/// settings. The remote stays open and working beside it, showing each change at once.
struct SettingsView: View {
    static let width: CGFloat = 400
    /// As tall as the screen allows under the menu bar; the form scrolls the rest.
    static var height: CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 700
        return max(360, min(680, screen - 60))
    }

    @ObservedObject var model: RemoteModel
    @State private var draft = Settings()
    @State private var editing = UUID()
    @State private var check: ConnectionCheck?
    @State private var checking = false
    @State private var showingKeys = false

    private var index: Int { draft.tvs.firstIndex { $0.id == editing } ?? 0 }

    /// Server and TV changes wait for Save; everything else applies as it changes.
    /// Picking another TV counts too: Save switches to it, and Done would not.
    private var hasChanges: Bool {
        draft.url != model.settings.url || draft.token != model.settings.token
            || draft.tvs != model.settings.tvs || editing != model.settings.current.id
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                // Setting up comes first until the app can reach Home Assistant; after
                // that, the look is what changes most.
                if model.settings.client == nil {
                    welcome
                    connection
                    tvs
                    test
                    remote
                } else {
                    remote
                    tvs
                    connection
                    test
                }
                shortcuts
                general
                if let error = model.error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            // The popover's glass shows through, as in Control Center.
            .scrollContentBackground(.hidden)

            Divider()
            footer
        }
        .frame(width: Self.width, height: Self.height)
        .onAppear {
            draft = model.settings
            editing = draft.current.id
            if model.addingTV {
                model.addingTV = false
                addDraftTV()
            }
        }
    }

    // MARK: Sections

    private var connection: some View {
        Section {
            TextField("Server", text: $draft.url, prompt: Text("https://homeassistant.local:8123"))
                .autocorrectionDisabled()
            SecureField("Access token", text: $draft.token, prompt: Text("Long-lived access token"))
            if Settings.server(draft.url)?.scheme == "http" {
                Label("With http://, the token travels unencrypted. That’s fine on your own network; "
                      + "use https:// anywhere else.", systemImage: "lock.open")
                    .foregroundStyle(.secondary)
            }
            if Keychain.readFailed && draft.token.isEmpty {
                Label("macOS didn’t let TV Remote read its saved token. Paste it again, or quit "
                      + "TV Remote, reopen it and click Always Allow when macOS asks.",
                      systemImage: "key.slash")
                    .foregroundStyle(.orange)
            }
            if let page = tokenPage {
                HStack {
                    Spacer()
                    Button("Make a Token…") { NSWorkspace.shared.open(page) }
                        .help("Opens your Home Assistant profile, where long-lived tokens are made")
                }
            }
        } header: {
            Text("Home Assistant")
        } footer: {
            note("In Home Assistant, open your profile › Security › Long-lived access tokens › Create token. "
                 + "Plain http:// works only for local and Tailscale addresses.")
        }
    }

    private var tvs: some View {
        Section {
            LabeledContent("TV") {
                HStack(spacing: 6) {
                    Picker("TV", selection: $editing) {
                        ForEach(draft.tvs) { Text($0.name.isEmpty ? "Unnamed" : $0.name).tag($0.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    ControlGroup {
                        Button(action: addDraftTV) { Image(systemName: "plus") }
                            .help("Add TV")
                            .accessibilityLabel("Add TV")
                        Button(action: removeDraftTV) { Image(systemName: "minus") }
                            .help("Remove this TV")
                            .accessibilityLabel("Remove this TV")
                            .disabled(draft.tvs.count < 2)
                    }
                    .fixedSize()
                }
            }
            TextField("Name", text: tvField(\.name)).autocorrectionDisabled()
            TextField("Subtitle", text: subtitle).autocorrectionDisabled()
            TextField("Remote", text: tvField(\.remoteEntity), prompt: Text("remote.living_room_tv"))
                .autocorrectionDisabled()
            TextField("Media player", text: tvField(\.playerEntity),
                      prompt: Text("media_player.living_room_tv"))
                .autocorrectionDisabled()
        } header: {
            Text("TVs")
        } footer: {
            note("Entity IDs from the Android TV Remote integration. All TVs share one Home Assistant server.")
        }
    }

    private var remote: some View {
        Section {
            Picker("Style", selection: $model.style) {
                ForEach(WindowStyle.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("Background", selection: Binding(get: { model.background },
                                                    set: { value in withAnimation { model.background = value } })) {
                ForEach(Background.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            // Only glass has a transparency to set.
            if model.background == .glass {
                Slider(value: $model.transparency,
                       in: RemoteModel.minTransparency...RemoteModel.maxTransparency) {
                    Text("Transparency")
                } minimumValueLabel: {
                    Image(systemName: "circle.fill").help("Less")
                } maximumValueLabel: {
                    Image(systemName: "circle.dotted").help("More")
                }
                .accessibilityValue(percent(model.transparency))
                Slider(value: $model.blur, in: 0...1) {
                    Text("Blur")
                } minimumValueLabel: {
                    Image(systemName: "circle.dotted").help("Less")
                } maximumValueLabel: {
                    Image(systemName: "aqi.medium").help("More")
                }
                .accessibilityValue(percent(model.blur))
            }
            // Without a step, so the slider has no tick marks; sizes still land on 5% steps.
            Slider(value: Binding(get: { model.scale },
                                  set: { value in
                                      let size = (value * 20).rounded() / 20
                                      guard size != model.scale else { return }
                                      // Each 5% step eases into the next instead of jumping.
                                      withAnimation(.smooth(duration: 0.2)) { model.scale = size }
                                  }),
                   in: RemoteModel.minScale...RemoteModel.maxScale) {
                Text("Size")
            } minimumValueLabel: {
                Image(systemName: "textformat.size.smaller").help("Smaller")
            } maximumValueLabel: {
                Image(systemName: "textformat.size.larger").help("Larger")
            }
            .accessibilityValue(percent(model.scale))
            HStack {
                Spacer()
                Button("Restore Defaults", action: model.restoreDefaults)
            }
        } header: {
            Text("Remote")
        } footer: {
            note("Glass panel hangs the remote from the menu bar, like Control Center.")
        }
    }

    private var general: some View {
        Section("General") {
            Picker("Settings appearance", selection: Binding(get: { model.appearance }, set: { model.setAppearance($0) })) {
                ForEach(AppearanceChoice.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Launch at login",
                   isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
        }
    }

    /// Shown until the app can reach Home Assistant.
    private var welcome: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Welcome to TV Remote").font(.headline)
                Text("TV Remote controls an Android or Google TV through Home Assistant. You need:")
                VStack(alignment: .leading, spacing: 4) {
                    Label("Home Assistant, reachable from this Mac", systemImage: "house")
                    Label("Its Android TV Remote integration, set up for your TV", systemImage: "appletvremote.gen4")
                    Label("A long-lived access token", systemImage: "key")
                }
                .foregroundStyle(.secondary)
                Text("Fill in the fields below, then click Test Connection.")
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
            Link("About the Android TV Remote integration",
                 destination: URL(string: "https://www.home-assistant.io/integrations/androidtv_remote/")!)
        }
    }

    private var test: some View {
        Section {
            HStack(spacing: 10) {
                Button("Test Connection", action: testConnection)
                    .disabled(checking)
                if checking { ProgressView().controlSize(.small) }
                Spacer()
            }
            if let check, !checking {
                Label(check.message, systemImage: check.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(check.ok ? .green : .orange)
                    .fixedSize(horizontal: false, vertical: true)
                if !check.remotes.isEmpty { suggestions("Remote", check.remotes, \.remoteEntity) }
                if !check.players.isEmpty { suggestions("Media player", check.players, \.playerEntity) }
            }
        } footer: {
            note("Checks the server, the token and this TV’s two entities, without saving.")
        }
    }

    private func suggestions(_ title: String, _ ids: [String], _ path: WritableKeyPath<TV, String>) -> some View {
        Picker("Use \(title.lowercased())", selection: Binding(get: { "" }, set: { id in
            tvField(path).wrappedValue = id
            testConnection()
        })) {
            Text("Choose…").tag("")
            ForEach(ids, id: \.self) { Text($0).tag($0) }
        }
    }

    private var shortcuts: some View {
        Section {
            LabeledContent("Open remote") {
                ShortcutRecorder(shortcuts: model.openShortcut.map { [$0] } ?? [], needsCombination: true,
                                 record: model.setOpenShortcut, model: model)
            }
            if model.openShortcutTaken, let shortcut = model.openShortcut {
                Label("\(shortcut.title) is taken by another app. Record a different shortcut.",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            DisclosureGroup("Keys on the remote", isExpanded: $showingKeys) {
                ForEach(RemoteAction.allCases) { action in
                    LabeledContent(action.title) {
                        ShortcutRecorder(shortcuts: model.shortcuts(for: action),
                                         record: { model.setShortcut($0, for: action) }, model: model)
                    }
                }
                HStack {
                    Spacer()
                    Button("Restore Defaults") {
                        model.restoreDefaultKeys()
                        model.setOpenShortcut(OpenShortcut.standard)
                    }
                    .disabled(model.keysAreDefault && model.openShortcut == OpenShortcut.standard)
                }
            }
        } header: {
            Text("Keyboard Shortcuts")
        } footer: {
            note("Click a shortcut, then press the new keys; Esc cancels. Open remote works in any app and "
                 + "needs ⌃, ⌥ or ⌘. The others work while the remote is open; while typing, only those with "
                 + "⌃, ⌥ or ⌘.")
        }
    }

    private var footer: some View {
        HStack {
            Button("Quit TV Remote") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
            Spacer()
            if hasChanges || model.settings.client == nil {
                if model.settings.client != nil {
                    Button("Cancel") { model.error = nil; model.showingSettings = false }
                        .keyboardShortcut(.cancelAction)
                }
                Button("Save") {
                    // The TV being edited becomes the one in use.
                    draft.selectedID = editing
                    model.apply(draft)
                }
                .keyboardShortcut(.defaultAction)
            } else {
                Button("Done") { model.error = nil; model.showingSettings = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private func tvField(_ path: WritableKeyPath<TV, String>) -> Binding<String> {
        Binding(get: { draft.tvs.indices.contains(index) ? draft.tvs[index][keyPath: path] : "" },
                set: { if draft.tvs.indices.contains(index) { draft.tvs[index][keyPath: path] = $0 } })
    }

    private var subtitle: Binding<String> {
        Binding(get: { draft.tvs.indices.contains(index) ? draft.tvs[index].displaySubtitle : "" },
                set: { if draft.tvs.indices.contains(index) { draft.tvs[index].subtitle = $0 } })
    }

    /// Where Home Assistant makes long-lived tokens, if the address is usable.
    private var tokenPage: URL? {
        Settings.server(draft.url)?.appendingPathComponent("profile/security")
    }

    private func testConnection() {
        let settings = draft.trimmed
        guard settings.tvs.indices.contains(index) else { return }
        let tv = settings.tvs[index]
        guard let client = settings.client else {
            check = ConnectionCheck(ok: false, message: settings.token.isEmpty
                ? "Paste an access token first."
                : "Check the server address. Use https://, or http:// for a local or Tailscale address.")
            return
        }
        checking = true
        Task {
            defer { checking = false }
            do {
                let ids = try await client.entityIDs()
                let missing = [tv.remoteEntity, tv.playerEntity].filter { !ids.contains($0) }
                if missing.isEmpty {
                    check = ConnectionCheck(ok: true, message: "Connected. \(tv.name.isEmpty ? "This TV" : tv.name) is ready.")
                } else {
                    let remotes = ids.contains(tv.remoteEntity) ? [] : ids.filter { $0.hasPrefix("remote.") }
                    let players = ids.contains(tv.playerEntity) ? [] : ids.filter { $0.hasPrefix("media_player.") }
                    let found = remotes.isEmpty && players.isEmpty ? "" : " Choose the right one below."
                    check = ConnectionCheck(ok: false,
                                            message: "Connected, but Home Assistant has no \(missing.joined(separator: " or ")).\(found)",
                                            remotes: remotes, players: players)
                }
            } catch let error as URLError {
                check = ConnectionCheck(ok: false, message: client.explain(error))
            } catch {
                check = ConnectionCheck(ok: false, message: error.localizedDescription)
            }
        }
    }

    private func addDraftTV() {
        let tv = TV(name: "TV \(draft.tvs.count + 1)", remoteEntity: "remote.", playerEntity: "media_player.")
        draft.tvs.append(tv)
        editing = tv.id
    }

    private func removeDraftTV() {
        guard draft.tvs.count > 1 else { return }
        draft.tvs.remove(at: index)
        editing = draft.tvs[0].id
    }

}

/// The result of Test Connection, with entities to choose from when one is missing.
struct ConnectionCheck {
    var ok: Bool
    var message: String
    var remotes: [String] = []
    var players: [String] = []
}
