import SwiftUI

struct RootView: View {
    @ObservedObject var model: RemoteModel

    var body: some View {
        Group {
            if model.showingSettings {
                SettingsView(model: model)
            } else {
                RemoteView(model: model)
            }
        }
        .padding(16)
        .frame(width: 280)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
    }
}

private let surface = Color(white: 0.12)

struct RemoteView: View {
    @ObservedObject var model: RemoteModel
    @State private var keyMonitor: Any?
    @State private var typing = false
    @State private var draft = ""
    @State private var sending = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                round("speaker.slash", "Mute", .mute, size: 44)
                tvMenu
                round("power", "Power", .power, size: 44)
            }

            dpad

            HStack {
                round("playpause", "Play/Pause", .playPause, size: 62)
                Spacer()
                round("arrow.uturn.backward", "Back", .back, size: 74)
                Spacer()
                round("house", "Home", .home, size: 62)
            }

            HStack(spacing: 10) {
                round("speaker.minus", "Volume down", .volumeDown, size: 44)
                round("speaker.plus", "Volume up", .volumeUp, size: 44)
                Button { typing.toggle() } label: {
                    Image(systemName: "keyboard")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 44, height: 44)
                        .background(typing ? Color.white.opacity(0.3) : surface, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Type text")
                .help("Type text on the TV")
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }

            if typing { textEntry }

            if let error = model.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .onAppear(perform: startKeyboard)
        .onDisappear(perform: stopKeyboard)
    }

    private var tvMenu: some View {
        Menu {
            Picker("TV", selection: Binding(get: { model.settings.current.id }, set: model.select)) {
                ForEach(model.settings.tvs) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("Add TV…", action: model.addTV)
            Button("Settings…") { model.showingSettings = true }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "tv")
                Text(model.settings.current.name).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .background(surface, in: Capsule())
        .help("Choose TV")
    }

    private var textEntry: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Type, then press Return", text: $draft)
                .textFieldStyle(.roundedBorder)
                .focused($fieldFocused)
                .onSubmit(sendText)
                .onAppear { fieldFocused = true }
            HStack(spacing: 10) {
                round("delete.left", "Delete on TV", .delete, size: 36)
                round("return", "Enter on TV", .enter, size: 36)
                Spacer()
                Button("Send", action: sendText)
                    .disabled(draft.isEmpty || sending)
            }
            Text("Select a text box on the TV first.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func sendText() {
        let text = draft
        guard !text.isEmpty, !sending else { return }
        sending = true
        Task {
            await model.press(.text(text)).value
            // Keep the text if it failed, so it can be retried.
            if model.error == nil && draft == text { draft = "" }
            sending = false
            fieldFocused = true
        }
    }

    private var dpad: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28).fill(surface)
            arrow("chevron.up", "Up", .up).offset(y: -92)
            arrow("chevron.down", "Down", .down).offset(y: 92)
            arrow("chevron.left", "Left", .left).offset(x: -88)
            arrow("chevron.right", "Right", .right).offset(x: 88)
            HoldButton(model: model, key: .select) {
                Circle()
                    .strokeBorder(Color.white.opacity(0.65), lineWidth: 3)
                    .frame(width: 60, height: 60)
                    .contentShape(Circle())
            }
            .accessibilityLabel("Select")
        }
        .frame(height: 260)
    }

    private func arrow(_ symbol: String, _ label: String, _ key: RemoteKey) -> some View {
        HoldButton(model: model, key: key) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))
                .frame(width: 70, height: 70)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func round(_ symbol: String, _ label: String, _ key: RemoteKey, size: CGFloat) -> some View {
        HoldButton(model: model, key: key) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.34, weight: .medium))
                .frame(width: size, height: size)
                .background(surface, in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
        .help(label)
    }

    private func startKeyboard() {
        stopKeyboard()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Leave shortcuts such as Cmd-Q alone.
            if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty { return event }
            // While typing, keys belong to the text field; Esc closes it.
            if typing {
                guard event.keyCode == 53 else { return event }
                typing = false
                return nil
            }
            let key: RemoteKey
            switch event.keyCode {
            case 126: key = .up
            case 125: key = .down
            case 123: key = .left
            case 124: key = .right
            case 36, 76: key = .select          // Return, keypad Enter
            case 53, 51: key = .back            // Esc, Delete
            case 49: key = .playPause           // Space
            case 4: key = .home                 // H
            case 46: key = .mute                // M
            case 27: key = .volumeDown          // -
            case 24: key = .volumeUp            // =
            default: return event
            }
            MainActor.assumeIsolated {
                // Key repeat only for arrows and volume, and never faster than the TV replies.
                if !event.isARepeat || (key.hold == .repeats && !model.isBusy) { model.press(key) }
            }
            return nil
        }
    }

    private func stopKeyboard() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}

