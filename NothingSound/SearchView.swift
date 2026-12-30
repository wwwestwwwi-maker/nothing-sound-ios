import SwiftUI

enum SearchKind: String, CaseIterable {
    case tracks = "Треки"
    case users = "Артисты"
    case playlists = "Плейлисты"
}

struct SearchView: View {
    @Binding var selectedTab: Int
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var api: SoundCloudAPI
    @State private var query = ""
    @State private var kind: SearchKind = .tracks
    @State private var tracks: [SCTrack] = []
    @State private var users: [SCUser] = []
    @State private var playlists: [SCPlaylist] = []
    @State private var loading = false
    @State private var error: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var selectedUser: SCUser?
    @State private var selectedPlaylist: SCPlaylist?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppHeader(theme: theme)
                    .padding(.top, 8)
                MonoLabel(text: "Поиск", size: 13, color: theme.muted)

                if !api.hasCredentials {
                    ConnectCard(theme: theme) { selectedTab = 3 }
                    LinkPasteCard()
                } else {
                    searchField
                    HStack(spacing: 8) {
                        ForEach(SearchKind.allCases, id: \.self) { item in
                            Chip(title: item.rawValue, selected: kind == item, theme: theme) {
                                kind = item
                                scheduleSearch()
                            }
                        }
                        Spacer()
                    }
                    results
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(theme.bg)
        .sheet(item: $selectedUser) { user in ArtistSheet(user: user) }
        .sheet(item: $selectedPlaylist) { playlist in PlaylistSheet(playlist: playlist) }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(theme.muted)
            TextField("Трек, артист, жанр…", text: $query)
                .font(.system(size: 15))
                .foregroundStyle(theme.text)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { scheduleSearch(debounce: false) }
            if !query.isEmpty {
                Button {
                    query = ""
                    tracks = []; users = []; playlists = []
                    error = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 52)
        .background(Capsule().fill(theme.surface2))
        .onChange(of: query) { _, _ in scheduleSearch() }
    }

    @ViewBuilder
    private var results: some View {
        if loading {
            HStack { Spacer(); ProgressView().tint(theme.red); Spacer() }
                .padding(.vertical, 30)
        } else if let error {
            Text(error)
                .font(.system(size: 14))
                .foregroundStyle(theme.red)
                .padding(.vertical, 10)
        } else if query.trimmingCharacters(in: .whitespaces).isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: "Быстрый поиск", theme: theme)
                FlowChips(items: ["lofi", "phonk", "electronic", "hip-hop",
                                  "rock", "jazz", "ambient", "house", "techno"],
                          theme: theme) { value in
                    query = value
                }
            }
        } else {
            switch kind {
            case .tracks:
                if tracks.isEmpty { emptyText("Треков не нашлось.") }
                ForEach(tracks) { track in
                    TrackRow(track: track, queue: tracks)
                }
            case .users:
                if users.isEmpty { emptyText("Артистов не нашлось.") }
                ForEach(users) { user in
                    Button {
                        haptic(.light)
                        selectedUser = user
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkView(url: user.avatarURL.flatMap { URL(string: $0) },
                                        size: 52, corner: 26)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(user.username)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(theme.text)
                                    .lineLimit(1)
                                Text(userSubtitle(user))
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(theme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.muted)
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            case .playlists:
                if playlists.isEmpty { emptyText("Плейлистов не нашлось.") }
                ForEach(playlists) { playlist in
                    Button {
                        haptic(.light)
                        selectedPlaylist = playlist
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkView(url: playlist.artworkLarge)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(playlist.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(theme.text)
                                    .lineLimit(1)
                                Text(playlistSubtitle(playlist))
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(theme.muted)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.muted)
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func emptyText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(theme.muted)
            .padding(.vertical, 10)
    }

    private func userSubtitle(_ user: SCUser) -> String {
        var parts: [String] = []
        if let followers = Fmt.count(user.followersCount) { parts.append("\(followers) подписчиков") }
        if let count = user.trackCount { parts.append("\(count) треков") }
        return parts.isEmpty ? "SoundCloud" : parts.joined(separator: " · ")
    }

    private func playlistSubtitle(_ playlist: SCPlaylist) -> String {
        var parts = [playlist.artist]
        if let count = playlist.trackCount { parts.append("\(count) треков") }
        return parts.joined(separator: " · ")
    }

    private func scheduleSearch(debounce: Bool = true) {
        searchTask?.cancel()
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = kind
        guard !query.isEmpty else {
            loading = false
            return
        }
        searchTask = Task {
            if debounce {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled else { return }
            }
            loading = true
            error = nil
            do {
                switch kind {
                case .tracks: tracks = try await api.searchTracks(query: query)
                case .users: users = try await api.searchUsers(query: query)
                case .playlists: playlists = try await api.searchPlaylists(query: query)
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.error = (error as? LocalizedError)?.errorDescription
                    ?? "Ошибка поиска."
            }
            if !Task.isCancelled { loading = false }
        }
    }
}

/// Simple chip rows, three per row so nothing overflows a phone width.
struct FlowChips: View {
    let items: [String]
    let theme: NTheme
    let onPick: (String) -> Void

    var body: some View {
        let rows = stride(from: 0, to: items.count, by: 3).map {
            Array(items[$0..<min($0 + 3, items.count)])
        }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { item in
                        Chip(title: item, theme: theme) { onPick(item) }
                    }
                }
            }
        }
    }
}
