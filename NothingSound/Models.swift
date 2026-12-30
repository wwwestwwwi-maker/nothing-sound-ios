import Foundation
import Security

// MARK: - Track model (all sources)
// SoundCloud IDs are URNs now ("soundcloud:tracks:123"); older payloads may
// carry a plain number, so `id` decodes from either. Catalog (Audius) and
// Deezer tracks carry prefixed ids ("audius:…", "deezer:…") and a direct
// stream URL, so they play with no API keys at all.

enum TrackSource: String, Codable {
    case catalog    // Audius open catalog, full tracks, no keys
    case deezer     // Deezer chart/search, 30-second previews, no keys
    case soundcloud // official SoundCloud API (optional own keys) / embed link

    var label: String {
        switch self {
        case .catalog: return "Audius"
        case .deezer: return "Deezer"
        case .soundcloud: return "SoundCloud"
        }
    }
}

struct SCTrack: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var title: String
    var artist: String
    var artistURL: String?
    var permalinkURL: String
    var artworkURL: String?
    var durationMs: Int
    var playbackCount: Int?
    var likesCount: Int?
    var genre: String?
    var access: String? // "playable" / "preview" / "blocked"
    var source: TrackSource = .soundcloud
    /// Direct stream URL for catalog/Deezer tracks (no keys needed).
    var streamURLString: String?
    var artworkLargeURLString: String?

    /// True for SoundCloud tracks saved from a pasted link without API
    /// keys: they play through the official embed player, not AVPlayer.
    var isEmbedOnly: Bool {
        source == .soundcloud && !id.hasPrefix("soundcloud:tracks:") && Int(id) == nil
    }

    var isPreview: Bool { source == .deezer }

    var durationSeconds: Double { Double(durationMs) / 1000 }

    var artworkLarge: URL? {
        if let artworkLargeURLString { return URL(string: artworkLargeURLString) }
        guard let artworkURL else { return nil }
        if source == .soundcloud {
            // SoundCloud artwork URLs end with "-large.jpg"; ask for bigger.
            let big = artworkURL.replacingOccurrences(of: "-large", with: "-t500x500")
            return URL(string: big)
        }
        return URL(string: artworkURL)
    }

    var artworkSmall: URL? {
        artworkURL.flatMap { URL(string: $0) }
    }

    init(id: String, title: String, artist: String, artistURL: String? = nil,
         permalinkURL: String, artworkURL: String? = nil, durationMs: Int = 0,
         playbackCount: Int? = nil, likesCount: Int? = nil,
         genre: String? = nil, access: String? = nil,
         source: TrackSource = .soundcloud, streamURLString: String? = nil,
         artworkLargeURLString: String? = nil) {
        self.id = id
        self.title = title
        self.artist = artist
        self.artistURL = artistURL
        self.permalinkURL = permalinkURL
        self.artworkURL = artworkURL
        self.durationMs = durationMs
        self.playbackCount = playbackCount
        self.likesCount = likesCount
        self.genre = genre
        self.access = access
        self.source = source
        self.streamURLString = streamURLString
        self.artworkLargeURLString = artworkLargeURLString
    }

    // API payload shape
    private struct APIUser: Decodable {
        var username: String?
        var permalink_url: String?
    }
    private enum CodingKeys: String, CodingKey {
        case id, title, user, permalink_url, artwork_url, duration
        case playback_count, likes_count, favoritings_count, genre, access
        // local storage keys (our own JSON in Documents)
        case artist, artistURL, permalinkURL, artworkURL, durationMs
        case playbackCount, likesCount
        case source, streamURLString, artworkLargeURLString
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) {
            id = s
        } else if let n = try? c.decode(Int.self, forKey: .id) {
            id = String(n)
        } else {
            id = UUID().uuidString
        }
        title = (try? c.decode(String.self, forKey: .title)) ?? "Без названия"
        if let apiUser = try? c.decode(APIUser.self, forKey: .user) {
            artist = apiUser.username ?? "Неизвестный артист"
            artistURL = apiUser.permalink_url
        } else {
            artist = (try? c.decode(String.self, forKey: .artist)) ?? "Неизвестный артист"
            artistURL = try? c.decode(String.self, forKey: .artistURL)
        }
        permalinkURL = (try? c.decode(String.self, forKey: .permalink_url))
            ?? (try? c.decode(String.self, forKey: .permalinkURL)) ?? ""
        artworkURL = (try? c.decode(String.self, forKey: .artwork_url))
            ?? (try? c.decode(String.self, forKey: .artworkURL))
        durationMs = (try? c.decode(Int.self, forKey: .duration))
            ?? (try? c.decode(Int.self, forKey: .durationMs)) ?? 0
        playbackCount = (try? c.decode(Int.self, forKey: .playback_count))
            ?? (try? c.decode(Int.self, forKey: .playbackCount))
        likesCount = (try? c.decode(Int.self, forKey: .likes_count))
            ?? (try? c.decode(Int.self, forKey: .favoritings_count))
            ?? (try? c.decode(Int.self, forKey: .likesCount))
        genre = try? c.decode(String.self, forKey: .genre)
        access = try? c.decode(String.self, forKey: .access)
        // Fields added in 1.1.0: old library JSON (v1.0.0) has none of
        // them, so decodeIfPresent with defaults — never wipe the library.
        source = ((try? c.decodeIfPresent(TrackSource.self, forKey: .source)) ?? nil) ?? .soundcloud
        streamURLString = try? c.decodeIfPresent(String.self, forKey: .streamURLString)
        artworkLargeURLString = try? c.decodeIfPresent(String.self, forKey: .artworkLargeURLString)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(artist, forKey: .artist)
        try c.encodeIfPresent(artistURL, forKey: .artistURL)
        try c.encode(permalinkURL, forKey: .permalinkURL)
        try c.encodeIfPresent(artworkURL, forKey: .artworkURL)
        try c.encode(durationMs, forKey: .durationMs)
        try c.encodeIfPresent(playbackCount, forKey: .playbackCount)
        try c.encodeIfPresent(likesCount, forKey: .likesCount)
        try c.encodeIfPresent(genre, forKey: .genre)
        try c.encodeIfPresent(access, forKey: .access)
        try c.encode(source, forKey: .source)
        try c.encodeIfPresent(streamURLString, forKey: .streamURLString)
        try c.encodeIfPresent(artworkLargeURLString, forKey: .artworkLargeURLString)
    }

    /// Placeholder for a pasted SoundCloud link (no API keys yet).
    static func fromLink(_ urlString: String) -> SCTrack {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        var title = "Трек с SoundCloud"
        var artist = "SoundCloud"
        if let url = URL(string: trimmed) {
            let parts = url.pathComponents.filter { $0 != "/" }
            if let last = parts.last {
                title = last.replacingOccurrences(of: "-", with: " ").capitalized
            }
            if parts.count >= 2 {
                artist = parts[parts.count - 2].replacingOccurrences(of: "-", with: " ")
            }
        }
        return SCTrack(id: "link:" + trimmed, title: title, artist: artist,
                       permalinkURL: trimmed)
    }
}

