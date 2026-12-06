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

    private var index: Int { draft.tvs.firstIndex { $0.id == editing } ?? 0 }

    /// Server and TV changes wait for Save; everything else applies as it changes.
    private var hasChanges: Bool {
        draft.url != model.settings.url || draft.token != model.settings.token
            || draft.tvs != model.settings.tvs
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                // Setting up comes first until the app can reach Home Assistant; after
                // that, the look is what changes most.
                if model.settings.client == nil {
                    connection
                    tvs
                    remote
                } else {
                    remote
                    tvs
                    connection
                }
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
        } header: {
            Text("Home Assistant")
        } footer: {
            note("Create a token in Home Assistant under your profile › Security. "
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
            Picker("Settings appearance", selection: Binding(get: { model.appearance }, set: model.setAppearance)) {
                ForEach(AppearanceChoice.allCases) { Text($0.title).tag($0) }
            }
            Picker("Open remote", selection: Binding(get: { model.hotKey }, set: model.setHotKey)) {
                ForEach(HotKeyChoice.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Launch at login",
                   isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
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
