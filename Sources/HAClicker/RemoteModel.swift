import Combine
import Foundation
import ServiceManagement
import SwiftUI

struct TV: Codable, Equatable, Identifiable {
    var id = UUID()
    // Empty until the user fills them in: Settings shows an example, and Test Connection
    // lists the entities the server has. The name is required; the subtitle isn't.
    var name = ""
    var remoteEntity = ""
    var playerEntity = ""
    /// Optional so that TVs saved before it existed still load.
    var subtitle: String?
    /// The app drawer's apps. Nil until edited: the common streaming apps.
    var apps: [TVApp]?

    var displaySubtitle: String { subtitle ?? "" }
    var appList: [TVApp] { apps ?? TVApp.defaults }
}

/// An app the drawer can open. `link` is what the TV is asked to open, through the
/// Android TV Remote integration's `remote.turn_on`: a deep link such as
/// https://www.youtube.com, or an Android package name. Home Assistant's docs say
/// launching by package name stopped working for many apps after a Google Play change,
/// so the defaults use deep links where one is known.
struct TVApp: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = ""
    var link = ""
    /// The Android package name, for the app's icon. Optional so that apps saved before it
    /// existed still load.
    var package: String?

    var title: String { name.isEmpty ? link : name }
    /// The package whose Google Play icon the drawer shows.
    var iconPackage: String? {
        if let package, !package.isEmpty { return package }
        return AppIcons.isPackage(link) ? link : nil
    }

    // Deep links for YouTube, Netflix, Prime Video, Disney+ and Plex are the ones Home
    // Assistant's Android TV Remote docs give. Dropout's and Wholphin's are the schemes
    // their manifests register for their main activity (an https link to dropout.tv
    // opened a browser instead: the TV opens a link with whichever app views it). An
    // intent: link does nothing. Jellyfin registers no link at all, so it is opened by
    // app ID, which Home Assistant says works for some apps only.
    static let defaults = [
        TVApp(name: "YouTube", link: "https://www.youtube.com", package: "com.google.android.youtube.tv"),
        TVApp(name: "Jellyfin", link: "org.jellyfin.androidtv"),
        // A Jellyfin client for Android TV.
        TVApp(name: "Wholphin", link: "wholphin://", package: "com.github.damontecres.wholphin"),
        TVApp(name: "Dropout", link: "vhxdropout://", package: "com.collegehumor.chdropout"),
        TVApp(name: "Netflix", link: "netflix://", package: "com.netflix.ninja"),
        TVApp(name: "Apple TV", link: "https://tv.apple.com", package: "com.apple.atve.androidtv.appletv"),
        TVApp(name: "Prime Video", link: "https://app.primevideo.com", package: "com.amazon.amazonvideo.livingroom"),
        TVApp(name: "Disney+", link: "https://www.disneyplus.com", package: "com.disney.disneyplus"),
        // Hulu for Android TV (3.10.33) takes hulu://video/… on its main activity. It also
        // takes https://www.hulu.com/…, but not as a verified link, so a browser could
        // answer that one instead.
        TVApp(name: "Hulu", link: "hulu://video/", package: "com.hulu.livingroomplus"),
        TVApp(name: "Plex", link: "plex://", package: "com.plexapp.android"),
        TVApp(name: "Spotify", link: "spotify://", package: "com.spotify.tv.android"),
    ]
}

/// One Home Assistant server and token, shared by any number of TVs.
struct Settings: Equatable {
    var url = "http://homeassistant.local:8123"
    var tvs = [TV()]
    var selectedID: UUID?
    var token = ""

    var current: TV { tvs.first { $0.id == selectedID } ?? tvs.first ?? TV() }

    static func load(from d: UserDefaults = .standard, token: String = Keychain.read()) -> Settings {
        var s = Settings()
        s.url = d.string(forKey: "url") ?? s.url
        s.token = token
        if let data = d.data(forKey: "tvs"),
           let tvs = try? JSONDecoder().decode([TV].self, from: data), !tvs.isEmpty {
            s.tvs = tvs
        } else {
            // Carry over the single TV saved by earlier versions.
            var tv = TV()
            tv.name = d.string(forKey: "name") ?? tv.name
            tv.remoteEntity = d.string(forKey: "remoteEntity") ?? tv.remoteEntity
            tv.playerEntity = d.string(forKey: "playerEntity") ?? tv.playerEntity
            s.tvs = [tv]
        }
        s.selectedID = d.string(forKey: "selectedTV").flatMap(UUID.init)
        return s
    }