struct SCUser: Decodable, Identifiable, Equatable {
    var id: String
    var username: String
    var permalinkURL: String
    var avatarURL: String?
    var followersCount: Int?
    var trackCount: Int?

    private enum CodingKeys: String, CodingKey {
        case id, username, permalink_url, avatar_url, followers_count, track_count
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) { id = s }
        else if let n = try? c.decode(Int.self, forKey: .id) { id = String(n) }
        else { id = UUID().uuidString }
        username = (try? c.decode(String.self, forKey: .username)) ?? "Артист"
        permalinkURL = (try? c.decode(String.self, forKey: .permalink_url)) ?? ""
        avatarURL = try? c.decode(String.self, forKey: .avatar_url)
        followersCount = try? c.decode(Int.self, forKey: .followers_count)
        trackCount = try? c.decode(Int.self, forKey: .track_count)
    }
}

struct SCPlaylist: Decodable, Identifiable, Equatable {
    var id: String
    var title: String
    var permalinkURL: String
    var artworkURL: String?
    var trackCount: Int?
    var artist: String
    var tracks: [SCTrack]?

    private struct APIUser: Decodable { var username: String? }
    private enum CodingKeys: String, CodingKey {
        case id, title, permalink_url, artwork_url, track_count, user, tracks
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) { id = s }
        else if let n = try? c.decode(Int.self, forKey: .id) { id = String(n) }
        else { id = UUID().uuidString }
        title = (try? c.decode(String.self, forKey: .title)) ?? "Плейлист"
        permalinkURL = (try? c.decode(String.self, forKey: .permalink_url)) ?? ""
        artworkURL = try? c.decode(String.self, forKey: .artwork_url)
        trackCount = try? c.decode(Int.self, forKey: .track_count)
        artist = (try? c.decode(APIUser.self, forKey: .user))?.username ?? "SoundCloud"
        tracks = try? c.decode([SCTrack].self, forKey: .tracks)
    }

    var artworkLarge: URL? {
        guard let artworkURL else { return nil }
        return URL(string: artworkURL.replacingOccurrences(of: "-large", with: "-t500x500"))
    }
}

