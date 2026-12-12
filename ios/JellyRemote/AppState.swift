import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    private(set) var client: JellyfinClient?
    private(set) var sessions: [Session] = []
    private(set) var selectedId: String?
    var error: String?

    private var userId: String?
    // Le client web ne remonte sa position que toutes les ~10 s : on interpole entre deux rapports.
    private var posKey = ""
    private var posBase = 0.0
    private var posDate = Date()

    private let defaults = UserDefaults.standard

    init() {
        selectedId = defaults.string(forKey: "sessionId")
        if let server = defaults.string(forKey: "server"),
           let userId = defaults.string(forKey: "userId"),
           let token = Keychain.get("token") {
            client = JellyfinClient(server: server, token: token)
            self.userId = userId
        }
    }

    var isLoggedIn: Bool { client != nil }

    /// Session choisie, sinon celle qui lit quelque chose, sinon la première.
    var current: Session? {
        sessions.first { $0.id == selectedId }
            ?? sessions.first { $0.nowPlayingItem != nil }
            ?? sessions.first
    }

    func position(at date: Date = .now) -> Double {
        guard let s = current, let item = s.nowPlayingItem else { return 0 }
        let elapsed = s.playState?.isPaused == true ? 0 : date.timeIntervalSince(posDate)
        let pos = posBase + max(0, elapsed)
        return item.duration > 0 ? min(pos, item.duration) : pos
    }

    // MARK: - Auth

    func login(server: String, username: String, password: String) async {
        do {
            var c = JellyfinClient(server: JellyfinClient.normalize(server), token: nil)
            let auth = try await c.login(username: username, password: password)
            c.token = auth.accessToken
            defaults.set(c.server, forKey: "server")
            defaults.set(auth.user.id, forKey: "userId")
            Keychain.set(auth.accessToken, for: "token")
            userId = auth.user.id
            client = c
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func logout() {
        if let client { Task { try? await client.send("POST", "/Sessions/Logout") } }
        clearCredentials()
    }

    private func clearCredentials() {
        Keychain.set(nil, for: "token")
        defaults.removeObject(forKey: "userId")
        client = nil
        userId = nil
        sessions = []
    }

    // MARK: - État

    func select(_ id: String) {
        selectedId = id
        defaults.set(id, forKey: "sessionId")
        syncPosition()
    }

    func refresh() async {
        guard let client, let userId else { return }
        do {
            sessions = try await client.sessions(userId: userId)
            syncPosition()
            error = nil
        } catch let e as JellyfinError where e.status == 401 {
            clearCredentials()
            error = e.localizedDescription
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func syncPosition() {
        let s = current
        let ticks = s?.playState?.positionTicks ?? 0
        let key = "\(s?.id ?? "")|\(s?.nowPlayingItem?.id ?? "")|\(s?.playState?.isPaused ?? false)|\(ticks)"
        guard key != posKey else { return }
        posKey = key
        posBase = Double(ticks) / ticksPerSecond
        posDate = .now
    }

    // MARK: - Commandes

    func playPause() { playstate("PlayPause") }
    func next() { playstate("NextTrack") }
    func previous() { playstate("PreviousTrack") }
    func toggleMute() { command("ToggleMute") }
    func setVolume(_ v: Int) { command("SetVolume", ["Volume": String(v)]) }
    func skip(_ delta: Double) { seek(to: position() + delta) }

    func seek(to seconds: Double) {
        let s = max(0, seconds)
        posBase = s
        posDate = .now
        playstate("Seek", query: ["seekPositionTicks": String(Int64(s * ticksPerSecond))])
    }

    private func playstate(_ cmd: String, query: [String: String] = [:]) {
        run { client, id in try await client.send("POST", "/Sessions/\(id)/Playing/\(cmd)", query: query) }
    }

    private func command(_ name: String, _ args: [String: String] = [:]) {
        run { client, id in
            try await client.send("POST", "/Sessions/\(id)/Command", json: ["Name": name, "Arguments": args])
        }
    }

    private func run(_ op: @escaping (JellyfinClient, String) async throws -> Void) {
        guard let client, let id = current?.id else { return }
        Task {
            do {
                try await op(client, id)
                try? await Task.sleep(for: .milliseconds(300))
                await refresh()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
