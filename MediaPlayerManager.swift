import Foundation
import MediaPlayer
import Combine

/// Безопасная обёртка над MPMusicPlayerController.systemMusicPlayer.
/// Предотвращает вылеты при отсутствии разрешений NSAppleMusicUsageDescription,
/// на симуляторе или при пустой медиатеке.
@MainActor
final class MediaPlayerManager: ObservableObject {
    @Published var title = "Нет активного трека"
    @Published var artist = "Откройте Apple Music или нажмите Play"
    @Published var isPlaying = false
    @Published var artwork: UIImage?
    @Published var authStatusText = "Готово"
    @Published var isAuthorized = false

    private let player = MPMusicPlayerController.systemMusicPlayer
    private var isObserving = false

    init() {
        checkAuthorizationAndObserve()
    }

    deinit {
        if isObserving {
            player.endGeneratingPlaybackNotifications()
            NotificationCenter.default.removeObserver(self)
        }
    }

    func requestAccessAndRefresh() {
        MPMediaLibrary.requestAuthorization { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                self.updateAuthState(status)
                if status == .authorized {
                    self.startObservingIfNeeded()
                    self.syncNowPlaying()
                }
            }
        }
    }

    func checkAuthorizationAndObserve() {
        let status = MPMediaLibrary.authorizationStatus()
        updateAuthState(status)
        if status == .authorized {
            startObservingIfNeeded()
            syncNowPlaying()
        }
    }

    private func updateAuthState(_ status: MPMediaLibraryAuthorizationStatus) {
        switch status {
        case .authorized:
            isAuthorized = true
            authStatusText = "Apple Music подключён"
        case .notDetermined:
            isAuthorized = false
            authStatusText = "Требуется доступ к медиатеке"
        case .denied, .restricted:
            isAuthorized = false
            authStatusText = "Нет доступа (Настройки → VAZ DRIVE)"
        @unknown default:
            isAuthorized = false
            authStatusText = "Неизвестный статус"
        }
    }

    private func startObservingIfNeeded() {
        guard !isObserving else { return }
        isObserving = true
        player.beginGeneratingPlaybackNotifications()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleNowPlayingChanged),
            name: .MPMusicPlayerControllerNowPlayingItemDidChange,
            object: player
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePlaybackStateChanged),
            name: .MPMusicPlayerControllerPlaybackStateDidChange,
            object: player
        )
    }

    @objc private func handleNowPlayingChanged() {
        Task { @MainActor in
            self.syncNowPlaying()
        }
    }

    @objc private func handlePlaybackStateChanged() {
        Task { @MainActor in
            self.syncNowPlaying()
        }
    }

    func syncNowPlaying() {
        isPlaying = (player.playbackState == .playing)
        if let item = player.nowPlayingItem {
            title = item.title ?? "Без названия"
            artist = item.artist ?? "Неизвестный исполнитель"
            artwork = item.artwork?.image(at: CGSize(width: 240, height: 240))
        } else {
            title = isAuthorized ? "Музыка не выбрана" : "Нет доступа к медиатеке"
            artist = isAuthorized ? "Запустите трек в Apple Music" : "Нажмите «Разрешить доступ»"
            artwork = nil
        }
    }

    func togglePlayPause() {
        guard isAuthorized else {
            requestAccessAndRefresh()
            return
        }
        if player.playbackState == .playing {
            player.pause()
        } else {
            player.prepareToPlay()
            player.play()
        }
        syncNowPlaying()
    }

    func nextTrack() {
        guard isAuthorized else {
            requestAccessAndRefresh()
            return
        }
        player.skipToNextItem()
        syncNowPlaying()
    }

    func previousTrack() {
        guard isAuthorized else {
            requestAccessAndRefresh()
            return
        }
        player.skipToPreviousItem()
        syncNowPlaying()
    }
}
