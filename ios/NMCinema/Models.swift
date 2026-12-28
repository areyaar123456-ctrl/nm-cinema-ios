import Foundation
import CoreFoundation

enum StreamingProvider: Int, CaseIterable, Identifiable, Codable {
    case netflix = 0
    case prime = 1
    case disney = 2
    case lionsgate = 3
    case hianime = 4

    var id: Int { rawValue }

    var code: String {
        switch self {
        case .netflix: return "nf"
        case .prime: return "pv"
        case .disney: return "hs"
        case .lionsgate: return "lg"
        case .hianime: return "hianime"
        }
    }

    var name: String {
        switch self {
        case .netflix: return "Netflix"
        case .prime: return "Prime Video"
        case .disney: return "Disney+"
        case .lionsgate: return "Lionsgate Play"
        case .hianime: return "HiAnime"
        }
    }

    var shortName: String {
        switch self {
        case .netflix: return "Netflix"
        case .prime: return "Prime"
        case .disney: return "Disney+"
        case .lionsgate: return "Lionsgate"
        case .hianime: return "HiAnime"
        }
    }

    var brandHex: UInt {
        switch self {
        case .netflix: return 0xE50914
        case .prime: return 0x00A8E1
        case .disney: return 0x1F6FEB
        case .lionsgate: return 0xD97706
        case .hianime: return 0xF43F5E
        }
    }
}

enum BrowseSection: Int, CaseIterable, Identifiable {
    case home = 0
    case movies = 1
    case series = 2

    var id: Int { rawValue }

    var pageHeader: String {
        switch self {
        case .home: return "all"
        case .movies: return "movie"
        case .series: return "show"
        }
    }

    var title: String {
        switch self {
        case .home: return "NM Cinema"
        case .movies: return "Movies"
        case .series: return "Series"
        }
    }
}

struct MediaItem: Identifiable, Hashable, Codable {
    let provider: Int
    let itemID: String
    let title: String
    let art: String
    let meta: String
    let summary: String

    var id: String { "\(provider):\(itemID)" }

    var storageKey: String {
        let code = StreamingProvider(rawValue: provider)?.code ?? "nf"
        return "\(code)/\(itemID)"
    }

    var providerEnum: StreamingProvider {
        StreamingProvider(rawValue: provider) ?? .netflix
    }
}

struct Shelf: Identifiable, Hashable {
    let id: String
    let title: String
    let items: [MediaItem]
}

struct CatalogPage: Hashable {
    let featured: [MediaItem]
    let shelves: [Shelf]
}

struct EpisodePage: Hashable {
    let episodes: [MediaItem]
    let hasMore: Bool
    let nextPage: Int
    let nextSeasonID: String

    static let empty = EpisodePage(episodes: [], hasMore: false, nextPage: 0, nextSeasonID: "")
}

struct MediaDetail: Hashable {
    let item: MediaItem
    let seasons: [MediaItem]
    let selectedIndex: Int
    let episodes: [MediaItem]
    let episodePage: EpisodePage
    let epPosterPattern: String
    let languages: [String]
    let rating: String
    let genres: String
    let cast: String
    let director: String
    let maturity: String
    let suggestions: [MediaItem]

    var isSeries: Bool { !episodes.isEmpty || !seasons.isEmpty }
}

struct StreamVideo: Hashable {
    let url: URL
    let referrer: String
    let title: String
}

struct WatchMark: Identifiable, Hashable, Codable {
    let media: MediaItem
    let parent: MediaItem
    let positionMs: Int64
    let durationMs: Int64
    let finished: Bool
    let seasonIDs: [String]

    var id: String { media.storageKey }

    var percent: Double {
        guard durationMs > 0 else { return 0 }
        return min(1.0, max(0.0, Double(positionMs) / Double(durationMs)))
    }

    var remainingText: String {
        guard durationMs > 0 else { return "Resume" }
        let mins = max(1, (durationMs - positionMs + 59_999) / 60_000)
        return "\(mins) min left"
    }
}

struct PlaybackRequest: Identifiable, Hashable {
    let id = UUID()
    let video: StreamVideo
    let media: MediaItem
    let parent: MediaItem
    let season: [MediaItem]

    func following() -> MediaItem? {
        for i in 0..<max(0, season.count - 1) {
            if season[i].storageKey == media.storageKey {
                return season[i + 1]
            }
        }
        return nil
    }
}

enum Catalog {
    static let maxEpisodes = 500