    /// Everything but the token, which `apply` saves to the Keychain first.
    func save() {
        let d = UserDefaults.standard
        d.set(url, forKey: "url")
        d.set(try? JSONEncoder().encode(tvs), forKey: "tvs")
        d.set(current.id.uuidString, forKey: "selectedTV")
    }

    /// The server alone: scheme, host and port. A pasted dashboard address such as
    /// http://ha:8123/lovelace/0 still reaches the API at http://ha:8123/api/.
    static func server(_ address: String) -> URL? {
        guard var parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty else { return nil }
        parts.scheme = scheme
        parts.user = nil
        parts.password = nil
        parts.path = ""
        parts.query = nil
        parts.fragment = nil
        return parts.url
    }

    var trimmed: Settings {
        func t(_ v: String) -> String { v.trimmingCharacters(in: .whitespacesAndNewlines) }
        var s = self
        s.url = t(url)
        s.token = t(token)
        s.tvs = tvs.map {
            TV(id: $0.id, name: t($0.name), remoteEntity: t($0.remoteEntity), playerEntity: t($0.playerEntity),
               subtitle: $0.subtitle.map(t),
               // An app with no package name or link can't open anything.
               apps: $0.apps?.map { TVApp(id: $0.id, name: t($0.name), link: t($0.link), package: $0.package.map(t)) }
                   .filter { !$0.link.isEmpty })
        }
        return s
    }

    /// The first TV with a missing name or a malformed entity ID.
    var invalidTV: TV? {
        func valid(_ id: String, _ prefix: String) -> Bool { id.hasPrefix(prefix) && id.count > prefix.count }
        return tvs.first {
            $0.name.isEmpty || !valid($0.remoteEntity, "remote.") || !valid($0.playerEntity, "media_player.")
        }
    }

    /// Hosts that may be reached over plain HTTP: local names, private LAN and Tailscale.
    static func isPrivate(_ host: String) -> Bool {
        let h = host.lowercased()
        if h == "localhost" || h == "::1" || h.hasSuffix(".local") || h.hasSuffix(".ts.net") { return true }
        let parts = h.split(separator: ".", omittingEmptySubsequences: false)
        let ip = parts.compactMap { UInt8($0) }
        guard parts.count == 4, ip.count == 4 else { return !h.contains(".") && !h.contains(":") }
        switch (ip[0], ip[1]) {
        case (10, _), (127, _), (192, 168), (169, 254), (172, 16...31), (100, 64...127): return true
        default: return false
        }
    }

    var client: HomeAssistant? {
        guard !token.isEmpty, let u = Self.server(url),
              let host = u.host(percentEncoded: false),
              u.scheme == "https" || (u.scheme == "http" && Self.isPrivate(host)) else { return nil }
        return HomeAssistant(baseURL: u, token: token)
    }
}

enum RemoteKey: Hashable {
    case up, down, left, right, select, back, home, playPause, power, volumeUp, volumeDown, mute
    case delete, enter
    case text(String)
    case deleteMany(Int)
    /// Opens an app: its package name or link.
    case launch(String)

    /// Arrows and volume act as the button goes down, as do keys with no long press.
    var firesOnPress: Bool { hold != .longPress }

    enum Hold { case none, repeats, longPress }

    var hold: Hold {
        switch self {
        case .up, .down, .left, .right, .volumeUp, .volumeDown, .delete: return .repeats
        case .select, .back, .home, .playPause: return .longPress
        case .power, .mute, .enter, .text, .deleteMany, .launch: return .none
        }
    }
}

@MainActor
final class RemoteModel: ObservableObject {
    @Published var settings: Settings
    /// Any new error, or none, ends the chance to retry the last one.
    @Published var error: String? {
        didSet {
            retryKey = nil
            // The banner leaves after a few seconds; VoiceOver hears it as it comes.
            if let error, error != oldValue {
                AccessibilityNotification.Announcement(error).post()
            }
        }
    }
    /// The press that just failed to reach the TV, which the error banner can retry.
    /// Set after its error.
    @Published var retryKey: RemoteKey?
    /// Whether the press to retry was a long one.
    private var retryLong = false
    /// True while Settings is showing beside the remote.
    @Published var showingSettings: Bool
    /// Settings' window while it is open: keys typed there never reach the TV.
    weak var settingsWindow: NSWindow?

