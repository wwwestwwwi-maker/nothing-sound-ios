import AVFoundation
import Foundation
import MediaPlayer
import UIKit

enum RepeatMode: Int, CaseIterable {
    case off, all, one
    var icon: String {
        switch self {
        case .off, .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
    var label: String {
        switch self {
        case .off: return "Повтор выкл"
        case .all: return "Повтор очереди"
        case .one: return "Повтор трека"
        }
    }
}

@MainActor
final class PlayerManager: ObservableObject {
    @Published private(set) var current: SCTrack?
    @Published private(set) var queue: [SCTrack] = []
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var shuffle = false
    @Published var repeatMode: RepeatMode = .off
    @Published var errorMessage: String?
    /// Set when an embed-only track (saved from a link) is tapped;
    /// the root view presents the official embed player for it.
    @Published var embedTrack: SCTrack?

    weak var api: SoundCloudAPI?
    weak var library: LibraryStore?

    private let player = AVPlayer()
    private var endObserver: NSObjectProtocol?
    private var artworkCache: [String: UIImage] = [:]
    private var playTask: Task<Void, Never>?

    var progress: Double {
        duration > 0 ? min(1, currentTime / duration) : 0
    }

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.currentTime = time.seconds.isFinite ? time.seconds : 0
                if let itemDuration = self.player.currentItem?.duration.seconds,
                   itemDuration.isFinite, itemDuration > 0 {
                    self.duration = itemDuration
                }
            }
        }
        setupRemoteCommands()
    }

    // MARK: Playback

    func play(track: SCTrack, in list: [SCTrack]) {
        if track.isEmbedOnly {
            embedTrack = track
            library?.addToHistory(track)
            return
        }
        queue = list.filter { !$0.isEmbedOnly }
        if !queue.contains(where: { $0.id == track.id }) {
            queue = [track]
        }
        start(track)
    }

    private func start(_ track: SCTrack) {
        playTask?.cancel()
        current = track
        currentTime = 0
        duration = track.durationSeconds
        isLoading = true
        errorMessage = nil
        library?.addToHistory(track)
        activateAudioSession()

        playTask = Task { [weak self] in
            guard let self else { return }
            do {
                let url = try await self.resolveStreamURL(for: track)
                guard !Task.isCancelled else { return }
                let item = AVPlayerItem(url: url)
                self.replaceItem(item)
                self.player.play()
                self.isPlaying = true
                self.isLoading = false
                self.updateNowPlaying()
                self.loadArtwork(for: track)
            } catch {
                guard !Task.isCancelled else { return }
                self.isLoading = false
                self.isPlaying = false
                self.errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? "Не удалось воспроизвести трек."
            }
        }
    }

    /// Catalog/Deezer tracks carry a direct stream URL and play with no
    /// keys; SoundCloud tracks go through the official API as before.
    private func resolveStreamURL(for track: SCTrack) async throws -> URL {
        if track.source == .deezer,
           let fresh = await CatalogAPI.deezerFreshPreview(trackID: track.id) {
            return fresh // preview URLs are signed and expire
        }
        if let direct = track.streamURLString, let url = URL(string: direct) {
            return url
        }
        guard let api else { throw SCError.noCredentials }
        return try await api.streamURL(for: track)
    }

    private func replaceItem(_ item: AVPlayerItem) {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.trackDidEnd() }
        }
        player.replaceCurrentItem(with: item)
    }

    func togglePlayPause() {
        guard current != nil else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            activateAudioSession()
            player.play()
            isPlaying = true
        }
        updateNowPlaying()
    }

    func next(manual: Bool = true) {
        guard let current, !queue.isEmpty else { return }
        if shuffle, queue.count > 1 {
            var candidates = queue.filter { $0.id != current.id }
            candidates.shuffle()
            if let pick = candidates.first { start(pick) }
            return
        }
        guard let index = queue.firstIndex(where: { $0.id == current.id }) else { return }
        if index + 1 < queue.count {
            start(queue[index + 1])
        } else if repeatMode == .all || manual {
            start(queue[0])
        } else {
            stopAtEnd()
        }
    }

    func previous() {
        guard let current, !queue.isEmpty else { return }
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        guard let index = queue.firstIndex(where: { $0.id == current.id }) else { return }
        start(queue[index > 0 ? index - 1 : queue.count - 1])
    }

    func seek(to seconds: Double) {
        let target = max(0, min(seconds, duration > 0 ? duration : seconds))
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = target
        updateNowPlaying()
    }

    private func trackDidEnd() {
        switch repeatMode {
        case .one:
            seek(to: 0)
            player.play()
            isPlaying = true
            updateNowPlaying()
        case .all, .off:
            next(manual: false)
        }
    }

    private func stopAtEnd() {
        player.pause()
        isPlaying = false
        seek(to: 0)
        updateNowPlaying()
    }

    func cycleRepeat() {
        repeatMode = RepeatMode(rawValue: (repeatMode.rawValue + 1) % 3) ?? .off
    }

    // MARK: Audio session / Now Playing / remote commands

    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
    }

    private func updateNowPlaying() {
        guard let current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: current.title,
            MPMediaItemPropertyArtist: current.artist,
            MPMediaItemPropertyPlaybackDuration: duration > 0 ? duration : current.durationSeconds,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let image = artworkCache[current.id] {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadArtwork(for track: SCTrack) {
        guard artworkCache[track.id] == nil, let url = track.artworkLarge else { return }
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data)
            else { return }
            await MainActor.run {
                self?.artworkCache[track.id] = image
                if self?.current?.id == track.id { self?.updateNowPlaying() }
            }
        }
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                if self?.isPlaying == false { self?.togglePlayPause() }
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                if self?.isPlaying == true { self?.togglePlayPause() }
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor [weak self] in self?.seek(to: position) }
            return .success
        }
    }
}
