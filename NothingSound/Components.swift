import SwiftUI
import WebKit

// MARK: - Artwork

struct ArtworkView: View {
    let url: URL?
    var size: CGFloat = 52
    var corner: CGFloat = 10
    @Environment(\.nTheme) private var theme

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    theme.surface2
                    DotRing(progress: 0.25, dots: 24, color: theme.muted,
                            dimColor: theme.faint.opacity(0.5))
                        .frame(width: size * 0.62, height: size * 0.62)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

// MARK: - Track row

struct TrackRow: View {
    let track: SCTrack
    var queue: [SCTrack] = []
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var library: LibraryStore
    @State private var showAddToPlaylist = false

    private var isCurrent: Bool { player.current?.id == track.id }

    var body: some View {
        Button {
            haptic(.light)
            if isCurrent, !track.isEmbedOnly {
                player.togglePlayPause()
            } else {
                player.play(track: track, in: queue.isEmpty ? [track] : queue)
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    ArtworkView(url: track.artworkSmall ?? track.artworkLarge)
                    if isCurrent {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.black.opacity(0.45))
                            .frame(width: 52, height: 52)
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isCurrent ? theme.red : theme.text)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if track.isPreview {
                    Text("30 СЕК")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(theme.onRed)
                        .padding(.horizontal, 7)
                        .frame(height: 18)
                        .background(Capsule().fill(theme.red))
                }
                if library.isFavorite(track) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.red)
                }
                if track.durationMs > 0 {
                    Text(Fmt.duration(seconds: track.durationSeconds))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(theme.muted)
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                library.toggleFavorite(track)
            } label: {
                Label(library.isFavorite(track) ? "Убрать из избранного" : "В избранное",
                      systemImage: library.isFavorite(track) ? "heart.slash" : "heart")
            }
            Button {
                showAddToPlaylist = true
            } label: {
                Label("Добавить в плейлист", systemImage: "text.badge.plus")
            }
            if let url = URL(string: track.permalinkURL), !track.permalinkURL.isEmpty {
                Link(destination: url) {
                    Label("Открыть оригинал · \(track.source.label)", systemImage: "arrow.up.right.square")
                }
            }
        }
        .sheet(isPresented: $showAddToPlaylist) {
            AddToPlaylistSheet(track: track)
        }
    }

    private var subtitle: String {
        var parts = [track.artist]
        if let plays = Fmt.count(track.playbackCount) { parts.append("▶ \(plays)") }
        if let likes = Fmt.count(track.likesCount) { parts.append("♥ \(likes)") }
        switch track.source {
        case .catalog:
            if let genre = track.genre, !genre.isEmpty { parts.append(genre) }
        case .deezer:
            parts.append("превью")
        case .soundcloud:
            if track.isEmbedOnly { parts.append("по ссылке") }
        }
        return parts.joined(separator: "  ·  ")
    }
}

/// Horizontal genre card on Home.
struct TrackCard: View {
    let track: SCTrack
    var queue: [SCTrack] = []
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var player: PlayerManager

