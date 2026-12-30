import SwiftUI

/// Home source segment. Catalog and hits work with no keys at all;
/// SoundCloud is an optional extra (link always, search with own keys).
enum HomeSource: String, CaseIterable {
    case catalog = "Каталог"
    case hits = "Хиты · 30 сек"
    case soundcloud = "SoundCloud"
}

struct GenreSection: Identifiable {
    let id: String // API genre value
    let title: String
    var tracks: [SCTrack] = []
}

struct CatalogGenre: Identifiable {
    let id: String // Audius genre value, "" = all trending
    let title: String
}

struct HomeView: View {
    @Binding var selectedTab: Int
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var api: SoundCloudAPI
    @EnvironmentObject private var library: LibraryStore

    @State private var source: HomeSource = .catalog

    // Catalog (Audius, full tracks, no keys)
    private let catalogGenres: [CatalogGenre] = [
        CatalogGenre(id: "", title: "Все"),
        CatalogGenre(id: "Electronic", title: "Electronic"),
        CatalogGenre(id: "Hip-Hop/Rap", title: "Hip-Hop"),
        CatalogGenre(id: "Lo-Fi", title: "Lo-Fi"),
        CatalogGenre(id: "Pop", title: "Pop"),
        CatalogGenre(id: "Rock", title: "Rock"),
        CatalogGenre(id: "House", title: "House"),
    ]
    @State private var catalogGenre = ""
    @State private var catalogTracks: [SCTrack] = []
    @State private var catalogLoading = false
    @State private var catalogError: String?
    @State private var catalogLoadedGenre: String?

    // Hits (Deezer chart, 30-second previews, no keys)
    @State private var hitTracks: [SCTrack] = []
    @State private var hitsLoading = false
    @State private var hitsError: String?
    @State private var hitsLoaded = false

    // SoundCloud genre sections (only with optional own keys)
    @State private var sections: [GenreSection] = [
        GenreSection(id: "electronic", title: "Electronic"),
        GenreSection(id: "hiphop", title: "Hip-Hop"),
        GenreSection(id: "lofi", title: "Lo-Fi"),
        GenreSection(id: "pop", title: "Pop"),
        GenreSection(id: "rock", title: "Rock"),
        GenreSection(id: "house", title: "House"),
    ]
    @State private var scLoading = false
    @State private var scError: String?
    @State private var scLoaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                AppHeader(theme: theme)
                    .padding(.top, 8)

                sourceChips

                switch source {
                case .catalog: catalogContent
                case .hits: hitsContent
                case .soundcloud: soundcloudContent
                }

                if !library.history.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel(text: "Недавно слушали", theme: theme)
                        ForEach(Array(library.history.prefix(5))) { track in
                            TrackRow(track: track, queue: library.history)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(theme.bg)
        .task {
            // The app simply works on launch: catalog first, no key wall.
            if catalogLoadedGenre == nil { await loadCatalog() }
        }
        .refreshable {
            switch source {
            case .catalog: await loadCatalog()
            case .hits: await loadHits()
            case .soundcloud:
                if api.hasCredentials { await loadGenres() }
            }
        }
    }

