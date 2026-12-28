import SwiftUI
import UIKit

@main
struct NMCinemaApp: App {
    @StateObject private var state = AppState()
    @State private var selectedTab = 0

    init() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 0.96)
        appearance.shadowColor = UIColor(white: 1.0, alpha: 0.12)
        let normal = UITabBarItemAppearance()
        normal.normal.iconColor = UIColor(red: 0.51, green: 0.51, blue: 0.58, alpha: 1.0)
        normal.normal.titleTextAttributes = [.foregroundColor: UIColor(red: 0.51, green: 0.51, blue: 0.58, alpha: 1.0)]
        normal.selected.iconColor = .white
        normal.selected.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.stackedLayoutAppearance = normal
        appearance.inlineLayoutAppearance = normal
        appearance.compactInlineLayoutAppearance = normal
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                TabView(selection: $selectedTab) {
                    HomeBrowseView(section: .home, onSelectSearch: { selectedTab = 3 })
                        .tabItem { Label("Home", systemImage: "house.fill") }
                        .tag(0)
                    HomeBrowseView(section: .movies, onSelectSearch: { selectedTab = 3 })
                        .tabItem { Label("Movies", systemImage: "film.fill") }
                        .tag(1)
                    HomeBrowseView(section: .series, onSelectSearch: { selectedTab = 3 })
                        .tabItem { Label("Series", systemImage: "tv.fill") }
                        .tag(2)
                    SearchView()
                        .tabItem { Label("Search", systemImage: "magnifyingglass") }
                        .tag(3)
                }
                .tint(CinemaTheme.hot)

                if state.openingStream {
                    ZStack {
                        Color.black.opacity(0.65).ignoresSafeArea()
                        VStack(spacing: 14) {
                            ProgressView().tint(CinemaTheme.hot).scaleEffect(1.2)
                            Text("Starting stream…")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .padding(24)
                        .background(CinemaTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            .environmentObject(state)
            .preferredColorScheme(.dark)
            .fullScreenCover(item: $state.activePlayback) { req in
                PlayerSheet(request: req)
                    .environmentObject(state)
            }
            .alert("Playback unavailable", isPresented: Binding(
                get: { state.playbackError != nil },
                set: { if !$0 { state.playbackError = nil } }
            )) {
                Button("Close", role: .cancel) { state.playbackError = nil }
                if let retry = state.pendingRetry {
                    Button("Retry") {
                        state.playbackError = nil
                        retry()
                    }
                }
            } message: {
                Text(state.playbackError ?? "")
            }
        }
    }
}
