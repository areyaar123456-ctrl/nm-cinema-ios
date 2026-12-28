import Foundation
import Combine

@MainActor
final class ViewingStore: ObservableObject {
    @Published private(set) var recent: [WatchMark] = []
    @Published private(set) var liked: Set<String> = []
    @Published private(set) var hidden: Set<String> = []
    @Published private(set) var recentSearches: [String] = []

    private let defaults = UserDefaults.standard
    private let progressKey = "nm_cinema_progress_v1"
    private let likedKey = "nm_cinema_liked_v1"
    private let hiddenKey = "nm_cinema_hidden_v1"
    private let searchKey = "nm_cinema_searches_v1"

    init() {
        if let data = defaults.data(forKey: progressKey),
           let decoded = try? JSONDecoder().decode([WatchMark].self, from: data) {
            recent = Array(decoded.prefix(60))
        }
        liked = Set(defaults.stringArray(forKey: likedKey) ?? [])
        hidden = Set(defaults.stringArray(forKey: hiddenKey) ?? [])
        recentSearches = defaults.stringArray(forKey: searchKey) ?? []
    }

    func isLiked(_ item: MediaItem) -> Bool { liked.contains(item.storageKey) }

    func toggleLike(_ item: MediaItem) {
        let key = item.storageKey
        hidden.remove(key)
        if liked.remove(key) == nil {
            liked.insert(key)
        }
        trim(&liked)
        saveFlags()
    }

    func hide(_ item: MediaItem) {
        let key = item.storageKey
        liked.remove(key)
        hidden.insert(key)
        trim(&hidden)
        saveFlags()
    }

    func progress(for item: MediaItem) -> WatchMark? {
        recent.first { $0.media.storageKey == item.storageKey && !$0.finished }
    }

    func latestUnfinished(for parent: MediaItem) -> WatchMark? {
        recent.first { $0.parent.storageKey == parent.storageKey && !$0.finished }
    }

    func unfinished() -> [WatchMark] {
        var seen = Set<String>()
        var out: [WatchMark] = []
        for mark in recent where !mark.finished {
            if seen.insert(mark.parent.storageKey).inserted {
                out.append(mark)
            }
            if out.count >= 12 { break }
        }
        return out
    }

    func record(media: MediaItem, parent: MediaItem, positionMs: Int64, durationMs: Int64, ended: Bool, season: [MediaItem]) {
        guard positionMs >= 5000 || ended else { return }
        let finished = ended || (durationMs > 0 && durationMs - positionMs <= min(30_000, durationMs / 20))
        recent.removeAll { $0.media.storageKey == media.storageKey }
        let safeParentArt = (parent.art.contains("?") || !parent.art.hasPrefix("https://imgcdn.kim/")) ? "" : parent.art
        let cleanParent = MediaItem(provider: parent.provider, itemID: parent.itemID,
            title: parent.title, art: safeParentArt, meta: "", summary: "")
        let cleanMedia = MediaItem(provider: media.provider, itemID: media.itemID,
            title: media.title, art: safeParentArt, meta: "", summary: "")
        let ids = finished ? [] : Array(season.prefix(Catalog.maxEpisodes).map(\.itemID))
        recent.insert(WatchMark(media: cleanMedia, parent: cleanParent,
            positionMs: max(0, positionMs), durationMs: max(0, durationMs),
            finished: finished, seasonIDs: ids), at: 0)
        if recent.count > 60 { recent = Array(recent.prefix(60)) }
        persistProgress()
    }

    func removeSeries(_ parent: MediaItem) {
        recent.removeAll { $0.parent.storageKey == parent.storageKey }
        persistProgress()
    }

    func addSearchTerm(_ term: String) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        recentSearches.insert(trimmed, at: 0)
        if recentSearches.count > 6 { recentSearches = Array(recentSearches.prefix(6)) }
        defaults.set(recentSearches, forKey: searchKey)
    }

    func clearAll() {
        recent = []
        liked = []
        hidden = []
        recentSearches = []
        defaults.removeObject(forKey: progressKey)
        defaults.removeObject(forKey: likedKey)
        defaults.removeObject(forKey: hiddenKey)
        defaults.removeObject(forKey: searchKey)
    }

    private func trim(_ set: inout Set<String>) {
        while set.count > 200, let first = set.first { set.remove(first) }
    }

    private func saveFlags() {
        defaults.set(Array(liked), forKey: likedKey)
        defaults.set(Array(hidden), forKey: hiddenKey)
    }

    private func persistProgress() {
        if let data = try? JSONEncoder().encode(recent) {
            defaults.set(data, forKey: progressKey)
        }
    }
}
