import Foundation
import AVFoundation

/// 播放内核：AVPlayer（HLS 原生硬件解码、AirPlay、后台音频）
final class PlayerModel: ObservableObject {

    let player = AVPlayer()

    @Published var title: String
    @Published var episodes: [Episode]
    @Published var index: Int
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var errorText: String?
    @Published var rate: Float = 1.0
    @Published var loadingEpisode = false

    var api: ApiClient?
    var onRecord: ((Drama, Episode, Double, Double) -> Void)?

    private let request: PlayRequest
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var resumeAt: Double = 0
    private var lastRecordTime: Double = 0
    private var hasStarted = false

    var drama: Drama? {
        if case .drama(let d, _, _) = request.source { return d }
        return nil
    }

    var currentEpisode: Episode? {
        guard index >= 0, index < episodes.count else { return nil }
        return episodes[index]
    }

    var hasEpisodes: Bool { episodes.count > 1 }

    init(request: PlayRequest) {
        self.request = request
        self.title = request.title
        if case .drama(_, let eps, let start) = request.source {
            self.episodes = eps
            self.index = max(0, min(start, max(eps.count - 1, 0)))
        } else {
            self.episodes = []
            self.index = 0
        }
        configureAudioSession()
        addObservers()
    }

    deinit {
        if let token = timeObserver {
            player.removeTimeObserver(token)
        }
        if let observer = endObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = failObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - 外部入口

    func start(resumeAt position: Double) {
        guard !hasStarted else { return }
        hasStarted = true
        resumeAt = position
        Task { await open(index: index) }
    }

    // MARK: - 播放控制

    func togglePlay() {
        if player.timeControlStatus == .playing {
            player.pause()
            isPlaying = false
        } else {
            player.playImmediately(atRate: rate)
            isPlaying = true
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func seek(to seconds: Double) {
        guard duration > 0 || seconds > 0 else { return }
        let target = max(0, min(seconds, duration > 0 ? duration : seconds))
        let time = CMTime(seconds: target, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = target
    }

    func setRate(_ newRate: Float) {
        rate = newRate
        if player.timeControlStatus == .playing {
            player.playImmediately(atRate: newRate)
        }
    }

    func openEpisode(_ newIndex: Int) async {
        guard newIndex >= 0, newIndex < episodes.count else { return }
        resumeAt = 0
        await open(index: newIndex)
    }

    func playNext() {
        guard index + 1 < episodes.count else { return }
        resumeAt = 0
        Task { await open(index: index + 1) }
    }

    func playPrevious() {
        guard index - 1 >= 0 else { return }
        resumeAt = 0
        Task { await open(index: index - 1) }
    }

    // MARK: - 加载

    private func open(index newIndex: Int) async {
        index = newIndex
        loadingEpisode = true
        defer { loadingEpisode = false }

        var target: URL?
        switch request.source {
        case .direct(let raw):
            target = URL(string: raw)
        case .drama(let drama, let eps, _):
            guard newIndex >= 0, newIndex < eps.count else { return }
            guard let api = api else {
                errorText = "客户端未就绪"
                return
            }
            do {
                target = try await api.fetchPlayback(drama: drama, episode: eps[newIndex])
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                return
            }
        }

        guard let url = target else {
            errorText = "播放地址无效"
            return
        }
        errorText = nil
        play(url: url)
    }

    private func play(url: URL) {
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        currentTime = 0
        duration = 0
        lastRecordTime = 0
        isBuffering = true
        errorText = nil

        if resumeAt > 5 {
            let time = CMTime(seconds: resumeAt, preferredTimescale: 600)
            player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        resumeAt = 0
        player.playImmediately(atRate: rate)
        isPlaying = true
    }

    // MARK: - 观察

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }

    private func addObservers() {
        let interval = CMTime(seconds: 0.4, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self else { return }
            let seconds = time.seconds
            if seconds.isFinite {
                self.currentTime = max(0, seconds)
            }
            if let item = self.player.currentItem {
                let total = item.duration
                if total.isNumeric, total.seconds.isFinite, total.seconds > 0 {
                    self.duration = total.seconds
                }
                if item.status == .failed {
                    self.errorText = item.error?.localizedDescription ?? "这个地址播放不了"
                }
            }
            self.isPlaying = self.player.timeControlStatus == .playing
            self.isBuffering = self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate

            if self.currentTime - self.lastRecordTime > 5 {
                self.lastRecordTime = self.currentTime
                if let drama = self.drama, let episode = self.currentEpisode {
                    self.onRecord?(drama, episode, self.currentTime, self.duration)
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
                                                            object: nil,
                                                            queue: .main) { [weak self] note in
            guard let self = self else { return }
            guard let item = note.object as? AVPlayerItem, item === self.player.currentItem else { return }
            if self.index + 1 < self.episodes.count {
                self.resumeAt = 0
                Task { await self.open(index: self.index + 1) }
            } else {
                self.player.pause()
                self.isPlaying = false
            }
        }

        failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime,
                                                             object: nil,
                                                             queue: .main) { [weak self] note in
            guard let self = self else { return }
            if let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error {
                self.errorText = error.localizedDescription
            } else {
                self.errorText = "播放失败，换个线路试试"
            }
        }
    }
}