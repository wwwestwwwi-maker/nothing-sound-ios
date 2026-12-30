import SwiftUI

@main
struct NothingSoundApp: App {
    @StateObject private var api = SoundCloudAPI()
    @StateObject private var library = LibraryStore()
    @StateObject private var player = PlayerManager()
    @AppStorage("darkTheme") private var darkTheme = true
    @State private var selectedTab = 0
    @State private var showFullPlayer = false

    var body: some Scene {
        WindowGroup {
            let theme = NTheme(dark: darkTheme)
            ZStack(alignment: .bottom) {
                TabView(selection: $selectedTab) {
                    HomeView(selectedTab: $selectedTab)
                        .tabItem { Label("Главная", systemImage: "house") }
                        .tag(0)
                    SearchView(selectedTab: $selectedTab)
                        .tabItem { Label("Поиск", systemImage: "magnifyingglass") }
                        .tag(1)
                    LibraryView()
                        .tabItem { Label("Библиотека", systemImage: "music.note.list") }
                        .tag(2)
                    SettingsView(darkTheme: $darkTheme)
                        .tabItem { Label("Настройки", systemImage: "gearshape") }
                        .tag(3)
                }
                .tint(theme.red)

                if player.current != nil {
                    MiniPlayer { showFullPlayer = true }
                        .padding(.bottom, 58) // sit above the tab bar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: player.current?.id)
            .background(theme.bg)
            .environment(\.nTheme, theme)
            .environmentObject(api)
            .environmentObject(library)
            .environmentObject(player)
            .preferredColorScheme(darkTheme ? .dark : .light)
            .sheet(isPresented: $showFullPlayer) {
                FullPlayerView()
                    .environment(\.nTheme, theme)
                    .environmentObject(api)
                    .environmentObject(library)
                    .environmentObject(player)
            }
            .sheet(item: $player.embedTrack) { track in
                EmbedSheet(track: track)
                    .environment(\.nTheme, theme)
                    .environmentObject(api)
                    .environmentObject(library)
                    .environmentObject(player)
            }
            .alert("Ошибка воспроизведения",
                   isPresented: Binding(
                       get: { player.errorMessage != nil && !showFullPlayer },
                       set: { if !$0 { player.errorMessage = nil } }
                   )) {
                Button("Понятно", role: .cancel) { player.errorMessage = nil }
            } message: {
                Text(player.errorMessage ?? "")
            }
            .onAppear {
                player.api = api
                player.library = library
            }
        }
    }
}
