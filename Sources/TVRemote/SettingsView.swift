import SwiftUI

/// Settings, shown in the remote's popover: a grouped form like the Mac's own settings.
/// Opening the look options shows a live preview of the remote beside Settings.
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
    @State private var showLook = false

    private var index: Int { draft.tvs.firstIndex { $0.id == editing } ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Home Assistant") {
                    TextField("URL", text: $draft.url, prompt: Text("https://homeassistant.local:8123"))
                        .autocorrectionDisabled()
                    SecureField("Access token", text: $draft.token, prompt: Text("Long-lived access token"))
                }

                Section {
                    Picker("TV", selection: $editing) {
                        ForEach(draft.tvs) { Text($0.name.isEmpty ? "Unnamed" : $0.name).tag($0.id) }
                    }
                    TextField("Name", text: tvField(\.name)).autocorrectionDisabled()
                    TextField("Subtitle", text: subtitle).autocorrectionDisabled()
                    TextField("Remote entity", text: tvField(\.remoteEntity)).autocorrectionDisabled()
                    TextField("Media player entity", text: tvField(\.playerEntity)).autocorrectionDisabled()
                } header: {
                    HStack {
                        Text("TVs")
                        Spacer()
                        Button(action: addDraftTV) { Image(systemName: "plus") }
                            .buttonStyle(.borderless)
                            .help("Add TV")
                            .accessibilityLabel("Add TV")
                        Button(action: removeDraftTV) { Image(systemName: "minus") }
                            .buttonStyle(.borderless)
                            .help("Remove this TV")
                            .accessibilityLabel("Remove this TV")
                            .disabled(draft.tvs.count < 2)
                    }
                }

                Section("General") {
                    Picker("Appearance", selection: Binding(get: { model.appearance }, set: model.setAppearance)) {
                        ForEach(AppearanceChoice.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Open shortcut", selection: Binding(get: { model.hotKey }, set: model.setHotKey)) {
                        ForEach(HotKeyChoice.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Launch at login",
                           isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
                }

                Section {
                    DisclosureGroup("Look", isExpanded: $showLook) {
                        lookSettings
                    }
                }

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
            HStack {
                Button("Quit TV Remote") { NSApp.terminate(nil) }
                Spacer()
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
            }
            .padding(14)
        }
        .frame(width: Self.width, height: Self.height)
        .onChange(of: showLook) { model.previewing = showLook }
        .onChange(of: model.lookSignature) { model.previewing = true }
        .onAppear {
            draft = model.settings
            editing = draft.current.id
            if model.addingTV {
                model.addingTV = false
                addDraftTV()
            }
        }
    }

    @ViewBuilder
    private var lookSettings: some View {
        Slider(value: $model.scale, in: 0.6...1.2, step: 0.05) {
            Text("Remote size (\(percent(model.scale)))")
        }
        Picker("Button fill", selection: $model.controlFill) {
            ForEach(ControlFill.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        Toggle("Show OK label", isOn: $model.showOKLabel)
        HStack {
            Spacer()
            Button("Reset look", action: model.resetDeveloperSettings)
        }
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
