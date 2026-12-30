import SwiftUI

struct GenreSection: Identifiable {
    let id: String // API genre value
    let title: String
    var tracks: [SCTrack] = []
}

struct HomeView: View {
    @Binding var selectedTab: Int
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var api: SoundCloudAPI
    @EnvironmentObject private var library: LibraryStore
    @State private var sections: [GenreSection] = [
        GenreSection(id: "electronic", title: "Electronic"),
        GenreSection(id: "hiphop", title: "Hip-Hop"),
        GenreSection(id: "lofi", title: "Lo-Fi"),
        GenreSection(id: "pop", title: "Pop"),
        GenreSection(id: "rock", title: "Rock"),
        GenreSection(id: "house", title: "House"),
    ]
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                AppHeader(theme: theme)
                    .padding(.top, 8)

                LinkPasteCard()

                if !api.hasCredentials {
                    ConnectCard(theme: theme) { selectedTab = 3 }
                } else {
                    genreContent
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
        .task(id: api.hasCredentials) {
            if api.hasCredentials { await loadGenres() }
        }
        .refreshable {
            if api.hasCredentials { await loadGenres() }
        }
    }

    @ViewBuilder
    private var genreContent: some View {
        if loading && sections.allSatisfy({ $0.tracks.isEmpty }) {
            HStack {
                Spacer()
                ProgressView().tint(theme.red)
                Spacer()
            }
            .padding(.vertical, 30)
        } else if let error, sections.allSatisfy({ $0.tracks.isEmpty }) {
            VStack(alignment: .leading, spacing: 12) {
                Text(error)
                    .font(.system(size: 14))
                    .foregroundStyle(theme.red)
                PillButton(title: "Повторить", icon: "arrow.clockwise", theme: theme) {
                    Task { await loadGenres() }
                }
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface))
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
        loading = true
        error = nil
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
        error = firstError
        loading = false
    }
}