    static func decodeHTML(_ raw: String) -> String {
        guard raw.contains("&") else { return raw }
        var s = raw
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
        if s.contains("&#"), let regex = try? NSRegularExpression(pattern: "&#(x?[0-9a-fA-F]+);") {
            let ns = s as NSString
            let matches = regex.matches(in: s, range: NSRange(location: 0, length: ns.length)).reversed()
            var mutable = s
            for match in matches {
                let token = ns.substring(with: match.range(at: 1))
                let codePoint: UInt32?
                if token.hasPrefix("x") || token.hasPrefix("X") {
                    codePoint = UInt32(token.dropFirst(), radix: 16)
                } else {
                    codePoint = UInt32(token, radix: 10)
                }
                if let cp = codePoint, let scalar = UnicodeScalar(cp), let range = Range(match.range, in: mutable) {
                    mutable.replaceSubrange(range, with: String(scalar))
                }
            }
            s = mutable
        }
        return s
    }

    static func field(_ dict: [String: Any]?, _ keys: String...) -> String {
        guard let dict else { return "" }
        for key in keys {
            guard let val = dict[key] else { continue }
            if let str = val as? String {
                let clean = decodeHTML(str).trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty && clean.lowercased() != "null" { return clean }
            } else if let num = val as? NSNumber {
                if CFGetTypeID(num) == CFBooleanGetTypeID() { continue }
                let clean = num.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { return clean }
            }
        }
        return ""
    }