    private var sourceChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HomeSource.allCases, id: \.self) { item in
                    Chip(title: item.rawValue, selected: source == item, theme: theme) {
                        source = item
                        if item == .hits, !hitsLoaded {
                            Task { await loadHits() }
                        }
                        if item == .soundcloud, api.hasCredentials, !scLoaded {
                            Task { await loadGenres() }
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: Catalog

    @ViewBuilder
    private var catalogContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionLabel(text: "Каталог · полные треки", theme: theme)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(catalogGenres) { genre in
                        Chip(title: genre.title, selected: catalogGenre == genre.id,
                             theme: theme) {
                            guard catalogGenre != genre.id else { return }
                            catalogGenre = genre.id
                            Task { await loadCatalog() }
                        }
                    }
                }
                .padding(.horizontal, 2)
            }

            if catalogLoading && catalogTracks.isEmpty {
                DotLoadingView(theme: theme,
                               text: "Загружаю каталог · может занять до минуты")
            } else if let catalogError, catalogTracks.isEmpty {
                CatalogErrorCard(message: catalogError, theme: theme) {
                    Task { await loadCatalog() }
                }
            } else if catalogTracks.isEmpty {
                Text("В этом жанре сейчас пусто. Попробуй другой жанр или «Хиты · 30 сек».")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.muted)
                    .padding(.vertical, 10)
            } else {
                if catalogLoading {
                    MonoLabel(text: "Обновляю…", size: 10, color: theme.muted)
                }
                ForEach(catalogTracks) { track in
                    TrackRow(track: track, queue: catalogTracks)
                }
            }
        }
    }

    private func loadCatalog() async {
        let genre = catalogGenre
        catalogLoading = true
        catalogError = nil
        do {
            let tracks = try await CatalogAPI.trending(
                genre: genre.isEmpty ? nil : genre, limit: 30)
            guard genre == catalogGenre else { return } // genre switched mid-load
            catalogTracks = tracks
            catalogLoadedGenre = genre
        } catch {
            guard genre == catalogGenre, !Task.isCancelled else { return }
            catalogError = (error as? LocalizedError)?.errorDescription
                ?? "Каталог сейчас не отвечает."
            if catalogTracks.isEmpty { catalogLoadedGenre = nil }
        }
        if genre == catalogGenre { catalogLoading = false }
    }

    // MARK: Hits

    @ViewBuilder
    private var hitsContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionLabel(text: "Хиты · превью 30 секунд", theme: theme)
            if hitsLoading && hitTracks.isEmpty {
                DotLoadingView(theme: theme, text: "Загружаю хиты…")
            } else if let hitsError, hitTracks.isEmpty {
                CatalogErrorCard(message: hitsError, theme: theme) {
                    Task { await loadHits() }
                }
            } else if hitTracks.isEmpty {
                Text("Чарт сейчас пуст. Потяни вниз, чтобы обновить.")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.muted)
                    .padding(.vertical, 10)
            } else {
                ForEach(hitTracks) { track in
                    TrackRow(track: track, queue: hitTracks)
                }
            }
        }
    }

    private func loadHits() async {
        hitsLoading = true
        hitsError = nil
        do {
            hitTracks = try await CatalogAPI.deezerChart(limit: 30)
            hitsLoaded = true
        } catch {
            if !Task.isCancelled {
                hitsError = (error as? LocalizedError)?.errorDescription
                    ?? "Deezer сейчас не отвечает."
            }
        }
        hitsLoading = false
    }

    // MARK: SoundCloud (optional)

    @ViewBuilder
    private var soundcloudContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            LinkPasteCard()
            if api.hasCredentials {
                genreContent
            } else {
                OptionalKeysCard(theme: theme) { selectedTab = 3 }
            }
        }
    }

    @ViewBuilder
    private var genreContent: some View {
        if scLoading && sections.allSatisfy({ $0.tracks.isEmpty }) {
            DotLoadingView(theme: theme, text: "Загружаю SoundCloud…")
        } else if let scError, sections.allSatisfy({ $0.tracks.isEmpty }) {
            CatalogErrorCard(message: scError, theme: theme) {
                Task { await loadGenres() }
            }
        } else {
            ForEach(sections) { section in
                if !section.tracks.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionLabel(text: section.title, theme: theme)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 14) {
                                ForEach(section.tracks) { track in
                                    TrackCard(track: track, queue: section.tracks)
                                }
                            }
                            .padding(.horizontal, 2)
                        }
                    }
                }
            }
        }
    }

    private func loadGenres() async {
        scLoading = true
        scError = nil
        var firstError: String?
        for index in sections.indices {
            do {
                sections[index].tracks = try await api.tracks(genre: sections[index].id, limit: 15)
            } catch {
                if firstError == nil {
                    firstError = (error as? LocalizedError)?.errorDescription
                        ?? "Не удалось загрузить подборки."
                }
                if case SCError.unauthorized = error { break }
                if case SCError.rateLimited = error { break }
            }
        }
        scError = firstError
        scLoaded = firstError == nil
        scLoading = false
    }
}
