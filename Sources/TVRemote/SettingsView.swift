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
            Picker("Appearance", selection: Binding(get: { model.appearance }, set: model.setAppearance)) {
                ForEach(AppearanceChoice.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            // Only the popover: covering the panel's glass would need its exact shape.
            if model.style == .popover {
                Slider(value: $model.transparency, in: 0...1) {
                    Text("Transparency")
                } minimumValueLabel: {
                    Image(systemName: "circle.fill").help("Solid")
                } maximumValueLabel: {
                    Image(systemName: "circle.dotted").help("Glass")
                }
                .accessibilityValue(percent(model.transparency))
            }
            // Without a step, so the slider has no tick marks; sizes still land on 5% steps.
            Slider(value: Binding(get: { model.scale },
                                  set: { model.scale = ($0 * 20).rounded() / 20 }),
                   in: 0.6...1.2) {
                Text("Size")
            } minimumValueLabel: {
                Image(systemName: "textformat.size.smaller").help("Smaller")
            } maximumValueLabel: {
                Image(systemName: "textformat.size.larger").help("Larger")
            }
            .accessibilityValue(percent(model.scale))
            Picker("Buttons", selection: $model.controlFill) {
                ForEach(ControlFill.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Toggle("OK label", isOn: $model.showOKLabel)
            Toggle("Light effects", isOn: $model.lightEffects)
        } header: {
            HStack {
                Text("Remote")
                Spacer()
                Button(model.previewing ? "Hide Preview" : "Show Preview") {
                    model.previewing.toggle()
                }
                Button("Reset", action: model.resetDeveloperSettings)
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
        } footer: {
            note("Changes apply at once. Glass panel shows the remote as one piece of Liquid Glass "
                 + "floating below the menu bar, instead of in a popover. Transparency covers the "
                 + "popover’s glass with a solid background. Light effects make buttons catch the "
                 + "light under the pointer and glow when pressed.")
        }
    }

    private var general: some View {
        Section("General") {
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
