import Foundation
import AVFoundation
import Combine

@MainActor
final class AppState: ObservableObject {
    let service = Service()
    let viewing = ViewingStore()

    @Published var providers: [StreamingProvider] = [.netflix, .prime, .disney]
    @Published var selectedProvider: StreamingProvider = .netflix
    @Published var pageCache: [String: CatalogPage] = [:]
    @Published var loadingKeys: Set<String> = []
    @Published var errorMessages: [String: String] = [:]
    @Published var activePlayback: PlaybackRequest?
    @Published var openingStream = false
    @Published var playbackError: String?
    @Published var pendingRetry: (() -> Void)?
    @Published var shuffleSeed = Int(Date().timeIntervalSince1970 / 86400)

    private var cancellables = Set<AnyCancellable>()

    init() {
        viewing.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        configureAudioSession()
        Task {
            let discovered = await service.fetchProviders()
            if !discovered.isEmpty { providers = discovered }
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
    }

    func cacheKey(_ provider: StreamingProvider, _ section: BrowseSection) -> String {
        "\(provider.rawValue):\(section.rawValue)"
    }

    func loadSection(_ section: BrowseSection, force: Bool = false) async {
        let provider = selectedProvider
        let key = cacheKey(provider, section)
        if !force && pageCache[key] != nil { return }
        guard !loadingKeys.contains(key) else { return }
        loadingKeys.insert(key)
        errorMessages[key] = nil
        do {
            let page = try await service.fetchHome(provider: provider, section: section)
            pageCache[key] = page
        } catch {
            errorMessages[key] = error.localizedDescription
        }
        loadingKeys.remove(key)
    }

    func startPlayback(item: MediaItem, parent: MediaItem? = nil, season: [MediaItem] = []) {
        guard !openingStream else { return }
        openingStream = true
        playbackError = nil
        let targetParent = parent ?? item
        pendingRetry = { [weak self] in
            self?.startPlayback(item: item, parent: targetParent, season: season)
        }
        Task {
            defer { openingStream = false }
            do {
                let video = try await service.fetchVideo(item: item)
                activePlayback = PlaybackRequest(video: video, media: item, parent: targetParent, season: season)
            } catch {
                playbackError = error.localizedDescription
            }
        }
    }
}