/// Tap sends once. Holding repeats arrows and volume, or long-presses other keys.
private struct HoldButton<Content: View>: View {
    let model: RemoteModel
    let key: RemoteKey
    @ViewBuilder let label: Content

    @GestureState private var touching = false
    @State private var holding: Task<Void, Never>?
    @State private var held = false
    @State private var size = CGSize.zero

    var body: some View {
        label
            .opacity(touching ? 0.5 : 1)
            .scaleEffect(touching ? 0.94 : 1)
            .background(GeometryReader { proxy in
                Color.clear.onAppear { size = proxy.size }
            })
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($touching) { _, state, _ in state = true }
                    .onEnded { value in
                        // Releasing away from the button cancels the tap.
                        if !held && CGRect(origin: .zero, size: size).contains(value.location) {
                            model.press(key)
                        }
                    }
            )
            // Also fires if the gesture is cancelled, so a repeat cannot get stuck.
            .onChange(of: touching) { _, down in down ? start() : stop() }
            .onDisappear(perform: stop)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.press(key) }
    }

    private func start() {
        stop()
        held = false
        guard key.hold != .none else { return }
        holding = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            if Task.isCancelled { return }
            held = true
            if key.hold == .longPress {
                model.press(key, long: true)
                return
            }
            while !Task.isCancelled {
                await model.press(key).value
                if model.error != nil { return }
                try? await Task.sleep(for: .milliseconds(120))
            }
        }
    }

    private func stop() {
        holding?.cancel()
        holding = nil
    }
}

private struct Pressable: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
    }
}

struct SettingsView: View {
    @ObservedObject var model: RemoteModel
    @State private var draft = Settings()
    @State private var editing = UUID()

    private var index: Int { draft.tvs.firstIndex { $0.id == editing } ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Settings").font(.headline)
            field("Home Assistant URL", $draft.url)
            Text("Long-lived access token").font(.caption).foregroundStyle(.secondary)
            SecureField("", text: $draft.token)

            Divider().padding(.vertical, 4)
            HStack {
                Picker("TV", selection: $editing) {
                    ForEach(draft.tvs) { Text($0.name.isEmpty ? "Unnamed" : $0.name).tag($0.id) }
                }
                Button(action: addDraftTV) { Image(systemName: "plus") }
                    .help("Add TV")
                    .accessibilityLabel("Add TV")
                Button(action: removeDraftTV) { Image(systemName: "minus") }
                    .help("Remove this TV")
                    .accessibilityLabel("Remove this TV")
                    .disabled(draft.tvs.count < 2)
            }
            field("Name", tvField(\.name))
            field("Remote entity", tvField(\.remoteEntity))
            field("Media player entity", tvField(\.playerEntity))
            Divider().padding(.vertical, 4)

            Picker("Open shortcut", selection: Binding(get: { model.hotKey }, set: model.setHotKey)) {
                ForEach(HotKeyChoice.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Launch at login",
                   isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))

            if let error = model.error {
                Text(error).font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button("Quit") { NSApp.terminate(nil) }
                Spacer()
                if model.settings.client != nil {
                    Button("Cancel") { model.error = nil; model.showingSettings = false }
                }
                Button("Save") {
                    // The TV being edited becomes the one in use.
                    draft.selectedID = editing
                    model.apply(draft)
                }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .textFieldStyle(.roundedBorder)
        .onAppear {
            draft = model.settings
            editing = draft.current.id
            if model.addingTV {
                model.addingTV = false
                addDraftTV()
            }
        }
    }

    private func tvField(_ path: WritableKeyPath<TV, String>) -> Binding<String> {
        Binding(get: { draft.tvs.indices.contains(index) ? draft.tvs[index][keyPath: path] : "" },
                set: { if draft.tvs.indices.contains(index) { draft.tvs[index][keyPath: path] = $0 } })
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

    @ViewBuilder
    private func field(_ title: String, _ text: Binding<String>) -> some View {
        Text(title).font(.caption).foregroundStyle(.secondary)
        TextField("", text: text).autocorrectionDisabled()
    }
}
