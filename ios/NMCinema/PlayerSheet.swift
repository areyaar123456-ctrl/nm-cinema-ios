import SwiftUI
import AVKit
import AVFoundation

struct PlayerSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var current: PlaybackRequest
    @State private var player: AVPlayer?
    @State private var timeObserver: Any?
    @State private var endObserver: NSObjectProtocol?
    @State private var showEpisodes = false
    @State private var switchingEpisode = false
    @State private var statusMessage: String?

    init(request: PlaybackRequest) {
        _current = State(initialValue: request)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player {
                AVPlayerRepresentable(player: player)
                    .ignoresSafeArea()
            }

            VStack {
                HStack(spacing: 12) {
                    Button {
                        saveProgress(ended: false)
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                            .background(Color.black.opacity(0.65))
                            .clipShape(Circle())
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayTitle)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        if current.parent.itemID != current.media.itemID && !current.parent.title.isEmpty {
                            Text(current.parent.title)
                                .font(.system(size: 12))
                                .foregroundColor(CinemaTheme.dim)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if current.season.count > 1 {
                        Button {
                            showEpisodes = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "list.bullet")
                                Text("Episodes")
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.65))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.7))
                        }
                    }

                    if let next = current.following() {
                        Button {
                            playEpisode(next)
                        } label: {
                            HStack(spacing: 5) {
                                Text("Next")
                                Image(systemName: "forward.end.fill")
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white)
                            .clipShape(Capsule())
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()

                if switchingEpisode {
                    ProgressView().tint(CinemaTheme.hot).scaleEffect(1.3)
                    Spacer()
                } else if let msg = statusMessage {
                    Text(msg)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(CinemaTheme.card.opacity(0.92))
                        .clipShape(Capsule())
                        .padding(.bottom, 54)
                }
            }
        }
        .onAppear { setupPlayer(for: current) }
        .onDisappear { teardown() }
        .sheet(isPresented: $showEpisodes) {
            NavigationStack {
                List(Array(current.season.enumerated()), id: \.element.id) { index, ep in
                    let isPlaying = ep.storageKey == current.media.storageKey
                    Button {
                        showEpisodes = false
                        if !isPlaying { playEpisode(ep) }
                    } label: {
                        HStack(spacing: 12) {
                            CinemaArtwork(urlString: ep.art.isEmpty ? current.parent.art : ep.art, cornerRadius: 6)
                                .frame(width: 96, height: 54)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(ep.title.isEmpty ? "Episode \(index + 1)" : "\(index + 1). \(ep.title)")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(isPlaying ? CinemaTheme.pink : .white)
                                    .lineLimit(2)
                                if !ep.meta.isEmpty {
                                    Text(ep.meta)
                                        .font(.system(size: 11))
                                        .foregroundColor(CinemaTheme.muted)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            if isPlaying {
                                Image(systemName: "waveform")
                                    .foregroundColor(CinemaTheme.hot)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(CinemaTheme.surface)
                }
                .scrollContentBackground(.hidden)
                .background(CinemaTheme.bg)
                .navigationTitle("Episodes (\(current.season.count))")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showEpisodes = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private var displayTitle: String {
        if !current.video.title.isEmpty { return current.video.title }
        if !current.media.title.isEmpty { return current.media.title }
        return "Now playing"
    }

    private func setupPlayer(for req: PlaybackRequest) {
        teardown()
        try? AVAudioSession.sharedInstance().setActive(true)
        var httpHeaders: [String: String] = ["User-Agent": Service.userAgent]
        if !req.video.referrer.isEmpty {
            httpHeaders["Referer"] = req.video.referrer
        }
        let asset = AVURLAsset(url: req.video.url, options: ["AVURLAssetHTTPHeaderFieldsKey": httpHeaders])
        let item = AVPlayerItem(asset: asset)
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.allowsExternalPlayback = true
        self.player = avPlayer

        if let saved = state.viewing.progress(for: req.media), saved.positionMs > 0 {
            let seekTime = CMTime(value: saved.positionMs, timescale: 1000)
            avPlayer.seek(to: seekTime, toleranceBefore: .zero, toleranceAfter: .zero)
            showHint("Resuming at \(Catalog.formatTime(saved.positionMs))")
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            Task { @MainActor in
                saveProgress(ended: true)
                if let next = current.following() {
                    showHint("Up next: \(next.title)")
                }
            }
        }

        var ticks = 0
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1, preferredTimescale: 1),
            queue: .main
        ) { _ in
            ticks += 1
            if ticks % 10 == 0 {
                Task { @MainActor in saveProgress(ended: false) }
            }
        }

        avPlayer.play()
    }

    private func playEpisode(_ target: MediaItem) {
        guard !switchingEpisode else { return }
        saveProgress(ended: false)
        switchingEpisode = true
        let base = current
        Task {
            defer { switchingEpisode = false }
            do {
                let video = try await state.service.fetchVideo(item: target)
                let updated = PlaybackRequest(video: video, media: target, parent: base.parent, season: base.season)
                current = updated
                setupPlayer(for: updated)
            } catch {
                showHint(error.localizedDescription)
            }
        }
    }

    private func showHint(_ text: String) {
        statusMessage = text
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if statusMessage == text { statusMessage = nil }
        }
    }

    private func saveProgress(ended: Bool) {
        guard let player, let item = player.currentItem else { return }
        let sec = CMTimeGetSeconds(player.currentTime())
        let dur = CMTimeGetSeconds(item.duration)
        guard sec.isFinite, dur.isFinite, dur > 0 else { return }
        let labeledMedia = MediaItem(
            provider: current.media.provider,
            itemID: current.media.itemID,
            title: displayTitle,
            art: current.parent.art,
            meta: current.media.meta,
            summary: current.media.summary
        )
        state.viewing.record(
            media: labeledMedia,
            parent: current.parent,
            positionMs: Int64(sec * 1000),
            durationMs: Int64(dur * 1000),
            ended: ended,
            season: current.season
        )
    }

    private func teardown() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
        player?.pause()
        player = nil
    }
}

private struct AVPlayerRepresentable: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.allowsPictureInPicturePlayback = true
        vc.canStartPictureInPictureAutomaticallyFromInline = true
        vc.entersFullScreenWhenPlaybackBegins = false
        vc.exitsFullScreenWhenPlaybackEnds = false
        vc.view.backgroundColor = .black
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        if uiViewController.player !== player {
            uiViewController.player = player
        }
    }
}