/// /resolve can return a track, a playlist or a user.
struct SCResolved: Decodable {
    var kind: String?
    var track: SCTrack?
    var playlist: SCPlaylist?
    var user: SCUser?

    private enum CodingKeys: String, CodingKey { case kind }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try? c.decode(String.self, forKey: .kind)
        switch kind {
        case "track": track = try? SCTrack(from: decoder)
        case "playlist": playlist = try? SCPlaylist(from: decoder)
        case "user": user = try? SCUser(from: decoder)
        default:
            track = try? SCTrack(from: decoder)
        }
    }
}

// MARK: - Local library (favorites / history / own playlists, JSON in Documents)

struct LocalPlaylist: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var tracks: [SCTrack] = []
}

private struct LibraryData: Codable {
    var favorites: [SCTrack] = []
    var history: [SCTrack] = []
    var playlists: [LocalPlaylist] = []
}

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var favorites: [SCTrack] = []
    @Published private(set) var history: [SCTrack] = []
    @Published private(set) var playlists: [LocalPlaylist] = []

    private let fileURL: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("library.json")
    }()

    init() { load() }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(LibraryData.self, from: data)
        else { return }
        favorites = decoded.favorites
        history = decoded.history
        playlists = decoded.playlists
    }

    private func save() {
        let data = LibraryData(favorites: favorites, history: history, playlists: playlists)
        if let encoded = try? JSONEncoder().encode(data) {
            try? encoded.write(to: fileURL, options: .atomic)
        }
    }

    func isFavorite(_ track: SCTrack) -> Bool {
        favorites.contains { $0.id == track.id }
    }

    func toggleFavorite(_ track: SCTrack) {
        if isFavorite(track) {
            favorites.removeAll { $0.id == track.id }
        } else {
            favorites.insert(track, at: 0)
        }
        save()
    }

    func addToHistory(_ track: SCTrack) {
        history.removeAll { $0.id == track.id }
        history.insert(track, at: 0)
        if history.count > 100 { history = Array(history.prefix(100)) }
        save()
    }

    func clearHistory() {
        history = []
        save()
    }

    @discardableResult
    func createPlaylist(name: String) -> LocalPlaylist {
        let playlist = LocalPlaylist(name: name)
        playlists.insert(playlist, at: 0)
        save()
        return playlist
    }

    func renamePlaylist(id: UUID, name: String) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].name = name
        save()
    }

    func deletePlaylist(id: UUID) {
        playlists.removeAll { $0.id == id }
        save()
    }

    func add(_ track: SCTrack, toPlaylist id: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].tracks.removeAll { $0.id == track.id }
        playlists[i].tracks.append(track)
        save()
    }

    func remove(trackID: String, fromPlaylist id: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].tracks.removeAll { $0.id == trackID }
        save()
    }
}

// MARK: - Keychain (API keys never go to UserDefaults)

enum Keychain {
    private static let service = "com.tima.nothingsound"

    static func set(_ value: String?, for key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(query as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var add = query
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - Formatting helpers

enum Fmt {
    static func duration(seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    static func count(_ n: Int?) -> String? {
        guard let n else { return nil }
        if n >= 1_000_000 {
            return String(format: "%.1fM", Double(n) / 1_000_000)
                .replacingOccurrences(of: ".0M", with: "M")
        }
        if n >= 1_000 {
            return String(format: "%.1fK", Double(n) / 1_000)
                .replacingOccurrences(of: ".0K", with: "K")
        }
        return "\(n)"
    }
}
