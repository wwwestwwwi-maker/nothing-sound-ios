import Foundation

// MARK: - Official SoundCloud API client
//
// Only the public, documented API is used:
//   POST https://secure.soundcloud.com/oauth/token   (Client Credentials)
//   GET  https://api.soundcloud.com/...               (Authorization: OAuth <token>)
// No internal api-v2 endpoints, no scraped client_id, no bundled keys.
// The user registers their own app at soundcloud.com/you/apps and pastes
// Client ID + Client Secret in Settings; they live in the Keychain.

enum SCError: LocalizedError {
    case noCredentials
    case unauthorized
    case rateLimited
    case server(Int)
    case network(String)
    case decoding
    case noStream
    case notFound

    var errorDescription: String? {
        switch self {
        case .noCredentials:
            return "Сначала введи Client ID и Client Secret в Настройках."
        case .unauthorized:
            return "SoundCloud отклонил ключи (401). Проверь Client ID и Client Secret в Настройках."
        case .rateLimited:
            return "Слишком много запросов к SoundCloud (429). Подожди минуту и попробуй ещё раз."
        case .server(let code):
            return "SoundCloud вернул ошибку \(code). Попробуй ещё раз позже."
        case .network(let message):
            return "Нет связи с SoundCloud: \(message)"
        case .decoding:
            return "Не удалось прочитать ответ SoundCloud."
        case .noStream:
            return "Этот трек нельзя стримить через API (закрыт автором или доступен только превью). Открой оригинал на SoundCloud."
        case .notFound:
            return "Ничего не нашлось по этой ссылке."
        }
    }
}

@MainActor
final class SoundCloudAPI: ObservableObject {
    @Published private(set) var hasCredentials: Bool = false

    private var cachedToken: String?
    private var tokenExpiresAt: Date = .distantPast
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    init() { refreshCredentialState() }

    func refreshCredentialState() {
        hasCredentials = !(Keychain.get("client_id") ?? "").isEmpty
            && !(Keychain.get("client_secret") ?? "").isEmpty
        if !hasCredentials {
            cachedToken = nil
            tokenExpiresAt = .distantPast
        }
    }

    func saveCredentials(clientID: String, clientSecret: String) {
        Keychain.set(clientID.trimmingCharacters(in: .whitespacesAndNewlines), for: "client_id")
        Keychain.set(clientSecret.trimmingCharacters(in: .whitespacesAndNewlines), for: "client_secret")
        cachedToken = nil
        tokenExpiresAt = .distantPast
        refreshCredentialState()
    }

    func deleteCredentials() {
        Keychain.set(nil, for: "client_id")
        Keychain.set(nil, for: "client_secret")
        refreshCredentialState()
    }

    var savedClientID: String { Keychain.get("client_id") ?? "" }

    // MARK: OAuth (Client Credentials flow)

    private struct TokenResponse: Decodable {
        var access_token: String
        var expires_in: Int?
    }

    private func token(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, let cachedToken, Date() < tokenExpiresAt {
            return cachedToken
        }
        guard let clientID = Keychain.get("client_id"), !clientID.isEmpty,
              let clientSecret = Keychain.get("client_secret"), !clientSecret.isEmpty
        else { throw SCError.noCredentials }

        var request = URLRequest(url: URL(string: "https://secure.soundcloud.com/oauth/token")!)
        request.httpMethod = "POST"
        let basic = Data("\(clientID):\(clientSecret)".utf8).base64EncodedString()
        request.setValue("Basic \(basic)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data("grant_type=client_credentials".utf8)

        let (data, response) = try await perform(request)
        guard let http = response as? HTTPURLResponse else { throw SCError.decoding }
        switch http.statusCode {
        case 200...299:
            break
        case 400, 401, 403:
            throw SCError.unauthorized
        case 429:
            throw SCError.rateLimited
        default:
            throw SCError.server(http.statusCode)
        }
        guard let decoded = try? JSONDecoder().decode(TokenResponse.self, from: data) else {
            throw SCError.decoding
        }
        cachedToken = decoded.access_token
        // Refresh a minute early so a request never rides an expired token.
        tokenExpiresAt = Date().addingTimeInterval(max(60, Double(decoded.expires_in ?? 3600) - 60))
        return decoded.access_token
    }

    /// Verifies the keys end to end: fresh token + one tiny search.
    func testConnection() async throws {
        _ = try await token(forceRefresh: true)
        _ = try await searchTracks(query: "soundcloud", limit: 1)
    }

    // MARK: Generic GET with one 401 retry (stale token)

    private func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            throw SCError.network(error.localizedDescription)
        }
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.soundcloud.com"
        components.path = path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw SCError.decoding }

        for attempt in 0...1 {
            let token = try await token(forceRefresh: attempt == 1)
            var request = URLRequest(url: url)
            request.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await perform(request)
            guard let http = response as? HTTPURLResponse else { throw SCError.decoding }
            switch http.statusCode {
            case 200...299:
                guard let decoded = try? JSONDecoder().decode(T.self, from: data) else {
                    throw SCError.decoding
                }
                return decoded
            case 401:
                if attempt == 0 { continue } // token may have expired; refresh once
                throw SCError.unauthorized
            case 404:
                throw SCError.notFound
            case 429:
                throw SCError.rateLimited
            default:
                throw SCError.server(http.statusCode)
            }
        }
        throw SCError.unauthorized
    }

    // MARK: Endpoints

    func searchTracks(query: String, limit: Int = 30) async throws -> [SCTrack] {
        try await get("/tracks", query: [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "access", value: "playable"),
        ])
    }

    func tracks(genre: String, limit: Int = 15) async throws -> [SCTrack] {
        try await get("/tracks", query: [
            URLQueryItem(name: "genres", value: genre),
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "access", value: "playable"),
        ])
    }

    func searchUsers(query: String, limit: Int = 30) async throws -> [SCUser] {
        try await get("/users", query: [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "\(limit)"),
        ])
    }

    func searchPlaylists(query: String, limit: Int = 30) async throws -> [SCPlaylist] {
        try await get("/playlists", query: [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "\(limit)"),
        ])
    }

    func userTracks(userID: String, limit: Int = 50) async throws -> [SCTrack] {
        try await get("/users/\(userID)/tracks", query: [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "access", value: "playable"),
        ])
    }

    func playlist(id: String) async throws -> SCPlaylist {
        try await get("/playlists/\(id)")
    }

    func resolve(url: String) async throws -> SCResolved {
        try await get("/resolve", query: [URLQueryItem(name: "url", value: url)])
    }

    /// Stream URL for a track. The API returns several renditions;
    /// prefer progressive MP3 (seekable), fall back to HLS.
    func streamURL(for track: SCTrack) async throws -> URL {
        struct Streams: Decodable {
            var http_mp3_128_url: String?
            var hls_mp3_128_url: String?
            var hls_aac_160_url: String?
            var hls_aac_96_url: String?
            var preview_mp3_128_url: String?
        }
        let streams: Streams
        do {
            streams = try await get("/tracks/\(track.id)/streams")
        } catch SCError.notFound {
            throw SCError.noStream
        }
        let candidate = streams.http_mp3_128_url
            ?? streams.hls_mp3_128_url
            ?? streams.hls_aac_160_url
            ?? streams.hls_aac_96_url
        guard let candidate, let url = URL(string: candidate) else {
            throw SCError.noStream
        }
        return url
    }
}
