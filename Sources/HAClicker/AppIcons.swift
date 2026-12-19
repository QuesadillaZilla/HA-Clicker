import AppKit

/// Each app's own icon, from its public Google Play listing, kept in the caches folder so
/// it is fetched once, keyed by package name (`TVApp.iconPackage`). An app without a
/// package name or a listing keeps its monogram. No logos ship with HA-Clicker.
@MainActor
final class AppIcons: ObservableObject {
    static let shared = AppIcons()

    @Published private(set) var images: [String: NSImage] = [:]
    /// Looked up already this run, found or not: a missing icon isn't asked for again
    /// until the next launch.
    private var tried: Set<String> = []

    private static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "HAClicker")
        .appendingPathComponent("AppIcons")

    nonisolated private static let session = URLSession(configuration: .ephemeral)

    /// An Android package name, such as com.netflix.ninja.
    nonisolated static func isPackage(_ link: String) -> Bool {
        link.wholeMatch(of: #/[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+/#) != nil
    }

    func load(_ packages: [String]) {
        for link in packages where Self.isPackage(link) && !tried.contains(link) {
            tried.insert(link)
            let file = Self.folder.appendingPathComponent("\(link).png")
            if let image = NSImage(contentsOf: file) {
                images[link] = image
                continue
            }
            Task {
                guard let data = await Self.fetch(link), let image = NSImage(data: data) else { return }
                try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                try? data.write(to: file)
                images[link] = image
            }
        }
    }

    /// The listing's preview image is the app's icon; its address ends in a size code,
    /// replaced here by one for 128 px.
    nonisolated private static func fetch(_ package: String) async -> Data? {
        var parts = URLComponents(string: "https://play.google.com/store/apps/details")!
        parts.queryItems = [URLQueryItem(name: "id", value: package), URLQueryItem(name: "hl", value: "en")]
        guard let url = parts.url,
              let (page, _) = try? await session.data(from: url),
              let html = String(data: page, encoding: .utf8),
              let match = html.firstMatch(of: #/<meta property="og:image" content="([^"]+)"/#) else { return nil }
        var address = String(match.1)
        if let sign = address.lastIndex(of: "="), !address[sign...].contains("/") {
            address = String(address[..<sign])
        }
        guard let image = URL(string: address + "=s128"),
              image.scheme == "https", image.host()?.hasSuffix(".googleusercontent.com") == true,
              let (data, response) = try? await session.data(from: image),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}
