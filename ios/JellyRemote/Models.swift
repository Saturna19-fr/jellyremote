import Foundation

let ticksPerSecond = 10_000_000.0

struct AuthResponse: Decodable {
    struct User: Decodable { let id: String }
    let user: User
    let accessToken: String
}

struct Session: Decodable, Identifiable, Equatable {
    let id: String
    let deviceId: String?
    let deviceName: String?
    let client: String?
    let supportsRemoteControl: Bool?
    let nowPlayingItem: Item?
    let playState: PlayState?

    var label: String { "\(deviceName ?? "?") (\(client ?? "?"))" }
}

struct Item: Decodable, Equatable {
    let id: String
    let name: String?
    let type: String?
    let seriesName: String?
    let seriesId: String?
    let parentIndexNumber: Int?
    let indexNumber: Int?
    let artists: [String]?
    let albumId: String?
    let productionYear: Int?
    let runTimeTicks: Int64?

    var duration: Double { Double(runTimeTicks ?? 0) / ticksPerSecond }

    var subtitle: String {
        if type == "Episode" {
            var s = seriesName ?? ""
            if let p = parentIndexNumber, let i = indexNumber { s += " · S\(p)E\(i)" }
            return s
        }
        if let artists, !artists.isEmpty { return artists.joined(separator: ", ") }
        return productionYear.map(String.init) ?? ""
    }

    var imageItemId: String {
        if type == "Episode", let seriesId { return seriesId }
        if type == "Audio", let albumId { return albumId }
        return id
    }
}

struct PlayState: Decodable, Equatable {
    let positionTicks: Int64?
    let isPaused: Bool?
    let isMuted: Bool?
    let volumeLevel: Int?
}
