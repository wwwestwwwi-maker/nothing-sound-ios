import SwiftUI

enum LibrarySection: String, CaseIterable {
    case favorites = "Избранное"
    case playlists = "Плейлисты"
    case history = "История"
}

struct LibraryView: View {
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var library: LibraryStore
    @State private var section: LibrarySection = .favorites
    @State private var showNewPlaylist = false
    @State private var newPlaylistName = ""
    @State private var openPlaylist: LocalPlaylist?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppHeader(theme: theme)
                    .padding(.top, 8)
                MonoLabel(text: "Библиотека · локально на устройстве", size: 13, color: theme.muted)

                HStack(spacing: 8) {
                    ForEach(LibrarySection.allCases, id: \.self) { item in
                        Chip(title: item.rawValue, selected: section == item, theme: theme) {
                            section = item
                        }
                    }
                    Spacer()
                }

                switch section {
                case .favorites: favoritesList
                case .playlists: playlistsList
                case .history: historyList
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(theme.bg)
        .alert("Новый плейлист", isPresented: $showNewPlaylist) {
            TextField("Название", text: $newPlaylistName)
            Button("Создать") {
                let name = newPlaylistName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { library.createPlaylist(name: name) }
                newPlaylistName = ""
            }
            Button("Отмена", role: .cancel) { newPlaylistName = "" }
        }
        .sheet(item: $openPlaylist) { playlist in
            LocalPlaylistSheet(playlistID: playlist.id)
        }
    }

    @ViewBuilder
    private var favoritesList: some View {
        if library.favorites.isEmpty {
            emptyState(icon: "heart",
                       text: "Пока пусто. Жми сердечко на треке — он появится здесь и останется после перезапуска.")
        } else {
            ForEach(library.favorites) { track in
                TrackRow(track: track, queue: library.favorites)
            }
        }
    }

    @ViewBuilder
    private var playlistsList: some View {
        PillButton(title: "Новый плейлист", icon: "plus", filled: true, red: true, theme: theme) {
            showNewPlaylist = true
        }
        if library.playlists.isEmpty {
            emptyState(icon: "music.note.list",
                       text: "Своих плейлистов пока нет. Создай первый кнопкой выше или через меню трека.")
        } else {
            ForEach(library.playlists) { playlist in
                Button {
                    haptic(.light)
                    openPlaylist = playlist
                } label: {
                    HStack(spacing: 12) {
                        ArtworkView(url: playlist.tracks.first?.artworkLarge, size: 56, corner: 12)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(playlist.name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(theme.text)
                                .lineLimit(1)
                            MonoLabel(text: "\(playlist.tracks.count) треков", color: theme.muted)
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
                .contextMenu {
                    Button(role: .destructive) {
                        library.deletePlaylist(id: playlist.id)
                    } label: {
                        Label("Удалить плейлист", systemImage: "trash")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var historyList: some View {
        if library.history.isEmpty {
            emptyState(icon: "clock.arrow.circlepath",
                       text: "История пуста. Включи что-нибудь — треки появятся здесь.")
        } else {
            ForEach(library.history) { track in
                TrackRow(track: track, queue: library.history)
            }
            PillButton(title: "Очистить историю", icon: "trash", theme: theme) {
                library.clearHistory()
            }
            .padding(.top, 8)
        }
    }

    private func emptyState(icon: String, text: String) -> some View {
        VStack(spacing: 14) {
            DotRing(progress: 0.15, dots: 36, color: theme.muted,
                    dimColor: theme.faint.opacity(0.6))
                .frame(width: 84, height: 84)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(theme.muted)
                )
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface))
    }
}

struct LocalPlaylistSheet: View {
    let playlistID: UUID
    @Environment(\.nTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerManager
    @State private var showRename = false
    @State private var renameText = ""

    private var playlist: LocalPlaylist? {
        library.playlists.first { $0.id == playlistID }
    }

    var body: some View {
        ZStack {
            theme.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    ArtworkView(url: playlist?.tracks.first?.artworkLarge, size: 64, corner: 14)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(playlist?.name ?? "Плейлист")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(theme.text)
                            .lineLimit(2)
                        MonoLabel(text: "\(playlist?.tracks.count ?? 0) треков · локально",
                                  color: theme.muted)
                    }
                    Spacer()
                    CircleIconButton(icon: "xmark", size: 38, theme: theme) { dismiss() }
                }

                if let playlist, !playlist.tracks.isEmpty {
                    HStack(spacing: 10) {
                        PillButton(title: "Слушать", icon: "play.fill",
                                   filled: true, red: true, theme: theme) {
                            if let first = playlist.tracks.first {
                                player.play(track: first, in: playlist.tracks)
                            }
                        }
                        CircleIconButton(icon: "shuffle", size: 54, theme: theme) {
                            player.shuffle = true
                            if let pick = playlist.tracks.randomElement() {
                                player.play(track: pick, in: playlist.tracks)
                            }
                        }
                        CircleIconButton(icon: "pencil", size: 54, theme: theme) {
                            renameText = playlist.name
                            showRename = true
                        }
                    }
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(playlist.tracks) { track in
                                TrackRow(track: track, queue: playlist.tracks)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            library.remove(trackID: track.id, fromPlaylist: playlistID)
                                        } label: {
                                            Label("Убрать из плейлиста", systemImage: "minus.circle")
                                        }
                                    }
                            }
                        }
                    }
                } else {
                    Text("Плейлист пуст. Добавляй треки через долгое нажатие на трек → «Добавить в плейлист».")
                        .font(.system(size: 14))
                        .foregroundStyle(theme.muted)
                        .padding(.top, 20)
                    Spacer()
                }
            }
            .padding(20)
        }
        .presentationDetents([.large])
        .alert("Переименовать", isPresented: $showRename) {
            TextField("Название", text: $renameText)
            Button("Сохранить") {
                let name = renameText.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { library.renamePlaylist(id: playlistID, name: name) }
            }
            Button("Отмена", role: .cancel) {}
        }
    }
}
