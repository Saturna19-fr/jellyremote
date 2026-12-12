import Foundation

struct JellyfinError: LocalizedError {
    let status: Int
    var errorDescription: String? {
        status == 401 ? "Identifiants invalides ou session expirée" : "Erreur serveur (\(status))"
    }
}

/// Client minimal de l'API Jellyfin (auth + contrôle à distance des sessions).
struct JellyfinClient {
    let server: String
    var token: String?

    static let deviceId: String = {
        if let id = UserDefaults.standard.string(forKey: "deviceId") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "deviceId")
        return id
    }()

    /// L'API Jellyfin est en PascalCase : on met la première lettre en minuscule.
    static let decoder: JSONDecoder = {
        struct Key: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        let d = JSONDecoder()
        d.keyDecodingStrategy = .custom { path in
            let k = path.last!.stringValue
            return Key(stringValue: k.prefix(1).lowercased() + k.dropFirst())
        }
        return d
    }()

    static func normalize(_ server: String) -> String {
        var s = server.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        if !s.hasPrefix("http://"), !s.hasPrefix("https://") { s = "http://" + s }
        return s
    }

    @discardableResult
    func send(_ method: String, _ path: String, query: [String: String] = [:], json: [String: Any]? = nil) async throws -> Data {
        guard var comps = URLComponents(string: server + path) else { throw URLError(.badURL) }
        if !query.isEmpty { comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = comps.url else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 8
        var auth = "MediaBrowser Client=\"JellyRemote\", Device=\"iPhone\", DeviceId=\"\(Self.deviceId)\", Version=\"1.0\""
        if let token { auth += ", Token=\"\(token)\"" }
        req.setValue(auth, forHTTPHeaderField: "Authorization")
        if let json {
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw JellyfinError(status: status) }
        return data
    }

    func login(username: String, password: String) async throws -> AuthResponse {
        let data = try await send("POST", "/Users/AuthenticateByName", json: ["Username": username, "Pw": password])
        return try Self.decoder.decode(AuthResponse.self, from: data)
    }

    /// Sessions pilotables (hors cette télécommande).
    func sessions(userId: String) async throws -> [Session] {
        let data = try await send("GET", "/Sessions", query: ["ControllableByUserId": userId])
        return try Self.decoder.decode([Session].self, from: data)
            .filter { $0.supportsRemoteControl == true && $0.deviceId != Self.deviceId }
    }

    func imageURL(for item: Item) -> URL? {
        URL(string: "\(server)/Items/\(item.imageItemId)/Images/Primary?maxHeight=600")
    }
}