    /// Opens the remote from any app; nil is off.
    @Published var openShortcut = OpenShortcut.load()
    /// The keys that work while the remote is open. Only changed actions are saved.
    @Published var keys: [RemoteAction: [Shortcut]] = {
        guard let data = UserDefaults.standard.data(forKey: "keys"),
              let saved = try? JSONDecoder().decode([String: [Shortcut]].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: saved.compactMap { k, v in RemoteAction(rawValue: k).map { ($0, v) } })
    }()
    /// Stops the shortcut recorder that is listening, if one is.
    var recordingShortcut: (() -> Void)?
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

    var addingTV = false

    /// True while the typing area is expanded below the remote. It shares the space
    /// with the app drawer: opening one closes the other.
    @Published var typing = false {
        willSet { if typing && !newValue { endTextEditing() } }
        didSet { if typing && showingApps { showingApps = false } }
    }
    /// True while the app drawer is expanded below the remote.
    @Published var showingApps = false {
        didSet { if showingApps && typing { typing = false } }
    }

    /// Takes focus out of the typing field while it is still in its window. Left to
    /// SwiftUI, focus moves after the field is gone, and AppKit raises an exception
    /// that ends the app.
    private func endTextEditing() {
        for window in NSApp.windows where window !== settingsWindow {
            if let editor = window.firstResponder as? NSTextView, editor.isFieldEditor {
                window.makeFirstResponder(nil)
            }
        }
    }

    /// True while the popover is open. The remote's views stay alive between openings,
    /// so they listen here rather than for onAppear and onDisappear; a view that
    /// appears gets the current value at once. Not published: opening must not redraw
    /// the remote.
    let panel = CurrentValueSubject<Bool, Never>(false)

    // Look settings, applied and saved as they change.
    // double(forKey:) and string(forKey:) also read launch arguments, for testing.
    private static let defaults = UserDefaults.standard

    @Published var size = RemoteModel.savedSize() {
        didSet { Self.defaults.set(size.rawValue, forKey: "size") }
    }
    var scale: Double { size.scale }

    /// Earlier versions saved a free scale from a slider: it becomes the nearest size.
    private static func savedSize() -> RemoteSize {
        if let size = RemoteSize(rawValue: defaults.string(forKey: "size") ?? "") { return size }
        if defaults.object(forKey: "scale") != nil { return .nearest(defaults.double(forKey: "scale")) }
        return .medium
    }

    @Published var glass = RemoteModel.savedGlass() {
        didSet { Self.defaults.set(glass.rawValue, forKey: "glassLevel") }
    }

    /// Earlier versions saved Glass or Solid with two sliders: Solid becomes Off,
    /// slider values matching a set look become that look, and others become Custom.
    private static func savedGlass() -> GlassLevel {
        if let glass = GlassLevel(rawValue: defaults.string(forKey: "glassLevel") ?? "") { return glass }
        if defaults.string(forKey: "background") == "solid" { return .off }
        guard defaults.object(forKey: "transparency") != nil || defaults.object(forKey: "blur") != nil
        else { return .medium }
        let transparency = defaults.object(forKey: "transparency") == nil ? 0.5 : defaults.double(forKey: "transparency")
        let blur = defaults.double(forKey: "blur")
        return GlassLevel.steps.dropFirst().first {
            abs($0.preset!.transparency - transparency) < 0.01 && abs($0.preset!.blur - blur) < 0.01
        } ?? .custom
    }

    /// Custom's Transparency: how much of the glass shows through the window background
    /// laid over it. 10-90%: lower is all but solid, which is what Off is for; higher,
    /// bare clear glass leaves the glyphs unreadable over a busy background.
    static let minTransparency = 0.1
    static let maxTransparency = 0.9
    @Published var transparency = RemoteModel.defaults.object(forKey: "transparency") == nil
        ? GlassLevel.medium.preset!.transparency
        : min(maxTransparency, max(minTransparency, RemoteModel.defaults.double(forKey: "transparency"))) {
        didSet { Self.defaults.set(transparency, forKey: "transparency") }
    }

    /// Custom's extra blur behind the glass, 0 to 1 (`BackdropBlurView`).
    @Published var blur = RemoteModel.defaults.object(forKey: "blur") == nil
        ? GlassLevel.medium.preset!.blur : min(1, max(0, RemoteModel.defaults.double(forKey: "blur"))) {
        didSet { Self.defaults.set(blur, forKey: "blur") }
    }

    /// What the window draws for a level: its set look, or Custom's sliders.
    static func look(_ glass: GlassLevel, transparency: Double, blur: Double) -> (transparency: Double, blur: Double) {
        glass.preset ?? (transparency, blur)
    }
    var effectiveTransparency: Double { Self.look(glass, transparency: transparency, blur: blur).transparency }
    var effectiveBlur: Double { Self.look(glass, transparency: transparency, blur: blur).blur }

