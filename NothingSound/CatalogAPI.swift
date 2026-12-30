import Foundation

// MARK: - Keyless catalogs (the app works with no API keys)
//
// Audius: open catalog of full tracks. Public API for third-party apps,
// no keys — just app_name=NothingSound. Several discovery hosts, we fail
// over round-robin and remember the last host that answered.
// Deezer: chart + search with honest 30-second previews, no keys.
//
// SoundCloud stays on its official path only (optional own keys in
// Settings, embed player for pasted links) — see SoundCloudAPI.swift.

enum CatalogError: LocalizedError {
    case unavailable(String)
    case decoding

    var errorDescription: String? {
        switch self {
        case .unavailable(let what):
            return "\(what) сейчас не отвечает. Проверь интернет и попробуй ещё раз — или открой «Хиты · 30 сек», они грузятся быстро."
        case .decoding:
            return "Не удалось прочитать ответ каталога."
        }
    }
}

enum CatalogAPI {
    private static let appName = "NothingSound"

    private static let audiusHosts = [
        "https://discoveryprovider.audius.co",
        "https://api.audius.co",
        "https://discoveryprovider2.audius.co",
        "https://discoveryprovider3.audius.co",
    ]

    /// Audius can be slow (tens of seconds), so be patient per request —
    /// but never hang forever: the UI shows a loading state + retry.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 40
        return URLSession(configuration: config)
    }()

    private static let deezerSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    // MARK: Audius

    private struct AudiusResponse: Decodable {
        var data: [AudiusTrack]?
    }

    private struct AudiusTrack: Decodable {
        var id: String
        var title: String?
        var duration: Int?
        var genre: String?
        var play_count: Int?
        var favorite_count: Int?
        var artwork: [String: String]?
        var user: AudiusUser?
        var permalink: String?
        var is_streamable: Bool?
    }

    private struct AudiusUser: Decodable {
        var name: String?
        var handle: String?
    }

    /// GET against Audius with host failover. Returns the decoded value
    /// and the host that answered (stream URLs are built on that host).
    private static func audiusGet<T: Decodable>(
        _ path: String, query: [URLQueryItem]
    ) async throws -> (T, String) {
        let start = UserDefaults.standard.integer(forKey: "audiusHostIndex")
        var lastError: Error = CatalogError.unavailable("Каталог")
        for offset in 0..<audiusHosts.count {
            let index = (start + offset) % audiusHosts.count
            let host = audiusHosts[index]
            var components = URLComponents(string: host + path)
            components?.queryItems = query + [URLQueryItem(name: "app_name", value: appName)]
            guard let url = components?.url else { continue }
            do {
                var request = URLRequest(url: url)
                request.setValue("application/json", forHTTPHeaderField: "Accept")
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    throw CatalogError.unavailable("Каталог")
                }
                guard let decoded = try? JSONDecoder().decode(T.self, from: data) else {
                    throw CatalogError.decoding
                }
                UserDefaults.standard.set(index, forKey: "audiusHostIndex")
                return (decoded, host)
            } catch {
                if Task.isCancelled { throw error }
                lastError = error
                continue // next host
            }
        }
        if lastError is CatalogError { throw lastError }
        throw CatalogError.unavailable("Каталог")
    }

    private static func mapAudius(_ tracks: [AudiusTrack], host: String) -> [SCTrack] {
        tracks.compactMap { track in
            if track.is_streamable == false { return nil }
            let permalink = track.permalink.map { "https://audius.co" + $0 } ?? "https://audius.co"
            return SCTrack(
                id: "audius:" + track.id,
                title: track.title ?? "Без названия",
                artist: track.user?.name ?? track.user?.handle ?? "Неизвестный артист",
                artistURL: track.user?.handle.map { "https://audius.co/\($0)" },
                permalinkURL: permalink,
                artworkURL: track.artwork?["480x480"] ?? track.artwork?["150x150"],
                durationMs: (track.duration ?? 0) * 1000,
                playbackCount: track.play_count,
                likesCount: track.favorite_count,
                genre: track.genre,
                source: .catalog,
                streamURLString: "\(host)/v1/tracks/\(track.id)/stream?app_name=\(appName)",
                artworkLargeURLString: track.artwork?["1000x1000"] ?? track.artwork?["480x480"]
            )
        }
    }

    /// Trending full tracks, optionally within one genre.
    /// Genre values are Audius genre names; an unknown/empty genre
    /// simply returns an empty list (UI shows an empty state).
    static func trending(genre: String? = nil, limit: Int = 30) async throws -> [SCTrack] {
        var query = [URLQueryItem(name: "limit", value: "\(limit)")]
        if let genre {
            query.append(URLQueryItem(name: "genre", value: genre))
        }
        let (response, host): (AudiusResponse, String) =
            try await audiusGet("/v1/tracks/trending", query: query)
        return mapAudius(response.data ?? [], host: host)
    }

    static func searchCatalog(query: String, limit: Int = 30) async throws -> [SCTrack] {
        let (response, host): (AudiusResponse, String) = try await audiusGet(
            "/v1/tracks/search",
            query: [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "limit", value: "\(limit)"),
            ]
        )
        return mapAudius(response.data ?? [], host: host)
    }

    // MARK: Deezer (30-second previews)

    private struct DeezerResponse: Decodable {
        var data: [DeezerTrack]?
    }

    private struct DeezerTrack: Decodable {
        var id: Int
        var title: String?
        var duration: Int?
        var preview: String?
        var link: String?
        var artist: DeezerArtist?
        var album: DeezerAlbum?
    }

    private struct DeezerArtist: Decodable {
        var name: String?
    }

    private struct DeezerAlbum: Decodable {
        var cover_medium: String?
        var cover_big: String?
    }

    private static func deezerGet(_ path: String, query: [URLQueryItem]) async throws -> [SCTrack] {
        var components = URLComponents(string: "https://api.deezer.com" + path)
        components?.queryItems = query
        guard let url = components?.url else { throw CatalogError.decoding }
        let data: Data
        do {
            var request = URLRequest(url: url)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (body, response) = try await deezerSession.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw CatalogError.unavailable("Deezer")
            }
            data = body
        } catch let error as CatalogError {
            throw error
        } catch {
            if Task.isCancelled { throw error }
            throw CatalogError.unavailable("Deezer")
        }
        guard let decoded = try? JSONDecoder().decode(DeezerResponse.self, from: data) else {
            throw CatalogError.decoding
        }
        return (decoded.data ?? []).compactMap { track in
            guard let preview = track.preview, !preview.isEmpty else { return nil }
            return SCTrack(
                id: "deezer:\(track.id)",
                title: track.title ?? "Без названия",
                artist: track.artist?.name ?? "Неизвестный артист",
                permalinkURL: track.link ?? "https://www.deezer.com/track/\(track.id)",
                artworkURL: track.album?.cover_medium ?? track.album?.cover_big,
                durationMs: 30_000, // honest preview length
                source: .deezer,
                streamURLString: preview,
                artworkLargeURLString: track.album?.cover_big ?? track.album?.cover_medium
            )
        }
    }

    static func deezerChart(limit: Int = 30) async throws -> [SCTrack] {
        try await deezerGet("/chart/0/tracks",
                            query: [URLQueryItem(name: "limit", value: "\(limit)")])
    }

    static func deezerSearch(query: String, limit: Int = 30) async throws -> [SCTrack] {
        try await deezerGet("/search", query: [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "\(limit)"),
        ])
    }

    /// Deezer preview URLs are signed and expire, so a track saved in the
    /// library gets a fresh preview URL at play time. Nil on any failure —
    /// the caller falls back to the stored URL.
    static func deezerFreshPreview(trackID: String) async -> URL? {
        let rawID = trackID.hasPrefix("deezer:")
            ? String(trackID.dropFirst("deezer:".count)) : trackID
        guard let url = URL(string: "https://api.deezer.com/track/\(rawID)") else { return nil }
        struct Single: Decodable { var preview: String? }
        guard let (data, _) = try? await deezerSession.data(from: url),
              let decoded = try? JSONDecoder().decode(Single.self, from: data),
              let preview = decoded.preview, !preview.isEmpty
        else { return nil }
        return URL(string: preview)
    }
}