    static func validID(_ raw: Any?) -> String {
        var value = raw
        if let dict = raw as? [String: Any] {
            value = dict["id"]
        }
        if let num = value as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID() {
            let n = num.int64Value
            if n <= 0 || n >= 10_000_000_000_000_000 || Double(n) != num.doubleValue { return "" }
            return String(n)
        }
        if let str = value as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.range(of: "^[A-Za-z0-9_-]{1,47}$", options: .regularExpression) != nil {
                return trimmed
            }
        }
        return ""
    }

    static func isSecureURL(_ urlString: String) -> Bool {
        guard urlString.count < 4096, urlString.hasPrefix("https://"),
              let comps = URLComponents(string: urlString),
              comps.host != nil, comps.user == nil, comps.password == nil, comps.fragment == nil else {
            return false
        }
        return true
    }

    static func isVerticalArt(_ urlString: String) -> Bool {
        urlString.contains("/v/") || urlString.contains("/poster/v/")
    }

    static func imageURL(pattern: String, id: String) -> String {
        guard !validID(id).isEmpty, !pattern.isEmpty else { return "" }
        let urlString = pattern.replacingOccurrences(of: "------------------", with: id)
        guard isSecureURL(urlString), let url = URL(string: urlString), let host = url.host, url.port == nil else {
            return ""
        }
        if host == "imgcdn.kim" { return urlString }
        if host.hasSuffix(".nflxso.net") && url.path.hasPrefix("/dnm/api/") { return urlString }
        return ""
    }

    static func cleanEpisodeTitle(_ raw: String, epNum: String) -> String {
        let text = decodeHTML(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        if let regex = try? NSRegularExpression(
            pattern: "^\\s*(?:Episode|Ep\\.?)\\s*\\d+\\s*[:\\-–—.]?\\s*",
            options: [.caseInsensitive]
        ) {
            let range = NSRange(location: 0, length: (text as NSString).length)
            let stripped = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !stripped.isEmpty && stripped != epNum { return stripped }
        }
        return text
    }

    private static func episodeMeta(_ dict: [String: Any]?) -> String {
        guard let dict else { return "" }
        var parts: [String] = []
        let epNum = field(dict, "ep")
        if let info = dict["info"] as? [Any] {
            var date = "", rating = "", runtime = ""
            for entry in info {
                guard let raw = entry as? String else { continue }
                let v = decodeHTML(raw).trimmingCharacters(in: .whitespacesAndNewlines)
                if v.isEmpty { continue }
                if v.range(of: "\\d+\\s*[hm]", options: .regularExpression) != nil && v.count <= 12 {
                    runtime = v
                } else if v.hasPrefix("U/A") || v.hasPrefix("TV-") || v == "A" || v == "PG" || v == "R" {
                    rating = v
                } else if date.isEmpty {
                    date = v
                }
            }
            if !runtime.isEmpty { parts.append(runtime) }
            if !date.isEmpty { parts.append(date) }
            if !rating.isEmpty { parts.append(rating) }
        }
        if parts.isEmpty {
            let time = field(dict, "time", "runtime", "duration")
            if !time.isEmpty { parts.append(time) }
            let year = field(dict, "year")
            if !year.isEmpty { parts.append(year) }
        }
        if !epNum.isEmpty {
            parts.insert("EP \(epNum)", at: 0)
        }
        return parts.joined(separator: "  ·  ")
    }

    static func parseItem(_ dict: [String: Any]?, provider: Int, id: String, art: String) -> MediaItem {
        var metaParts: [String] = []
        for k in ["year", "runtime", "ua", "hdsd"] {
            let v = field(dict, k)
            if !v.isEmpty { metaParts.append(v) }
        }
        return MediaItem(
            provider: provider,
            itemID: id,
            title: field(dict, "title", "name", "t", "ep", "s"),
            art: art,
            meta: metaParts.joined(separator: "  ·  "),
            summary: field(dict, "description", "desc", "ep_desc")
        )
    }

    static func parseEpisode(_ dict: [String: Any]?, provider: Int, id: String, art: String) -> MediaItem {
        guard let dict else {
            return MediaItem(provider: provider, itemID: id, title: "", art: art, meta: "", summary: "")
        }
        let epNum = field(dict, "ep")
        let rawTitle = field(dict, "t", "title", "name")
        let title: String
        if rawTitle.isEmpty {
            if epNum.isEmpty { title = "" }
            else if epNum.allSatisfy(\.isNumber) { title = "Episode \(epNum)" }
            else { title = epNum }
        } else {
            title = cleanEpisodeTitle(rawTitle, epNum: epNum)
        }
        return MediaItem(
            provider: provider,
            itemID: id,
            title: title,
            art: art,
            meta: episodeMeta(dict),
            summary: field(dict, "ep_desc", "desc", "description")
        )
    }

    static func parseItems(_ raw: Any?, provider: Int, pattern: String, limit: Int = 80, episodes: Bool = false) -> [MediaItem] {
        var list: [Any] = []
        if let csv = raw as? String {
            list = csv.split(separator: ",", maxSplits: limit, omittingEmptySubsequences: true)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        } else if let arr = raw as? [Any] {
            list = arr
        }
        var out: [MediaItem] = []
        out.reserveCapacity(min(list.count, limit))
        for entry in list {
            if out.count >= limit { break }
            let key = validID(entry)
            if key.isEmpty { continue }
            let dict = entry as? [String: Any]
            let art = imageURL(pattern: pattern, id: key)
            out.append(episodes
                ? parseEpisode(dict, provider: provider, id: key, art: art)
                : parseItem(dict, provider: provider, id: key, art: art))
        }
        return out
    }

    static func parsePage(_ json: [String: Any], provider: Int) -> CatalogPage {
        let wide = field(json, "detailsimgcdn", "imgcdn_h", "imgcdn")
        let cardPattern = field(json, "imgcdn_h", "imgcdn")
        var features: [MediaItem] = []
        if let slider = json["slider"] as? [[String: Any]] {
            for entry in slider {
                if features.count >= 12 { break }
                let key = validID(entry)
                if key.isEmpty { continue }
                let art = imageURL(pattern: field(entry, "img"), id: key)
                features.append(parseItem(entry, provider: provider, id: key,
                    art: art.isEmpty ? imageURL(pattern: wide, id: key) : art))
            }
        }
        var shelves: [Shelf] = []
        if let posts = json["post"] as? [[String: Any]] {
            for (idx, row) in posts.enumerated() {
                if shelves.count >= 64 { break }
                let cards = parseItems(row["ids"], provider: provider, pattern: cardPattern)
                if cards.isEmpty { continue }
                let name = field(row, "cate")
                shelves.append(Shelf(id: "\(provider)-\(idx)-\(name)", title: name.isEmpty ? "Explore" : name, items: cards))
            }
        }
        if features.isEmpty, let first = shelves.first?.items.first {
            let art = imageURL(pattern: wide, id: first.itemID)
            features.append(MediaItem(
                provider: provider, itemID: first.itemID, title: first.title,
                art: art.isEmpty ? first.art : art, meta: first.meta, summary: first.summary
            ))
        }
        return CatalogPage(featured: features, shelves: shelves)
    }

    static func parseEpisodePage(_ json: [String: Any], provider: Int, epPoster: String, fallbackSeasonID: String) -> EpisodePage {
        let eps = parseItems(json["episodes"], provider: provider, pattern: epPoster, limit: maxEpisodes, episodes: true)
        var hasMore = field(json, "nextPageShow") == "1"
        let nextPage = Int(field(json, "nextPage")) ?? 0
        var nextSeasonID = validID(json["nextPageSeason"])
        if nextSeasonID.isEmpty { nextSeasonID = fallbackSeasonID }
        if nextPage <= 0 { hasMore = false }
        return EpisodePage(episodes: eps, hasMore: hasMore, nextPage: nextPage, nextSeasonID: nextSeasonID)
    }

    static func parseDetail(_ json: [String: Any], original: MediaItem) -> MediaDetail {
        let mainArt = imageURL(pattern: field(json, "main_poster"), id: original.itemID)
        let epPoster = field(json, "ep_poster")
        var morePoster = field(json, "morelike_poster")
        if morePoster.isEmpty { morePoster = epPoster }

        let item = parseItem(json, provider: original.provider, id: original.itemID,
            art: mainArt.isEmpty ? original.art : mainArt)
        let seasonRaw = json["season"] as? [[String: Any]] ?? []
        let seasons = parseItems(seasonRaw, provider: original.provider, pattern: "", limit: 80, episodes: false)
        var selected = 0
        for obj in seasonRaw {
            let isSel = (obj["selected"] as? Bool) == true
            guard isSel else { continue }
            let targetID = validID(obj)
            if let idx = seasons.firstIndex(where: { $0.itemID == targetID }) {
                selected = idx
            }
        }
        let selectedSeasonID = seasons.isEmpty ? original.itemID : seasons[selected].itemID
        let epPage = parseEpisodePage(json, provider: original.provider, epPoster: epPoster, fallbackSeasonID: selectedSeasonID)

        var languages: [String] = []
        if let langArr = json["lang"] as? [[String: Any]] {
            for lo in langArr {
                let name = field(lo, "l", "name", "label")
                let code = field(lo, "s").lowercased()
                if !name.isEmpty && name.lowercased() != "unknown" && code != "und" && !languages.contains(name) {
                    languages.append(name)
                }
            }
        }

        var rating = "", genres = "", cast = "", director = "", maturity = ""
        if let details = json["moredetails"] as? [[String: Any]] {
            for row in details {
                let k = field(row, "k").lowercased()
                let v = field(row, "v")
                if v.isEmpty { continue }
                if k.contains("rating") { rating = v }
                else if k.contains("genre") { genres = v }
                else if k.contains("cast") { cast = v }
                else if k.contains("director") { director = v }
                else if k.contains("maturity desc") { maturity = v }
            }
        }

        let suggestions = parseItems(json["suggest"], provider: original.provider, pattern: morePoster, limit: 24)
        return MediaDetail(
            item: item, seasons: seasons, selectedIndex: selected,
            episodes: epPage.episodes, episodePage: epPage, epPosterPattern: epPoster,
            languages: languages, rating: rating, genres: genres, cast: cast,
            director: director, maturity: maturity, suggestions: suggestions
        )
    }

    static func parseSearch(_ json: [String: Any], provider: Int) -> [MediaItem] {
        let code = StreamingProvider(rawValue: provider)?.code ?? ""
        let ott = field(json, "ott")
        if !ott.isEmpty && ott != code { return [] }
        let pattern = field(json, "imgcdn", "imgcdn_h")
        let first = parseItems(json["searchResult"], provider: provider, pattern: pattern)
        return first.isEmpty ? parseItems(json["results"], provider: provider, pattern: pattern) : first
    }

    static func mergeSearch(feeds: [[MediaItem]], filterProvider: Int?, query: String) -> [MediaItem] {
        var out: [MediaItem] = []
        var seen = Set<String>()
        let lowered = query.lowercased()
        for pass in 0..<2 {
            for i in 0..<80 {
                for feed in feeds {
                    guard i < feed.count else { continue }
                    let card = feed[i]
                    if let filterProvider, card.provider != filterProvider { continue }
                    let exact = card.title.lowercased() == lowered
                    if exact == (pass == 0), seen.insert(card.id).inserted { out.append(card) }
                }
            }
        }
        return out
    }

    static func parseVideo(_ json: [String: Any], item: MediaItem) throws -> StreamVideo {
        let rawURL = field(json, "video_link")
        guard isSecureURL(rawURL), let url = URL(string: rawURL) else {
            throw ServiceError.notice("This title has no compatible video stream.")
        }
        let ref = field(json, "referer")
        let title = field(json, "title")
        return StreamVideo(url: url, referrer: isSecureURL(ref) ? ref : "", title: title.isEmpty ? item.title : title)
    }

    static func formatTime(_ millis: Int64) -> String {
        let total = max(0, millis) / 1000
        let h = total / 3600
        let m = (total / 60) % 60
        let s = total % 60
        return h > 0 ? String(format: "%lld:%02lld:%02lld", h, m, s) : String(format: "%lld:%02lld", m, s)
    }
}
