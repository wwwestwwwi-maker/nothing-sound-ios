import SwiftUI

// MARK: - Mini player (above the tab bar)

struct MiniPlayer: View {
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var player: PlayerManager
    let onExpand: () -> Void

    var body: some View {
        if let track = player.current {
            VStack(spacing: 0) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(theme.line)
                        Rectangle().fill(theme.red)
                            .frame(width: geo.size.width * player.progress)
                    }
                }
                .frame(height: 2)

                HStack(spacing: 12) {
                    ArtworkView(url: track.artworkLarge, size: 46, corner: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.text)
                            .lineLimit(1)
                        Text(track.artist)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if player.isLoading {
                        ProgressView().tint(theme.red)
                            .frame(width: 44, height: 44)
                    } else {
                        CircleIconButton(icon: player.isPlaying ? "pause.fill" : "play.fill",
                                         size: 44, filled: true, red: true, theme: theme) {
                            player.togglePlayPause()
                        }
                    }
                    CircleIconButton(icon: "forward.fill", size: 44, theme: theme) {
                        player.next()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(theme.surface)
                    .shadow(color: Color.black.opacity(theme.dark ? 0.5 : 0.15),
                            radius: 16, y: 6)
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 12)
            .onTapGesture { onExpand() }
        }
    }
}

// MARK: - Full-screen player

