import SwiftUI

struct HomeBrowseView: View {
    @EnvironmentObject private var state: AppState
    let section: BrowseSection
    var onSelectSearch: () -> Void = {}

    @State private var heroIndex = 0
    @State private var showResetAlert = false

    private var currentKey: String { state.cacheKey(state.selectedProvider, section) }
    private var currentPage: CatalogPage? { state.pageCache[currentKey] }
    private var isLoading: Bool { state.loadingKeys.contains(currentKey) }
    private var currentError: String? { state.errorMessages[currentKey] }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                CinemaTheme.bg.ignoresSafeArea()

                if let page = currentPage {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 22) {
                            if !page.featured.isEmpty {
                                heroCarousel(features: page.featured)
                            } else {
                                Spacer().frame(height: 112)
                            }

                            if section == .home {
                                let continuing = state.viewing.unfinished()
                                if !continuing.isEmpty {
                                    continueWatchingShelf(marks: continuing)
                                }
                            }

                            ForEach(page.shelves) { shelf in
                                let filtered = section == .home
                                    ? shelf.items.filter { !state.viewing.hidden.contains($0.storageKey) }
                                    : shelf.items
                                if !filtered.isEmpty {
                                    shelfView(title: shelf.title, items: filtered)
                                }
                            }

                            Spacer().frame(height: 28)
                        }
                    }
                    .ignoresSafeArea(edges: .top)
                    .refreshable {
                        await state.loadSection(section, force: true)
                    }
                } else if let error = currentError {
                    VStack(spacing: 16) {
                        Spacer()
                        Text(error)
                            .font(.system(size: 15))
                            .foregroundColor(CinemaTheme.dim)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                        WhitePlayButton(title: "Try again") {
                            Task { await state.loadSection(section, force: true) }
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

                floatingTopBar
            }
            .navigationDestination(for: MediaItem.self) { item in
                DetailsView(initialItem: item)
            }
            .task(id: currentKey) {
                await state.loadSection(section)
            }
            .alert("Reset watch history?", isPresented: $showResetAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive) {
                    state.viewing.clearAll()
                    state.shuffleSeed += 1
                }
            } message: {
                Text("Remove watch progress, likes, hidden titles, and recent searches from this device?")
            }
        }
    }

    private var floatingTopBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(CinemaTheme.hot)
                        .frame(width: 28, height: 28)
                    Text("N")
                        .font(.system(size: 17, weight: .black))
                        .foregroundColor(.white)
                }
                Text(section.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)

                Spacer()

                Button(action: onSelectSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                }

                Menu {
                    Button {
                        Task { await state.loadSection(section, force: true) }
                    } label: {
                        Label("Refresh \(state.selectedProvider.name)", systemImage: "arrow.clockwise")
                    }
                    Button(role: .destructive) {
                        showResetAlert = true
                    } label: {
                        Label("Reset history & likes", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                }
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(state.providers) { provider in
                        let active = provider == state.selectedProvider
                        Button {
                            guard state.selectedProvider != provider else { return }
                            state.selectedProvider = provider
                            heroIndex = 0
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color(hex: provider.brandHex))
                                    .frame(width: 7, height: 7)
                                Text(provider.shortName)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(active ? .black : .white)
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(active ? Color.white : Color(hex: 0x181820, opacity: 0.72))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(active ? Color.clear : Color.white.opacity(0.20), lineWidth: 0.7)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 12)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.92), Color.black.opacity(0.55), Color.clear],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }

    private func heroCarousel(features: [MediaItem]) -> some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $heroIndex) {
                ForEach(Array(features.enumerated()), id: \.element.id) { index, item in
                    HeroSlideView(item: item)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 460)

            if features.count > 1 {
                HStack(spacing: 6) {
                    ForEach(0..<features.count, id: \.self) { i in
                        Capsule()
                            .fill(i == heroIndex ? Color.white : Color.white.opacity(0.35))
                            .frame(width: i == heroIndex ? 18 : 6, height: 4)
                    }
                }
                .padding(.bottom, 8)
            }
        }
    }

    private func continueWatchingShelf(marks: [WatchMark]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Continue watching")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(marks) { mark in
                        Button {
                            state.startPlayback(item: mark.media, parent: mark.parent, season: [])
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack {
                                    CinemaArtwork(urlString: mark.parent.art, cornerRadius: 9)
                                        .frame(width: 204, height: 118)
                                    Circle()
                                        .fill(Color.black.opacity(0.68))
                                        .frame(width: 40, height: 40)
                                        .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 1.2))
                                        .overlay(Image(systemName: "play.fill").font(.system(size: 14)).foregroundColor(.white))
                                    VStack {
                                        Spacer()
                                        ProgressStrip(percent: mark.percent)
                                    }
                                    .frame(width: 204, height: 118)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                                Text(mark.media.title.isEmpty ? mark.parent.title : mark.media.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .frame(width: 204, alignment: .leading)
                                Text(mark.remainingText)
                                    .font(.system(size: 11))
                                    .foregroundColor(CinemaTheme.muted)
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                state.viewing.removeSeries(mark.parent)
                            } label: {
                                Label("Remove from Continue watching", systemImage: "xmark.circle")
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func shelfView(title: String, items: [MediaItem]) -> some View {
        let lower = title.lowercased()
        let isRanked = lower.contains("top 10") || lower.contains("top ten") || lower.contains("trending")
        let isVertical = items.first.map { Catalog.isVerticalArt($0.art) } ?? false
        let cardW: CGFloat = isVertical ? 116 : 178
        let cardH: CGFloat = isVertical ? 172 : 108

        return VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .bottom, spacing: isRanked ? 4 : 10) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        NavigationLink(value: item) {
                            HStack(alignment: .bottom, spacing: -10) {
                                if isRanked && idx < 10 {
                                    Text("\(idx + 1)")
                                        .font(.system(size: 62, weight: .black))
                                        .foregroundColor(Color(hex: 0x16161C))
                                        .shadow(color: .white.opacity(0.65), radius: 0.7)
                                        .padding(.bottom, item.title.isEmpty ? 4 : 20)
                                }
                                VStack(alignment: .leading, spacing: 5) {
                                    CinemaArtwork(urlString: item.art, cornerRadius: 9)
                                        .frame(width: cardW, height: cardH)
                                    if !item.title.isEmpty {
                                        Text(item.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                            .frame(width: cardW, alignment: .leading)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                state.viewing.toggleLike(item)
                            } label: {
                                Label(state.viewing.isLiked(item) ? "Remove like" : "More like this",
                                      systemImage: state.viewing.isLiked(item) ? "heart.slash" : "heart")
                            }
                            Button(role: .destructive) {
                                state.viewing.hide(item)
                            } label: {
                                Label("Hide from Home", systemImage: "eye.slash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

private struct HeroSlideView: View {
    @EnvironmentObject private var state: AppState
    let item: MediaItem
    @State private var detail: MediaDetail?

    var body: some View {
        let shownTitle = (detail?.item.title.isEmpty == false ? detail?.item.title : nil) ?? (item.title.isEmpty ? "Featured" : item.title)
        let shownDesc = (detail?.item.summary.isEmpty == false ? detail?.item.summary : nil) ?? item.summary
        let shownArt = (item.art.isEmpty ? detail?.item.art : item.art) ?? ""

        ZStack(alignment: .bottomLeading) {
            CinemaArtwork(urlString: shownArt, cornerRadius: 0)
                .frame(maxWidth: .infinity)
                .frame(height: 460)

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.18), Color.black.opacity(0.75), CinemaTheme.bg],
                startPoint: .top, endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ProviderPill(provider: item.providerEnum)
                    if let rating = detail?.rating, !rating.isEmpty {
                        MetaBadge(text: "★ \(rating)", foreground: CinemaTheme.gold, background: Color(hex: 0x1E1A0E))
                    }
                    if !item.meta.isEmpty {
                        Text(item.meta)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(CinemaTheme.dim)
                            .lineLimit(1)
                    }
                }

                Text(shownTitle)
                    .font(.system(size: 30, weight: .black))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.75), radius: 8, y: 3)

                if !shownDesc.isEmpty {
                    Text(shownDesc)
                        .font(.system(size: 13))
                        .foregroundColor(CinemaTheme.dim)
                        .lineLimit(2)
                }

                HStack(spacing: 10) {
                    WhitePlayButton(title: "Play") {
                        state.startPlayback(item: item)
                    }
                    NavigationLink(value: item) {
                        HStack(spacing: 7) {
                            Image(systemName: "info.circle").font(.system(size: 15, weight: .semibold))
                            Text("Details").font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color(hex: 0x1C1C24, opacity: 0.72))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.white.opacity(0.24), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 26)
        }
        .task(id: item.id) {
            if item.title.isEmpty || item.summary.isEmpty || item.meta.isEmpty {
                detail = try? await state.service.fetchDetails(item: item)
            }
        }
    }
}
