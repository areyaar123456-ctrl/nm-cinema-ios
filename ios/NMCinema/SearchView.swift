import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var state: AppState
    @State private var query = ""
    @State private var selectedFilter: StreamingProvider?
    @State private var feeds: [Int: [MediaItem]] = [:]
    @State private var searching = false
    @State private var failedCount = 0
    @State private var searchTask: Task<Void, Never>?

    private let quickTerms = ["Attack on Titan", "Stranger Things", "The Boys", "Breaking Bad", "One Piece", "Loki"]

    private var mergedResults: [MediaItem] {
        let ordered = state.providers.map { feeds[$0.rawValue] ?? [] }
        return Catalog.mergeSearch(feeds: ordered, filterProvider: selectedFilter?.rawValue, query: query.trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CinemaTheme.bg.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 10) {
                    // Search Header
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(CinemaTheme.hot)
                                .frame(width: 28, height: 28)
                            Text("N")
                                .font(.system(size: 17, weight: .black))
                                .foregroundColor(.white)
                        }
                        Text("Search")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)

                    // Search field
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(CinemaTheme.muted)
                        TextField("Search Netflix, Prime & Disney+", text: $query)
                            .foregroundColor(.white)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .submitLabel(.search)
                            .onSubmit { triggerSearch(immediate: true) }
                        if !query.isEmpty {
                            Button {
                                query = ""
                                feeds = [:]
                                failedCount = 0
                                searchTask?.cancel()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(CinemaTheme.muted)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(CinemaTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CinemaTheme.border, lineWidth: 0.9))
                    .padding(.horizontal, 16)

                    // Provider filter chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterChip(title: "All", count: totalCount, color: nil, active: selectedFilter == nil) {
                                selectedFilter = nil
                            }
                            ForEach(state.providers) { provider in
                                let cnt = feeds[provider.rawValue]?.count ?? 0
                                filterChip(title: provider.shortName, count: cnt, color: Color(hex: provider.brandHex), active: selectedFilter == provider) {
                                    selectedFilter = provider
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    Text(statusText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(CinemaTheme.muted)
                        .padding(.horizontal, 18)

                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 18) {
                                if !state.viewing.recentSearches.isEmpty {
                                    chipRow(title: "Recent", terms: state.viewing.recentSearches)
                                }
                                chipRow(title: "Popular searches", terms: quickTerms)
                            }
                            .padding(.top, 4)
                        }
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                            LazyVGrid(columns: cols, spacing: 14) {
                                ForEach(mergedResults) { item in
                                    NavigationLink(value: item) {
                                        VStack(alignment: .leading, spacing: 5) {
                                            ZStack(alignment: .topLeading) {
                                                CinemaArtwork(urlString: item.art, cornerRadius: 9)
                                                    .aspectRatio(Catalog.isVerticalArt(item.art) ? 0.68 : 1.55, contentMode: .fill)
                                                ProviderPill(provider: item.providerEnum)
                                                    .padding(6)
                                            }
                                            Text(item.title.isEmpty ? "View details" : item.title)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            Text(item.providerEnum.name)
                                                .font(.system(size: 11))
                                                .foregroundColor(CinemaTheme.muted)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 24)
                        }
                    }
                }
            }
            .navigationDestination(for: MediaItem.self) { item in
                DetailsView(initialItem: item)
            }
            .onChange(of: query) { _ in
                triggerSearch(immediate: false)
            }
        }
    }

    private var totalCount: Int {
        feeds.values.reduce(0) { $0 + $1.count }
    }

    private var statusText: String {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return "Search across Netflix, Prime Video & Disney+" }
        if searching { return "Searching all services…" }
        let count = mergedResults.count
        if failedCount > 0 && count == 0 { return "Services didn’t respond. Try again." }
        if count == 0 { return "No matches found. Try another title." }
        return "\(count) \(count == 1 ? "result" : "results")" + (failedCount > 0 ? "  ·  some services offline" : "")
    }

    private func filterChip(title: String, count: Int, color: Color?, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let color {
                    Circle().fill(color).frame(width: 7, height: 7)
                }
                Text(count > 0 && !query.trimmingCharacters(in: .whitespaces).isEmpty ? "\(title) (\(count))" : title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(active ? .black : .white)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(active ? Color.white : CinemaTheme.card)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(active ? Color.clear : CinemaTheme.border, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    private func chipRow(title: String, terms: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(terms, id: \.self) { term in
                        Button {
                            query = term
                            triggerSearch(immediate: true)
                        } label: {
                            Text(term)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(CinemaTheme.dim)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(CinemaTheme.card)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(CinemaTheme.border, lineWidth: 0.8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func triggerSearch(immediate: Bool) {
        searchTask?.cancel()
        let term = query.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else {
            feeds = [:]
            searching = false
            failedCount = 0
            return
        }
        if immediate { state.viewing.addSearchTerm(term) }
        searchTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 380_000_000)
                if Task.isCancelled { return }
            }
            searching = true
            failedCount = 0
            var nextFeeds: [Int: [MediaItem]] = [:]
            var failures = 0
            let targets = state.providers
            let service = state.service
            await withTaskGroup(of: (Int, [MediaItem]?).self) { group in
                for provider in targets {
                    group.addTask {
                        let hits = try? await service.search(query: term, provider: provider)
                        return (provider.rawValue, hits)
                    }
                }
                for await (id, hits) in group {
                    if let hits { nextFeeds[id] = hits }
                    else { failures += 1 }
                }
            }
            if !Task.isCancelled {
                feeds = nextFeeds
                failedCount = failures
                searching = false
            }
        }
    }
}
