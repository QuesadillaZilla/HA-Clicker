import SwiftUI

/// Expands below the remote. Text typed here is mirrored to the field focused on the TV as it is typed.
struct KeyboardSheet: View {
    let model: RemoteModel
    let confirm: (String) -> Void

    @Environment(\.theme) private var theme
    @StateObject private var mirror = TextMirror()
    @FocusState private var focused: Bool
    /// True from Enter until it has reached the TV, so a second Enter doesn't send another.
    @State private var submitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field

            HStack(spacing: 8) {
                HoldButton(model: model, key: .delete, label: "Delete",
                           interval: .milliseconds(100), action: deleteLast) {
                    keyIcon("delete.left.fill")
                }
                Button(action: submit) {
                    keyIcon("return")
                }
                .buttonStyle(GlassButtonStyle())
                .accessibilityLabel("Enter")
                .help("Enter")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { focused = true }
        .onChange(of: mirror.text) { mirror.sync(with: model) }
    }

    private var field: some View {
        HStack(spacing: 8) {
            TextField("Enter text", text: $mirror.text)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .autocorrectionDisabled()
                .focused($focused)
                .accessibilityLabel("Text for \(model.settings.current.name)")
                .onSubmit(submit)
            Button(action: dictate) {
                Image(systemName: "mic")
                    .font(.system(size: 15))
                    .foregroundStyle(theme.secondary)
                    .frame(width: 36, height: 36)
                    .background(PressHighlight(shape: Circle()))
                    .contentShape(Circle())
            }
            .buttonStyle(GlassButtonStyle())
            .accessibilityLabel("Dictate")
            .help("Dictate")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(height: 48)
        .controlSurface(Capsule(), fill: theme.field)
    }

    /// Bare glyphs like the remote's other keys; only the text field keeps a plate.
    private func keyIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: Glyph.medium, weight: Glyph.weight))
            .foregroundStyle(theme.text)
            .frame(width: 44, height: 44)
            .modifier(GlyphPress(shape: Circle()))
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .contentShape(Rectangle())
    }

    private func deleteLast() {
        if !mirror.text.isEmpty { mirror.text.removeLast() }
    }

    private func dictate() {
        focused = true
        // The same action as Edit > Start Dictation; needs Dictation turned on in macOS.
        DispatchQueue.main.async {
            NSApp.sendAction(Selector(("startDictation:")), to: nil, from: nil)
        }
    }

    private func submit() {
        guard !submitting else { return }
        submitting = true
        Task {
            defer { submitting = false }
            let text = mirror.text
            await mirror.sync(with: model).value
            // Stay open if the text did not all arrive.
            guard model.error == nil else { return }
            await model.press(.enter).value
            if model.error == nil { confirm(text) }
        }
    }
}

/// Keeps the TV's field equal to the local one, one batch of changes at a time.
@MainActor
final class TextMirror: ObservableObject {
    @Published var text = ""
    /// What the TV has received so far.
    private(set) var sent = ""
    private var running: Task<Void, Never>?

    /// The edits that turn `old` into `new`, assuming the TV's cursor is at the end.
    static func edit(from old: String, to new: String) -> (deletes: Int, insert: String) {
        let common = zip(old, new).prefix { $0 == $1 }.count
        return (old.count - common, String(new.dropFirst(common)))
    }

    @discardableResult
    func sync(with model: RemoteModel) -> Task<Void, Never> {
        if let running { return running }
        let tv = model.settings.current.id
        let task = Task {
            defer { running = nil }
            // Characters typed while a request is in flight go in the next batch.
            // This keeps running after the sheet closes, so nothing typed is lost.
            while sent != text && model.settings.current.id == tv {
                let target = text
                let change = Self.edit(from: sent, to: target)
                if change.deletes > 0 {
                    await model.press(.deleteMany(change.deletes)).value
                    if model.error != nil { return }
                    sent = String(sent.dropLast(change.deletes))
                }
                if !change.insert.isEmpty {
                    await model.press(.text(change.insert)).value
                    if model.error != nil { return }
                }
                sent = target
            }
        }
        running = task
        return task
    }
}