struct FullPlayerView: View {
    @Environment(\.nTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var library: LibraryStore
    @State private var showAddToPlaylist = false
    @State private var scrubbing: Double? // 0...1 while dragging the waveform

    var body: some View {
        ZStack {
            theme.bg.ignoresSafeArea()
            DotTexture(theme: theme).ignoresSafeArea()

            if let track = player.current {
                VStack(spacing: 18) {
                    HStack {
                        MonoLabel(text: "Сейчас играет", color: theme.muted)
                        Spacer()
                        CircleIconButton(icon: "chevron.down", size: 38, theme: theme) {
                            dismiss()
                        }
                    }

                    ZStack {
                        DotRing(progress: displayProgress, dots: 72,
                                color: theme.text, dimColor: theme.faint.opacity(0.55))
                        ArtworkView(url: track.artworkLarge, size: 228, corner: 114)
                    }
                    .frame(width: 300, height: 300)
                    .padding(.top, 6)

                    VStack(spacing: 5) {
                        Text(track.title)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(theme.text)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        MonoLabel(text: track.artist, size: 12, color: theme.muted)
                        if let meta = metaLine(track) {
                            MonoLabel(text: meta, size: 10, color: theme.faint)
                        }
                    }
                    .padding(.horizontal, 8)

                    waveform(track: track)

                    HStack {
                        Text(Fmt.duration(seconds: displayTime))
                        Spacer()
                        Text("-" + Fmt.duration(seconds: max(0, player.duration - displayTime)))
                    }
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(theme.muted)

                    controls(track: track)

                    if let error = player.errorMessage {
                        Text(error)
                            .font(.system(size: 13))
                            .foregroundStyle(theme.red)
                            .multilineTextAlignment(.center)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 24)
                .sheet(isPresented: $showAddToPlaylist) {
                    AddToPlaylistSheet(track: track)
                }
            } else {
                VStack(spacing: 14) {
                    DotRing(progress: 0.1, dots: 48, color: theme.muted,
                            dimColor: theme.faint.opacity(0.6))
                        .frame(width: 120, height: 120)
                    Text("Ничего не играет")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.muted)
                    PillButton(title: "Закрыть", theme: theme) { dismiss() }
                }
                .padding(24)
            }
        }
        .presentationDetents([.large])
    }

    private var displayProgress: Double {
        scrubbing ?? player.progress
    }

    private var displayTime: Double {
        if let scrubbing { return scrubbing * player.duration }
        return player.currentTime
    }

    private func metaLine(_ track: SCTrack) -> String? {
        var parts: [String] = [track.isPreview
            ? "\(track.source.label) · превью 30 сек"
            : track.source.label]
        if let genre = track.genre, !genre.isEmpty { parts.append(genre) }
        if let plays = Fmt.count(track.playbackCount) { parts.append("▶ \(plays)") }
        if let likes = Fmt.count(track.likesCount) { parts.append("♥ \(likes)") }
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }

    /// Decorative bar waveform (deterministic per track), filled by progress.
    /// Drag / tap to seek. It is a visual, not the track's real waveform data.
    private func waveform(track: SCTrack) -> some View {
        let bars = Waveform.bars(seed: track.id, count: 48)
        return GeometryReader { geo in
            HStack(alignment: .center, spacing: 3) {
                ForEach(Array(bars.enumerated()), id: \.offset) { index, height in
                    let fraction = Double(index) / Double(max(1, bars.count - 1))
                    Capsule()
                        .fill(fraction <= displayProgress ? theme.red : theme.faint.opacity(0.7))
                        .frame(width: max(2, (geo.size.width - 3 * CGFloat(bars.count - 1)) / CGFloat(bars.count)),
                               height: 8 + height * 44)
                }
            }
            .frame(width: geo.size.width, height: 56)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        scrubbing = min(1, max(0, value.location.x / geo.size.width))
                    }
                    .onEnded { value in
                        let fraction = min(1, max(0, value.location.x / geo.size.width))
                        if player.duration > 0 {
                            player.seek(to: fraction * player.duration)
                        }
                        scrubbing = nil
                    }
            )
        }
        .frame(height: 56)
    }

    private func controls(track: SCTrack) -> some View {
        VStack(spacing: 20) {
            HStack(spacing: 14) {
                CircleIconButton(icon: "shuffle", size: 46, active: player.shuffle, theme: theme) {
                    player.shuffle.toggle()
                }
                CircleIconButton(icon: "backward.fill", size: 54, theme: theme) {
                    player.previous()
                }
                if player.isLoading {
                    ZStack {
                        Circle().fill(theme.red).frame(width: 76, height: 76)
                        ProgressView().tint(.white)
                    }
                } else {
                    CircleIconButton(icon: player.isPlaying ? "pause.fill" : "play.fill",
                                     size: 76, filled: true, red: true, theme: theme) {
                        player.togglePlayPause()
                    }
                }
                CircleIconButton(icon: "forward.fill", size: 54, theme: theme) {
                    player.next()
                }
                CircleIconButton(icon: player.repeatMode.icon, size: 46,
                                 active: player.repeatMode != .off, theme: theme) {
                    player.cycleRepeat()
                }
            }
            HStack(spacing: 14) {
                CircleIconButton(icon: library.isFavorite(track) ? "heart.fill" : "heart",
                                 size: 46, active: library.isFavorite(track), theme: theme) {
                    library.toggleFavorite(track)
                }
                CircleIconButton(icon: "text.badge.plus", size: 46, theme: theme) {
                    showAddToPlaylist = true
                }
                if let url = URL(string: track.permalinkURL), !track.permalinkURL.isEmpty {
                    Link(destination: url) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(theme.text)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(theme.surface2))
                    }
                }
                if let url = URL(string: track.permalinkURL), !track.permalinkURL.isEmpty {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(theme.text)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(theme.surface2))
                    }
                }
            }
            MonoLabel(text: player.repeatMode.label
                      + (player.shuffle ? " · шаффл" : "")
                      + queueLabel,
                      size: 10, color: theme.muted)
        }
    }

    private var queueLabel: String {
        guard let current = player.current,
              let index = player.queue.firstIndex(where: { $0.id == current.id }),
              player.queue.count > 1
        else { return "" }
        return " · \(index + 1)/\(player.queue.count)"
    }
}

enum Waveform {
    /// Deterministic pseudo-random bar heights (0...1) from a seed string.
    static func bars(seed: String, count: Int) -> [Double] {
        var state: UInt64 = 1469598103934665603
        for byte in seed.utf8 {
            state ^= UInt64(byte)
            state &*= 1099511628211
        }
        var result: [Double] = []
        for i in 0..<count {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let raw = Double((state >> 33) % 1000) / 1000
            // Gentle envelope so it reads like a waveform, not noise.
            let envelope = 0.45 + 0.55 * sin(Double(i) / Double(max(1, count - 1)) * .pi)
            result.append(min(1, 0.15 + raw * envelope))
        }
        return result
    }
}
