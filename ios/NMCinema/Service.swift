import Foundation

enum ServiceError: LocalizedError {
    case notice(String)
    case sessionExpired

    var errorDescription: String? {
        switch self {
        case .notice(let message): return message
        case .sessionExpired: return "The playback session expired. Tap Retry to reconnect."
        }
    }
}

actor Service {
    static let origin = "https://tv.imgcdn.kim/newtv/"
    static let userAgent = "NMRemote/1.0 (iOS; independent client)"

    private let session: URLSession
    private var playbackToken: String = ""

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    private func exchange(route: String, headers: [String: String]) async throws -> [String: Any] {
        guard let url = URL(string: Self.origin + route) else {
            throw ServiceError.notice("Invalid service address.")
        }
        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (k, v) in headers {
            request.setValue(v, forHTTPHeaderField: k)
        }
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (code == 401 || code == 403) && headers["Usertoken"] != nil {
            throw ServiceError.sessionExpired
        }
        guard code == 200 else {
            throw ServiceError.notice("The service returned HTTP \(code). Try again later.")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ServiceError.notice("Unexpected response from the service.")
        }
        return json
    }

    private func get(route: String, provider: Int, section: BrowseSection? = nil) async throws -> [String: Any] {
        var headers: [String: String] = [:]
        headers["Ott"] = StreamingProvider(rawValue: provider)?.code ?? "nf"
        if let section {
            headers["Page"] = section.pageHeader
        }
        let json = try await exchange(route: route, headers: headers)
        let status = Catalog.field(json, "status")
        if status == "otp" {
            if section != nil && route == "main.php",
               let rows = json["post"] as? [Any], !rows.isEmpty {
                return json
            }
            throw ServiceError.notice("This feature currently requires verification from the service.")
        }
        if status.isEmpty || status == "ok" || (route.hasPrefix("search") && (status == "y" || status == "n")) {
            return json
        }
        throw ServiceError.notice("This request is unavailable. Please try again later.")
    }

    private func playbackSession() async throws -> String {
        if !playbackToken.isEmpty { return playbackToken }
        let reply = try await exchange(route: "otp.php", headers: ["Otp": "111111"])
        let key = Catalog.field(reply, "usertoken")
        guard Catalog.field(reply, "status") == "ok", !key.isEmpty, key.count < 1024 else {
            throw ServiceError.notice("Could not start a playback session. Try again later.")
        }
        playbackToken = key
        return key
    }

    func fetchProviders() async -> [StreamingProvider] {
        var list: [StreamingProvider] = [.netflix, .prime, .disney]
        guard let json = try? await get(route: "ott.php", provider: 0),
              let arr = json["ott"] as? [[String: Any]] else {
            return list
        }
        for entry in arr {
            let value = Catalog.field(entry, "value")
            if let match = StreamingProvider.allCases.first(where: { $0.code == value }), !list.contains(match) {
                list.append(match)
            }
        }
        return list
    }

    func fetchHome(provider: StreamingProvider, section: BrowseSection) async throws -> CatalogPage {
        let json = try await get(route: "main.php", provider: provider.rawValue, section: section)
        let page = Catalog.parsePage(json, provider: provider.rawValue)
        if page.featured.isEmpty && page.shelves.isEmpty {
            throw ServiceError.notice("The service returned an empty catalogue.")
        }
        return page
    }

    func search(query: String, provider: StreamingProvider) async throws -> [MediaItem] {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?#"))
        let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? query
        let json = try await get(route: "search.php?s=\(encoded)", provider: provider.rawValue)
        return Catalog.parseSearch(json, provider: provider.rawValue)
    }

    func fetchDetails(item: MediaItem) async throws -> MediaDetail {
        let json = try await get(route: "post.php?id=\(item.itemID)", provider: item.provider)
        return Catalog.parseDetail(json, original: item)
    }

    func fetchAllEpisodes(season: MediaItem, epPoster: String, initial: EpisodePage = .empty) async throws -> [MediaItem] {
        var collected = initial.episodes
        var seen = Set(collected.map(\.itemID))
        var shouldFetch = collected.isEmpty || initial.hasMore
        var nextPage = collected.isEmpty ? 1 : initial.nextPage
        var seasonID = initial.nextSeasonID.isEmpty ? season.itemID : initial.nextSeasonID

        for _ in 0..<50 {
            guard shouldFetch, collected.count < Catalog.maxEpisodes, !Task.isCancelled else { break }
            let route = nextPage <= 1
                ? "episodes.php?id=\(seasonID)"
                : "episodes.php?id=\(seasonID)&page=\(nextPage)"
            let json = try await get(route: route, provider: season.provider)
            let page = Catalog.parseEpisodePage(json, provider: season.provider,
                epPoster: epPoster, fallbackSeasonID: seasonID)
            var added = 0
            for ep in page.episodes where collected.count < Catalog.maxEpisodes {
                if seen.insert(ep.itemID).inserted {
                    collected.append(ep)
                    added += 1
                }
            }
            if !page.hasMore || added == 0 || page.nextPage <= nextPage {
                break
            }
            nextPage = page.nextPage
            if !page.nextSeasonID.isEmpty { seasonID = page.nextSeasonID }
            shouldFetch = true
        }
        return collected
    }

    func fetchVideo(item: MediaItem) async throws -> StreamVideo {
        let key = try await playbackSession()
        let code = StreamingProvider(rawValue: item.provider)?.code ?? "nf"
        do {
            let result = try await exchange(
                route: "player.php?id=\(item.itemID)",
                headers: ["Ott": code, "Usertoken": key]
            )
            let status = Catalog.field(result, "status")
            if status == "otp" { throw ServiceError.sessionExpired }
            if !status.isEmpty && status != "ok" {
                throw ServiceError.notice("This video is unavailable. Please try again later.")
            }
            return try Catalog.parseVideo(result, item: item)
        } catch ServiceError.sessionExpired {
            if playbackToken == key { playbackToken = "" }
            throw ServiceError.sessionExpired
        }
    }
}