    var body: some View {
        Button {
            haptic(.light)
            player.play(track: track, in: queue.isEmpty ? [track] : queue)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ArtworkView(url: track.artworkLarge, size: 132, corner: 14)
                    if track.isPreview {
                        Text("30 СЕК")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(theme.onRed)
                            .padding(.horizontal, 7)
                            .frame(height: 18)
                            .background(Capsule().fill(theme.red))
                            .padding(8)
                    }
                }
                Text(track.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(player.current?.id == track.id ? theme.red : theme.text)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
            .frame(width: 132, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Chips

struct Chip: View {
    let title: String
    var selected: Bool = false
    let theme: NTheme
    let action: () -> Void

    var body: some View {
        Button {
            haptic(.light)
            action()
        } label: {
            Text(title.uppercased())
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(selected ? theme.onRed : theme.text)
                .padding(.horizontal, 16)
                .frame(height: 36)
                .background(Capsule().fill(selected ? theme.red : theme.surface2))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Optional SoundCloud keys note (never blocks the app)

struct OptionalKeysCard: View {
    let theme: NTheme
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "SoundCloud · необязательно", theme: theme)
            Text("Каталог полных треков и хиты-превью работают без ключей. Свои ключи SoundCloud API нужны только для поиска внутри SoundCloud — если захочешь, добавь их в Настройках.")
                .font(.system(size: 13))
                .foregroundStyle(theme.muted)
            Button {
                haptic(.light)
                onOpenSettings()
            } label: {
                MonoLabel(text: "Открыть настройки", color: theme.red)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface))
    }
}

// MARK: - Nothing-style loading / error states

/// Pulsing dot ring while a catalog loads (Audius can take a while).
struct DotLoadingView: View {
    let theme: NTheme
    var text: String = "Загружаю…"

    var body: some View {
        VStack(spacing: 16) {
            TimelineView(.animation(minimumInterval: 0.05)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let pulse = 0.5 + 0.5 * sin(t * 2.2)
                DotRing(progress: 0.15 + 0.7 * pulse, dots: 36,
                        color: theme.text, dimColor: theme.faint.opacity(0.6))
                    .frame(width: 84, height: 84)
                    .scaleEffect(0.94 + 0.06 * pulse)
            }
            MonoLabel(text: text, size: 11, color: theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
    }
}

struct CatalogErrorCard: View {
    let message: String
    let theme: NTheme
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(theme.red)
            PillButton(title: "Повторить", icon: "arrow.clockwise", theme: theme, action: onRetry)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface))
    }
}

// MARK: - Paste-a-link card

struct LinkPasteCard: View {
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var player: PlayerManager
    @State private var link = ""
    @State private var showError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "Слушать по ссылке", theme: theme)
            HStack(spacing: 10) {
                TextField("soundcloud.com/артист/трек", text: $link)
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundStyle(theme.text)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                    .background(Capsule().fill(theme.surface2))
                CircleIconButton(icon: "play.fill", size: 48, filled: true, red: true, theme: theme) {
                    open()
                }
            }
            HStack(spacing: 8) {
                Button("Вставить из буфера") {
                    if let pasted = UIPasteboard.general.string {
                        link = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.red)
                Spacer()
                MonoLabel(text: "официальный плеер", size: 10, color: theme.muted)
            }
            if showError {
                Text("Это не похоже на ссылку SoundCloud. Нужна вида soundcloud.com/артист/трек")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.red)
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface))
    }

    private func open() {
        var value = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.hasPrefix("http") { value = "https://" + value }
        guard let url = URL(string: value),
              let host = url.host, host.contains("soundcloud.com")
        else {
            showError = true
            return
        }
        showError = false
        player.embedTrack = SCTrack.fromLink(value)
    }
}

// MARK: - Official embed player (w.soundcloud.com/player)

struct EmbedWebView: UIViewRepresentable {
    let permalinkURL: String

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let encoded = permalinkURL.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? permalinkURL
        let urlString = "https://w.soundcloud.com/player/?url=\(encoded)"
            + "&color=%23D61721&auto_play=true&hide_related=true"
            + "&show_comments=false&show_user=true&show_reposts=false&visual=true"
        if webView.url?.absoluteString != urlString, let url = URL(string: urlString) {
            webView.load(URLRequest(url: url))
        }
    }
}

