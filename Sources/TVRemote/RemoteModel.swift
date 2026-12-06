import Combine
import Foundation
import ServiceManagement
import SwiftUI

struct TV: Codable, Equatable, Identifiable {
    var id = UUID()
    var name = "TV"
    var remoteEntity = "remote.google_tv"
    var playerEntity = "media_player.google_tv"
    /// Optional so that TVs saved before it existed still load.
    var subtitle: String?

    var displaySubtitle: String { subtitle ?? "Google TV" }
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

    /// Returns false if the token could not be stored.
    func save() -> Bool {
        let d = UserDefaults.standard
        d.set(url, forKey: "url")
        d.set(try? JSONEncoder().encode(tvs), forKey: "tvs")
        d.set(current.id.uuidString, forKey: "selectedTV")
        return Keychain.save(token)
    }

    var trimmed: Settings {
        func t(_ v: String) -> String { v.trimmingCharacters(in: .whitespacesAndNewlines) }
        var s = self
        s.url = t(url)
        s.token = t(token)
        s.tvs = tvs.map {
            TV(id: $0.id, name: t($0.name), remoteEntity: t($0.remoteEntity), playerEntity: t($0.playerEntity),
               subtitle: $0.subtitle.map(t))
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
        guard !token.isEmpty, let u = URL(string: url),
              let host = u.host,
              u.scheme == "https" || (u.scheme == "http" && Self.isPrivate(host)) else { return nil }
        return HomeAssistant(baseURL: u, token: token)
    }
}

enum RemoteKey: Hashable {
    case up, down, left, right, select, back, home, playPause, power, volumeUp, volumeDown, mute
    case delete, enter
    case text(String)
    case deleteMany(Int)

    /// Arrows and volume act as the button goes down, as do keys with no long press.
    var firesOnPress: Bool { hold != .longPress }

    enum Hold { case none, repeats, longPress }

    var hold: Hold {
        switch self {
        case .up, .down, .left, .right, .volumeUp, .volumeDown, .delete: return .repeats
        case .select, .back, .home, .playPause: return .longPress
        case .power, .mute, .enter, .text, .deleteMany: return .none
        }
    }
}

@MainActor
final class RemoteModel: ObservableObject {
    @Published var settings: Settings
    /// Any new error, or none, ends the chance to retry the last one.
    @Published var error: String? { didSet { retryKey = nil } }
    /// The press that just failed to reach the TV, which the error banner can retry.
    /// Set after its error.
    @Published var retryKey: RemoteKey?
    /// True while Settings is showing beside the remote.
    @Published var showingSettings: Bool
    /// Settings' window while it is open: keys typed there never reach the TV.
    weak var settingsWindow: NSWindow?

    @Published var hotKey = HotKeyChoice(rawValue: UserDefaults.standard.string(forKey: "hotKey") ?? "")
        ?? .controlOptionCommandR
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled

    var addingTV = false

    /// True while the typing area is expanded below the remote.
    @Published var typing = false

    /// True while the popover is open. The remote's views stay alive between openings,
    /// so they listen here rather than for onAppear and onDisappear; a view that
    /// appears gets the current value at once. Not published: opening must not redraw
    /// the remote.
    let panel = CurrentValueSubject<Bool, Never>(false)

    // Look settings, applied and saved as they change.
    static let defaultScale = 0.85
    static let minScale = 0.6
    static let maxScale = 1.2
    // double(forKey:) also reads a value saved as text, or given as a launch argument.
    @Published var scale = UserDefaults.standard.object(forKey: "scale") == nil
        ? defaultScale : min(maxScale, max(minScale, UserDefaults.standard.double(forKey: "scale"))) {
        didSet { UserDefaults.standard.set(scale, forKey: "scale") }
    }

    /// Glass or solid behind the controls.
    @Published var background = Background(rawValue: UserDefaults.standard.string(forKey: "background") ?? "")
        ?? .glass {
        didSet { UserDefaults.standard.set(background.rawValue, forKey: "background") }
    }

    /// Under Glass, how much of it shows through the window background laid over it.
    /// 10-90%: lower is all but solid, which is what Solid is for; higher, bare clear
    /// glass leaves the glyphs unreadable over a busy background.
    /// double(forKey:) also reads a `-transparency 0.5` launch argument, for testing.
    static let defaultTransparency = 0.5
    static let minTransparency = 0.1
    static let maxTransparency = 0.9
    @Published var transparency = UserDefaults.standard.object(forKey: "transparency") == nil
        ? defaultTransparency
        : min(maxTransparency, max(minTransparency, UserDefaults.standard.double(forKey: "transparency"))) {
        didSet { UserDefaults.standard.set(transparency, forKey: "transparency") }
    }

    /// What the window draws: the glass's transparency, or 0 under Solid.
    var effectiveTransparency: Double { background == .solid ? 0 : transparency }

    @Published var style = WindowStyle(rawValue: UserDefaults.standard.string(forKey: "windowStyle") ?? "")
        ?? .floating {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: "windowStyle") }
    }

    /// Settings › Remote › Restore Defaults.
    func restoreDefaults() {
        scale = Self.defaultScale
        background = .glass
        transparency = Self.defaultTransparency
    }

    @Published var appearance = AppearanceChoice(
        rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .automatic
    var onAppearanceChange: ((AppearanceChoice) -> Void)?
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

    func registerHotKey() {
        if !HotKey.shared.register(hotKey) {
            error = "Could not register \(hotKey.title). Pick another shortcut."
        }
    }

    func setHotKey(_ choice: HotKeyChoice) {
        hotKey = choice
        UserDefaults.standard.set(choice.rawValue, forKey: "hotKey")
        error = nil
        registerHotKey()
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
            error = "Allow TV Remote in System Settings > General > Login Items."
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
            error = "\(tv.name.isEmpty ? "A TV" : tv.name) needs a name, a remote. entity and a media_player. entity."
            return
        }
        settings = new
        error = new.save() ? nil : "Could not save the token to the Keychain."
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
        let tv = settings.current
        let task = Task {
            await previous?.value
            defer { pending -= 1 }
            // Screenshot mode never talks to Home Assistant.
            if offline { return }
            guard let client = settings.client else {
                error = "Add your Home Assistant details in Settings."
                return
            }
            do {
                try await perform(key, long: long, on: tv, client)
                error = nil
                unreachable = false
            } catch {
                unreachable = error is URLError
                self.error = (error as? URLError).map(client.explain) ?? error.localizedDescription
                retryKey = key
            }
        }
        queue = task
        return task
    }

    /// Sends the press that failed again.
    func retry() {
        guard let key = retryKey else { return }
        error = nil
        press(key)
    }

    private func perform(_ key: RemoteKey, long: Bool, on tv: TV, _ client: HomeAssistant) async throws {
        let remote = tv.remoteEntity
        let player = tv.playerEntity

        func command(_ name: String) async throws {
            var data: [String: Any] = ["entity_id": remote, "command": name]
            if long { data["hold_secs"] = 0.8 }
            try await client.call("remote", "send_command", data)
        }
        func media(_ service: String, _ extra: [String: Any] = [:]) async throws {
            try await client.call("media_player", service,
                                  extra.merging(["entity_id": player]) { a, _ in a })
        }

        switch key {
        case .text(let string): try await command("text:\(string)")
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