    /// Picks a glass level. Custom keeps its own slider values, so going back to it
    /// brings back the last ones set; until they are first set, they are Medium's.
    func setGlass(_ level: GlassLevel) {
        glass = level
    }

    /// ⌘[ and ⌘]: the next set look less or more see-through; from Custom, the next
    /// one past its Transparency. False at either end.
    func stepGlass(_ by: Int) -> Bool {
        let current = glass == .custom ? transparency : glass.preset!.transparency
        let next = by > 0
            ? GlassLevel.steps.first { $0.preset!.transparency > current }
            : GlassLevel.steps.last { $0.preset!.transparency < current }
        guard let next else { return false }
        glass = next
        return true
    }

    /// ⌘+ and ⌘−: the next size up or down. False at either end.
    func stepSize(_ by: Int) -> Bool {
        let all = RemoteSize.allCases
        guard let index = all.firstIndex(of: size), all.indices.contains(index + by) else { return false }
        size = all[index + by]
        return true
    }

    @Published var style = WindowStyle(rawValue: UserDefaults.standard.string(forKey: "windowStyle") ?? "")
        ?? .floating {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: "windowStyle") }
    }

    /// Settings › Remote › Restore Defaults.
    func restoreDefaults() {
        size = .medium
        glass = .medium
    }

    @Published var appearance = AppearanceChoice(
        rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .automatic
    var onAppearanceChange: ((AppearanceChoice) -> Void)?
    /// Closes the remote's window, set by the app (Esc).
    var closeRemote: (() -> Void)?
    /// Whether a window is the remote's own, set by the app. Keys typed anywhere else,
    /// such as the About window, never reach the TV.
    var isRemoteWindow: ((NSWindow) -> Bool)?
    /// True after a request failed to reach Home Assistant at all.
    @Published var unreachable = false

    func setAppearance(_ choice: AppearanceChoice) {
        appearance = choice
        UserDefaults.standard.set(choice.rawValue, forKey: "appearance")
        onAppearanceChange?(choice)
    }

    private var queue: Task<Void, Never>?
    private var pending = 0

    /// True while a press is still waiting on Home Assistant.
    var isBusy: Bool { pending > 0 }

    /// True when another app holds the open-remote shortcut. Shown in Settings beside it:
    /// at launch the remote is closed, so a passing error would never be seen.
    @Published var openShortcutTaken = false

    func registerHotKey() {
        let taken = !HotKey.shared.register(openShortcut)
        if taken != openShortcutTaken { openShortcutTaken = taken }
    }

    /// Takes the shortcut from any remote key too: pressed with the remote open, the
    /// global shortcut wins and closes it.
    @discardableResult
    func setOpenShortcut(_ shortcut: Shortcut?) -> Bool {
        if let shortcut {
            for action in RemoteAction.allCases where shortcuts(for: action).contains(shortcut) {
                keys[action] = shortcuts(for: action).filter { $0 != shortcut }
            }
            saveKeys()
        }
        openShortcut = shortcut
        OpenShortcut.save(shortcut)
        registerHotKey()
        return true
    }

    func shortcuts(for action: RemoteAction) -> [Shortcut] {
        keys[action] ?? action.defaults
    }

    /// The action a key press runs while the remote is open, and the shortcut it matched.
    func action(for event: NSEvent) -> (action: RemoteAction, shortcut: Shortcut)? {
        for action in RemoteAction.allCases {
            if let shortcut = shortcuts(for: action).first(where: { $0.matches(event) }) {
                return (action, shortcut)
            }
        }
        return nil
    }

    /// Nil removes the action's shortcuts. A shortcut moves here from any other action.
    /// Returns false for the open-remote shortcut, which would close the remote instead.
    @discardableResult
    func setShortcut(_ shortcut: Shortcut?, for action: RemoteAction) -> Bool {
        if let shortcut, shortcut == openShortcut { return false }
        if let shortcut {
            for other in RemoteAction.allCases where other != action {
                let list = shortcuts(for: other)
                if list.contains(shortcut) { keys[other] = list.filter { $0 != shortcut } }
            }
        }
        keys[action] = shortcut.map { [$0] } ?? []
        saveKeys()
        return true
    }

    var keysAreDefault: Bool {
        RemoteAction.allCases.allSatisfy { shortcuts(for: $0) == $0.defaults }
    }

    func restoreDefaultKeys() {
        keys = [:]
        saveKeys()
    }

    private func saveKeys() {
        let changed = keys.filter { $0.value != $0.key.defaults }
        keys = changed
        let saved = Dictionary(uniqueKeysWithValues: changed.map { ($0.key.rawValue, $0.value) })
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "keys")
    }

    func setLaunchAtLogin(_ on: Bool) {
        error = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            self.error = "Launch at login: \(error.localizedDescription)"
        }
        let status = SMAppService.mainApp.status
        if status == .requiresApproval {
            error = "Allow HA-Clicker in System Settings > General > Login Items."
        }
        launchAtLogin = status == .enabled
    }

    init(settings: Settings = .load()) {
        self.settings = settings
        showingSettings = settings.client == nil
    }

    func apply(_ new: Settings) {
        let new = new.trimmed
        guard new.client != nil else {
            error = "Enter a token and an https:// address (http:// only for local or Tailscale)."
            return
        }
        if let tv = new.invalidTV {
            error = "\(tv.name.isEmpty ? "A device" : tv.name) needs a name, a remote. entity and a media_player. entity."
            return
        }
        // The token first: if the Keychain refuses it, nothing changes and Settings stays open.
        guard Keychain.save(new.token) else {
            error = "HA-Clicker couldn’t save the token to the Keychain. Try Save again."
            return
        }
        settings = new
        new.save()
        error = nil
        showingSettings = false
    }

    func select(_ id: UUID) {
        settings.selectedID = id
        error = nil
        UserDefaults.standard.set(id.uuidString, forKey: "selectedTV")
    }

    /// Opens Settings with a new TV ready to fill in.
    func addTV() {
        addingTV = true
        showingSettings = true
    }

    /// True in --preview (screenshot) mode: presses are ignored.
    var offline = false

    /// Presses are chained so they reach the TV in the order they were made.
    @discardableResult
    func press(_ key: RemoteKey, long: Bool = false) -> Task<Void, Never> {
        pending += 1
        let previous = queue
        // The TV and server as they are now: a Save while this waits in the queue must
        // not send one TV's entity to another server.
        let tv = settings.current
        let client = settings.client
        let task = Task {
            await previous?.value
            defer { pending -= 1 }
            // Screenshot mode never talks to Home Assistant.
            if offline { return }
            guard let client else {
                error = "Add your Home Assistant details in Settings."
                return
            }
            do {
                try await perform(key, long: long, on: tv, client)
                // Only when they change: assigning a published value redraws the remote.
                if error != nil { error = nil }
                if unreachable { unreachable = false }
            } catch {
                unreachable = error is URLError
                self.error = (error as? URLError).map(client.explain) ?? error.localizedDescription
                retryKey = key
                retryLong = long
            }
        }
        queue = task
        return task
    }

    /// Sends the press that failed again.
    func retry() {
        guard let key = retryKey else { return }
        let long = retryLong
        error = nil
        press(key, long: long)
    }

    private func perform(_ key: RemoteKey, long: Bool, on tv: TV, _ client: HomeAssistant) async throws {
        let remote = tv.remoteEntity
        let player = tv.playerEntity

        func command(_ name: String) async throws {
            var data: [String: any Sendable] = ["entity_id": remote, "command": name]
            if long { data["hold_secs"] = 0.8 }
            try await client.call("remote", "send_command", data)
        }
        func media(_ service: String, _ extra: [String: any Sendable] = [:]) async throws {
            try await client.call("media_player", service,
                                  extra.merging(["entity_id": player]) { a, _ in a })
        }

        switch key {
        case .text(let string): try await command("text:\(string)")
        case .launch(let app):
            try await client.call("remote", "turn_on", ["entity_id": remote, "activity": app])
        case .delete: try await command("DEL")
        case .deleteMany(let count):
            try await client.call("remote", "send_command", [
                "entity_id": remote, "command": "DEL", "num_repeats": count, "delay_secs": 0.05,
            ])
        case .enter: try await command("ENTER")
        case .up: try await command("DPAD_UP")
        case .down: try await command("DPAD_DOWN")
        case .left: try await command("DPAD_LEFT")
        case .right: try await command("DPAD_RIGHT")
        case .select: try await command("DPAD_CENTER")
        case .back: try await command("BACK")
        case .home: try await command("HOME")
        case .playPause: try await command("MEDIA_PLAY_PAUSE")
        case .power: try await command("POWER")
        case .volumeUp: try await media("volume_up")
        case .volumeDown: try await media("volume_down")
        case .mute:
            let muted = try await client.state(of: player).attributes["is_volume_muted"] as? Bool ?? false
            try await media("volume_mute", ["is_volume_muted": !muted])
        }
    }
}
