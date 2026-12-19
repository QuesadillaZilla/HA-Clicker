import SwiftUI

/// Expands below the remote, like the typing area: the device's apps, four to a row.
/// A tile opens its app on the TV; Settings › Apps edits the list.
struct AppDrawer: View {
    @ObservedObject var model: RemoteModel
    /// Called once the app has opened.
    let opened: (TVApp) -> Void

    @ObservedObject private var icons = AppIcons.shared
    @Environment(\.theme) private var theme
    /// The app being opened: no second tap starts another while it does.
    @State private var opening: UUID?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(model.settings.current.appList) { app in
                Button { open(app) } label: {
                    appTile(app).opacity(opening == nil || opening == app.id ? 1 : 0.5)
                }
                .buttonStyle(GlassButtonStyle())
                .disabled(opening != nil)
                .accessibilityLabel("Open \(app.title)")
                .help("Open \(app.title)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Apps")
        .onAppear { icons.load(model.settings.current.appList.compactMap(\.iconPackage)) }
        .onChange(of: model.settings.current.appList.compactMap(\.iconPackage)) { _, packages in icons.load(packages) }
    }

    @ViewBuilder
    private func appTile(_ app: TVApp) -> some View {
        if let package = app.iconPackage, let image = icons.images[package] {
            tile(app.title, plate: false) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        } else {
            // Until its icon arrives, or if it has none: a monogram.
            tile(app.title) {
                Text(app.title.prefix(1).uppercased())
                    .font(.system(size: 20, weight: .semibold))
            }
        }
    }

    /// `plate` puts the icon on the remote's own tile; an app's real icon brings its own.
    private func tile(_ title: String, plate: Bool = true, @ViewBuilder icon: () -> some View) -> some View {
        VStack(spacing: 6) {
            icon()
                .foregroundStyle(theme.text)
                .frame(width: 48, height: 48)
                .background {
                    if plate { Color.clear.controlSurface(RoundedRectangle(cornerRadius: 14, style: .continuous)) }
                }
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func open(_ app: TVApp) {
        guard opening == nil else { return }
        opening = app.id
        Task {
            defer { opening = nil }
            await model.press(.launch(app.link)).value
            // On failure the drawer stays open, under the error banner.
            if model.error == nil { opened(app) }
        }
    }
}