struct EmbedSheet: View {
    let track: SCTrack
    @Environment(\.nTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var api: SoundCloudAPI
    @EnvironmentObject private var player: PlayerManager
    @State private var resolved: SCTrack?
    @State private var saved = false

    private var shown: SCTrack { resolved ?? track }

    var body: some View {
        ZStack {
            theme.bg.ignoresSafeArea()
            DotTexture(theme: theme).ignoresSafeArea()
            VStack(spacing: 16) {
                HStack {
                    MonoLabel(text: "SoundCloud · плеер", color: theme.muted)
                    Spacer()
                    CircleIconButton(icon: "xmark", size: 38, theme: theme) { dismiss() }
                }
                EmbedWebView(permalinkURL: track.permalinkURL)
                    .frame(height: 380)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                VStack(spacing: 4) {
                    Text(shown.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(theme.text)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    MonoLabel(text: shown.artist, color: theme.muted)
                }
                HStack(spacing: 10) {
                    PillButton(title: saved ? "Сохранено" : "В библиотеку",
                               icon: saved ? "checkmark" : "heart",
                               filled: saved, red: saved, theme: theme) {
                        library.toggleFavorite(shown)
                        saved = library.isFavorite(shown)
                        if saved { hapticSuccess() }
                    }
                    if resolved != nil {
                        PillButton(title: "Слушать в приложении", icon: "play.fill",
                                   filled: true, theme: theme) {
                            dismiss()
                            player.play(track: shown, in: [shown])
                        }
                    }
                }
                if let url = URL(string: track.permalinkURL) {
                    Link(destination: url) {
                        MonoLabel(text: "Открыть оригинал на SoundCloud", color: theme.red)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .presentationDetents([.large])
        .task {
            saved = library.isFavorite(track)
            library.addToHistory(track)
            // With API keys we can turn the link into a real track.
            if api.hasCredentials, track.isEmbedOnly,
               let result = try? await api.resolve(url: track.permalinkURL),
               let real = result.track {
                resolved = real
                saved = library.isFavorite(real)
            }
        }
    }
}

// MARK: - Add to playlist

struct AddToPlaylistSheet: View {
    let track: SCTrack
    @Environment(\.nTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: LibraryStore
    @State private var newName = ""

    var body: some View {
        ZStack {
            theme.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    MonoLabel(text: "Добавить в плейлист", color: theme.muted)
                    Spacer()
                    CircleIconButton(icon: "xmark", size: 38, theme: theme) { dismiss() }
                }
                Text(track.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(theme.text)
                    .lineLimit(2)
                if library.playlists.isEmpty {
                    Text("Плейлистов пока нет — создай первый ниже.")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.muted)
                } else {
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(library.playlists) { playlist in
                                Button {
                                    library.add(track, toPlaylist: playlist.id)
                                    hapticSuccess()
                                    dismiss()
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "music.note.list")
                                            .foregroundStyle(theme.red)
                                        Text(playlist.name)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(theme.text)
                                        Spacer()
                                        MonoLabel(text: "\(playlist.tracks.count)", color: theme.muted)
                                    }
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Divider().overlay(theme.line)
                            }
                        }
                    }
                }
                HStack(spacing: 10) {
                    TextField("Новый плейлист", text: $newName)
                        .font(.system(size: 14))
                        .foregroundStyle(theme.text)
                        .padding(.horizontal, 16)
                        .frame(height: 48)
                        .background(Capsule().fill(theme.surface2))
                    CircleIconButton(icon: "plus", size: 48, filled: true, red: true, theme: theme) {
                        let name = newName.trimmingCharacters(in: .whitespaces)
                        guard !name.isEmpty else { return }
                        let playlist = library.createPlaylist(name: name)
                        library.add(track, toPlaylist: playlist.id)
                        hapticSuccess()
                        dismiss()
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Artist / playlist detail sheets (API)

struct ArtistSheet: View {
    let user: SCUser
    @Environment(\.nTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var api: SoundCloudAPI
    @State private var tracks: [SCTrack] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        ZStack {
            theme.bg.ignoresSafeArea()
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    ArtworkView(url: user.avatarURL.flatMap { URL(string: $0) }, size: 64, corner: 32)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(user.username)
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(theme.text)
                            .lineLimit(1)
                        MonoLabel(text: subtitle, color: theme.muted)
                    }
                    Spacer()
                    CircleIconButton(icon: "xmark", size: 38, theme: theme) { dismiss() }
                }
                content
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .presentationDetents([.large])
        .task {
            do {
                tracks = try await api.userTracks(userID: user.id)
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "Ошибка загрузки."
            }
            loading = false
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if let followers = Fmt.count(user.followersCount) { parts.append("\(followers) подписчиков") }
        if let count = user.trackCount { parts.append("\(count) треков") }
        return parts.isEmpty ? "SoundCloud" : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var content: some View {
        if loading {
            ProgressView().tint(theme.red).padding(.top, 40)
        } else if let error {
            Text(error).font(.system(size: 14)).foregroundStyle(theme.red)
                .multilineTextAlignment(.center).padding(.top, 30)
        } else if tracks.isEmpty {
            Text("У артиста нет доступных для стрима треков.")
                .font(.system(size: 14)).foregroundStyle(theme.muted).padding(.top, 30)
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(tracks) { track in
                        TrackRow(track: track, queue: tracks)
                    }
                }
            }
        }
    }
}

struct PlaylistSheet: View {
    let playlist: SCPlaylist
    @Environment(\.nTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var api: SoundCloudAPI
    @State private var tracks: [SCTrack] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        ZStack {
            theme.bg.ignoresSafeArea()
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    ArtworkView(url: playlist.artworkLarge, size: 64, corner: 14)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(playlist.title)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(theme.text)
                            .lineLimit(2)
                        MonoLabel(text: playlist.artist, color: theme.muted)
                    }
                    Spacer()
                    CircleIconButton(icon: "xmark", size: 38, theme: theme) { dismiss() }
                }
                if loading {
                    ProgressView().tint(theme.red).padding(.top, 40)
                } else if let error {
                    Text(error).font(.system(size: 14)).foregroundStyle(theme.red)
                        .multilineTextAlignment(.center).padding(.top, 30)
                } else if tracks.isEmpty {
                    Text("В плейлисте нет доступных для стрима треков.")
                        .font(.system(size: 14)).foregroundStyle(theme.muted).padding(.top, 30)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(tracks) { track in
                                TrackRow(track: track, queue: tracks)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .presentationDetents([.large])
        .task {
            if let embedded = playlist.tracks, !embedded.isEmpty {
                tracks = embedded
                loading = false
                return
            }
            do {
                let full = try await api.playlist(id: playlist.id)
                tracks = full.tracks ?? []
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "Ошибка загрузки."
            }
            loading = false
        }
    }
}
