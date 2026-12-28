import SwiftUI

struct DetailsView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let initialItem: MediaItem

    @State private var detail: MediaDetail?
    @State private var errorMessage: String?
    @State private var selectedSeasonIndex = 0
    @State private var seasonCache: [Int: [MediaItem]] = [:]
    @State private var loadingMoreEpisodes = false
    @State private var episodeError: String?
    @State private var expandSummary = false
    @State private var activeTab = 0 // 0 = Episodes, 1 = More Like This

    var body: some View {
        ZStack(alignment: .top) {
            CinemaTheme.bg.ignoresSafeArea()

            if let detail {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        heroHeader(detail: detail)
                        contentBody(detail: detail)
                    }
                }
                .ignoresSafeArea(edges: .top)
            } else if let errorMessage {
                VStack(spacing: 16) {
                    Spacer()
                    Text(errorMessage)
                        .font(.system(size: 15))
                        .foregroundColor(CinemaTheme.dim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    WhitePlayButton(title: "Try again") {
                        Task { await loadDetails() }
                    }
                    .frame(width: 160)
                    Spacer()
                }
            } else {
                VStack {
                    Spacer()
                    ProgressView().tint(CinemaTheme.hot).scaleEffect(1.2)
                    Spacer()
                }
            }

            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 42, height: 42)
                        .background(Color.black.opacity(0.72))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.20), lineWidth: 0.7))
                }
                Spacer()
                ProviderPill(provider: initialItem.providerEnum)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .navigationBarHidden(true)
        .task(id: initialItem.id) {
            await loadDetails()
        }
    }

    private func heroHeader(detail: MediaDetail) -> some View {
        ZStack(alignment: .bottom) {
            CinemaArtwork(urlString: detail.item.art.isEmpty ? initialItem.art : detail.item.art, cornerRadius: 0)
                .frame(maxWidth: .infinity)
                .frame(height: 260)
            LinearGradient(
                colors: [Color.black.opacity(0.45), .clear, Color.black.opacity(0.75), CinemaTheme.bg],
                startPoint: .top, endPoint: .bottom
            )
        }
    }

    private func contentBody(detail: MediaDetail) -> some View {
        let info = detail.item
        let titleText = info.title.isEmpty ? (initialItem.title.isEmpty ? "Title details" : initialItem.title) : info.title
        let currentEpisodes = seasonCache[selectedSeasonIndex] ?? (selectedSeasonIndex == detail.selectedIndex ? detail.episodes : [])

        return VStack(alignment: .leading, spacing: 14) {
            Text(titleText)
                .font(.system(size: 28, weight: .black))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                if !detail.rating.isEmpty {
                    MetaBadge(text: "★ \(detail.rating)", foreground: CinemaTheme.gold, background: Color(hex: 0x1E1A0E))
                }
                if !info.meta.isEmpty {
                    Text(info.meta)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(CinemaTheme.dim)
                }
            }

            // Primary White Play CTA
            if !detail.isSeries {
                let mark = state.viewing.progress(for: info)
                WhitePlayButton(title: mark.map { "Resume  ·  \(Catalog.formatTime($0.positionMs))" } ?? "Play") {
                    state.startPlayback(item: info)
                }
            } else if let resume = state.viewing.latestUnfinished(for: info) {
                WhitePlayButton(title: "Resume  ·  \(resume.media.title.isEmpty ? "Episode" : resume.media.title)") {
                    state.startPlayback(item: resume.media, parent: info, season: currentEpisodes)
                }
            } else {
                WhitePlayButton(title: "Play Episode 1") {
                    if let first = currentEpisodes.first {
                        state.startPlayback(item: first, parent: info, season: currentEpisodes)
                    }
                }
            }

            // Available Dubs / Audio languages strip
            if !detail.languages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        Image(systemName: "waveform")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(CinemaTheme.pink)
                        Text("Audio:")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(CinemaTheme.dim)
                        ForEach(detail.languages, id: \.self) { lang in
                            MetaBadge(text: lang)
                        }
                    }
                }
            }

            // Action strip
            HStack(spacing: 0) {
                Button {
                    state.viewing.toggleLike(info)
                } label: {
                    let liked = state.viewing.isLiked(info)
                    actionTile(icon: liked ? "heart.fill" : "heart",
                               label: liked ? "Liked" : "My List",
                               tint: liked ? CinemaTheme.hot : .white)
                }
                .buttonStyle(.plain)
                if detail.isSeries {
                    actionTile(icon: "rectangle.stack.fill",
                               label: "\(detail.seasons.count) \(detail.seasons.count == 1 ? "Season" : "Seasons")",
                               tint: .white)
                }
                if !detail.languages.isEmpty {
                    actionTile(icon: "captions.bubble.fill",
                               label: "\(detail.languages.count) \(detail.languages.count == 1 ? "Audio" : "Dubs")",
                               tint: .white)
                }
            }

            if !info.summary.isEmpty {
                Text(info.summary)
                    .font(.system(size: 14))
                    .foregroundColor(CinemaTheme.dim)
                    .lineLimit(expandSummary ? nil : 3)
                    .onTapGesture { expandSummary.toggle() }
            }

            VStack(alignment: .leading, spacing: 4) {
                if !detail.genres.isEmpty { metaLine("Genres: ", detail.genres) }
                if !detail.cast.isEmpty { metaLine("Cast: ", detail.cast) }
                if !detail.director.isEmpty { metaLine("Director: ", detail.director) }
            }

            if detail.isSeries || !detail.suggestions.isEmpty {
                HStack(spacing: 24) {
                    if detail.isSeries {
                        sectionTab("Episodes", active: activeTab == 0) { activeTab = 0 }
                    }
                    if !detail.suggestions.isEmpty {
                        sectionTab("More Like This", active: activeTab == 1 || !detail.isSeries) { activeTab = 1 }
                    }
                    Spacer()
                }
                .overlay(Rectangle().fill(CinemaTheme.border).frame(height: 0.7), alignment: .bottom)

                if detail.isSeries && activeTab == 0 {
                    episodesSection(detail: detail, episodes: currentEpisodes)
                } else if !detail.suggestions.isEmpty {
                    suggestionsGrid(detail.suggestions)
                }
            }

            Spacer().frame(height: 32)
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
    }

    private func episodesSection(detail: MediaDetail, episodes: [MediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !detail.seasons.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(detail.seasons.enumerated()), id: \.element.id) { idx, season in
                            let active = idx == selectedSeasonIndex
                            let label = (season.title.isEmpty || season.title.allSatisfy(\.isNumber))
                                ? "Season \(season.title.isEmpty ? "\(idx + 1)" : season.title)"
                                : season.title
                            Button {
                                selectedSeasonIndex = idx
                                Task { await loadSeason(detail: detail, index: idx) }
                            } label: {
                                Text(label)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(active ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(active ? Color.white : CinemaTheme.card)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(active ? Color.clear : CinemaTheme.border, lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack {
                Text(episodes.isEmpty && loadingMoreEpisodes
                     ? "Loading episodes…"
                     : "\(episodes.count) \(episodes.count == 1 ? "episode" : "episodes")"
                        + (loadingMoreEpisodes ? "  ·  loading more…" : ""))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(CinemaTheme.muted)
                Spacer()
                if loadingMoreEpisodes {
                    ProgressView().tint(CinemaTheme.hot).scaleEffect(0.75)
                }
            }

            if let episodeError {
                Text(episodeError)
                    .font(.system(size: 13))
                    .foregroundColor(CinemaTheme.pink)
            }

            ForEach(Array(episodes.enumerated()), id: \.element.id) { idx, ep in
                episodeCard(number: idx + 1, ep: ep, show: detail.item, season: episodes)
            }
        }
    }

    private func episodeCard(number: Int, ep: MediaItem, show: MediaItem, season: [MediaItem]) -> some View {
        let mark = state.viewing.progress(for: ep)
        return Button {
            state.startPlayback(item: ep, parent: show, season: season)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    ZStack {
                        CinemaArtwork(urlString: ep.art.isEmpty ? show.art : ep.art, cornerRadius: 7)
                            .frame(width: 128, height: 74)
                        Circle()
                            .fill(Color.black.opacity(0.66))
                            .frame(width: 32, height: 32)
                            .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 1))
                            .overlay(Image(systemName: "play.fill").font(.system(size: 11)).foregroundColor(.white))
                        if let mark {
                            VStack {
                                Spacer()
                                ProgressStrip(percent: mark.percent)
                            }
                            .frame(width: 128, height: 74)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(ep.title.isEmpty ? "Episode \(number)" : "\(number). \(ep.title)")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        if !ep.meta.isEmpty {
                            Text(ep.meta)
                                .font(.system(size: 11))
                                .foregroundColor(CinemaTheme.muted)
                                .lineLimit(1)
                        }
                        if let mark {
                            Text("Resume at \(Catalog.formatTime(mark.positionMs))")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(CinemaTheme.pink)
                        }
                    }
                    Spacer(minLength: 0)
                }

                if !ep.summary.isEmpty {
                    Text(ep.summary)
                        .font(.system(size: 12))
                        .foregroundColor(CinemaTheme.dim)
                        .lineLimit(3)
                }
            }
            .padding(10)
            .background(CinemaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 0.6)
            )
        }
        .buttonStyle(.plain)
    }

    private func suggestionsGrid(_ items: [MediaItem]) -> some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return LazyVGrid(columns: cols, spacing: 8) {
            ForEach(items) { sug in
                NavigationLink(value: sug) {
                    CinemaArtwork(urlString: sug.art, cornerRadius: 8)
                        .aspectRatio(Catalog.isVerticalArt(sug.art) ? 0.68 : 1.45, contentMode: .fill)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func actionTile(icon: String, label: String, tint: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(tint)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(CinemaTheme.dim)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
    }

    private func sectionTab(_ text: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Rectangle()
                    .fill(active ? CinemaTheme.hot : Color.clear)
                    .frame(height: 3)
                Text(text)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(active ? .white : CinemaTheme.muted)
                    .padding(.bottom, 8)
            }
        }
        .buttonStyle(.plain)
    }

    private func metaLine(_ key: String, _ value: String) -> some View {
        (Text(key).foregroundColor(CinemaTheme.muted) + Text(value).foregroundColor(CinemaTheme.dim))
            .font(.system(size: 12))
            .lineLimit(2)
    }

    private func loadDetails() async {
        errorMessage = nil
        do {
            let loaded = try await state.service.fetchDetails(item: initialItem)
            detail = loaded
            selectedSeasonIndex = loaded.selectedIndex
            activeTab = loaded.isSeries ? 0 : 1
            if !loaded.episodes.isEmpty {
                seasonCache[loaded.selectedIndex] = loaded.episodes
            }
            if loaded.episodePage.hasMore {
                let season = loaded.seasons.indices.contains(loaded.selectedIndex)
                    ? loaded.seasons[loaded.selectedIndex]
                    : loaded.item
                await fetchAllPages(season: season, index: loaded.selectedIndex, epPoster: loaded.epPosterPattern, initial: loaded.episodePage)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadSeason(detail: MediaDetail, index: Int) async {
        episodeError = nil
        if let cached = seasonCache[index], !cached.isEmpty {
            if index == detail.selectedIndex && detail.episodePage.hasMore && cached.count <= detail.episodes.count {
                let season = detail.seasons[index]
                await fetchAllPages(season: season, index: index, epPoster: detail.epPosterPattern, initial: detail.episodePage)
            }
            return
        }
        guard detail.seasons.indices.contains(index) else { return }
        await fetchAllPages(season: detail.seasons[index], index: index, epPoster: detail.epPosterPattern, initial: .empty)
    }

    private func fetchAllPages(season: MediaItem, index: Int, epPoster: String, initial: EpisodePage) async {
        loadingMoreEpisodes = true
        episodeError = nil
        defer { loadingMoreEpisodes = false }
        do {
            let full = try await state.service.fetchAllEpisodes(season: season, epPoster: epPoster, initial: initial)
            if !full.isEmpty {
                seasonCache[index] = full
            } else {
                episodeError = "No episodes available."
            }
        } catch {
            if initial.episodes.isEmpty {
                episodeError = error.localizedDescription
            }
        }
    }
}
