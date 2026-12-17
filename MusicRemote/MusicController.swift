import Foundation
import MediaPlayer
import AVFoundation
import UIKit

final class MusicController {

    static let shared = MusicController()

    private let player =
        MPMusicPlayerController.systemMusicPlayer

    private let volumeView = MPVolumeView(frame: .zero)

    private let queue = QueueController.shared
    private let catalog = CatalogController.shared

    private var queueTimer: Timer?
    private var queueTransitioning = false
    private var manualPause = false

    private var lastPosition: Double = 0
    private var lastDuration: Double = 0
    private var lastTrackID: UInt64 = 0
    private var wasPlaying = false

    // 再生状態

    func status() -> [String: Any] {

        let item = player.nowPlayingItem
        let position = player.currentPlaybackTime

        return [
            "title": item?.title ?? "再生していません",
            "artist": item?.artist ?? "",
            "album": item?.albumTitle ?? "",
            "duration": item?.playbackDuration ?? 0,
            "position": position.isFinite ? position : 0,
            "playing": player.playbackState == .playing,
            "shuffle": player.shuffleMode == .songs,
            "repeat": player.repeatMode.rawValue,
            "volume": AVAudioSession.sharedInstance().outputVolume,
            "trackId": String(item?.persistentID ?? 0),
            "queueCount": queue.count()
        ]
    }

    // 基本操作

    func play() {

        manualPause = false
        player.play()
    }

    func pause() {

        manualPause = true
        player.pause()
    }

    func next() {

        manualPause = false

        if queue.count() > 0 {
            playNextQueuedTrack()
        } else {
            player.skipToNextItem()
        }
    }

    func previous() {

        manualPause = false
        player.skipToPreviousItem()
    }

    // シーク

    func seek(_ seconds: Double) {

        guard seconds.isFinite,
              let item = player.nowPlayingItem else {
            return
        }

        player.currentPlaybackTime =
            min(max(seconds, 0), item.playbackDuration)
    }

    // シャッフル

    func toggleShuffle() {

        player.shuffleMode =
            player.shuffleMode == .songs
            ? .off
            : .songs
    }

    // リピート

    func toggleRepeat() {

        switch player.repeatMode {

        case .all:
            player.repeatMode = .one

        case .one:
            player.repeatMode = .none

        default:
            player.repeatMode = .all
        }
    }

    // 音量

    func setVolume(_ value: Float) {

        guard value.isFinite else {
            return
        }

        let volume = min(max(value, 0), 1)

        if let slider = volumeView.subviews
            .compactMap({ $0 as? UISlider })
            .first {

            slider.setValue(
                volume,
                animated: false
            )

            slider.sendActions(
                for: .valueChanged
            )
        }
    }

    // ジャケット画像

    func artwork() -> Data? {

        guard let artwork = player.nowPlayingItem?.artwork,

              let image = artwork.image(
                at: CGSize(
                    width: 500,
                    height: 500
                )
              ) else {
            return nil
        }

        return image.jpegData(
            compressionQuality: 0.8
        )
    }

    // プレイリスト取得

    private func allPlaylists() -> [MPMediaPlaylist] {

        let query = MPMediaQuery.playlists()

        return query.collections?
            .compactMap {
                $0 as? MPMediaPlaylist
            } ?? []
    }

    private func findPlaylist(
        _ id: String
    ) -> MPMediaPlaylist? {

        return allPlaylists().first {
            String($0.persistentID) == id
        }
    }

    func playlists() -> [[String: Any]] {

        return allPlaylists().map { playlist in

            [
                "id": String(playlist.persistentID),
                "name": playlist.name ?? "名称未設定",
                "count": playlist.items.count
            ]
        }
    }

    // プレイリスト内の曲

    func playlistTracks(
        _ id: String
    ) -> [[String: Any]] {

        guard let playlist = findPlaylist(id) else {
            return []
        }

        return playlist.items.enumerated().map {
            index, item in

            [
                "id": String(item.persistentID),
                "index": index,
                "title": item.title ?? "不明な曲",
                "artist": item.artist ?? "",
                "album": item.albumTitle ?? "",
                "duration": item.playbackDuration
            ]
        }
    }

    // プレイリスト再生

    @discardableResult
    func playPlaylist(
        _ id: String,
        shuffle: Bool = false
    ) -> Bool {

        guard let playlist = findPlaylist(id),
              !playlist.items.isEmpty else {
            return false
        }

        manualPause = false

        player.setQueue(
            with: MPMediaItemCollection(
                items: playlist.items
            )
        )

        player.shuffleMode =
            shuffle ? .songs : .off

        player.play()

        return true
    }

    // プレイリスト内の曲を指定

    @discardableResult
    func playTrack(
        playlistId: String,
        index: Int
    ) -> Bool {

        guard let playlist = findPlaylist(playlistId),

              playlist.items.indices.contains(index) else {
            return false
        }

        manualPause = false

        let items = playlist.items

        let collection = MPMediaItemCollection(
            items: items
        )

        let descriptor =
            MPMusicPlayerMediaItemQueueDescriptor(
                itemCollection: collection
            )

        descriptor.startItem = items[index]

        player.setQueue(with: descriptor)

        player.shuffleMode = .off

        player.play()

        return true
    }

    // キュー監視開始

    func startQueueMonitor() {

        stopQueueMonitor()

        resetPlaybackTracking()

        queueTimer = Timer.scheduledTimer(
            withTimeInterval: 0.5,
            repeats: true
        ) { [weak self] _ in

            self?.checkQueue()
        }
    }

    // キュー監視停止

    func stopQueueMonitor() {

        queueTimer?.invalidate()
        queueTimer = nil
    }

    // 再生状態の記録をリセット

    private func resetPlaybackTracking() {

        lastPosition = 0
        lastDuration = 0
        lastTrackID = 0
        wasPlaying = false
    }

    // 曲の終了を監視

    private func checkQueue() {

        guard !queueTransitioning else {
            return
        }

        let item = player.nowPlayingItem

        let trackID = item?.persistentID ?? 0

        let rawPosition = player.currentPlaybackTime

        let position =
            rawPosition.isFinite ? rawPosition : 0

        let duration =
            item?.playbackDuration ?? 0

        let playing =
            player.playbackState == .playing

        let nearEnd =
            lastDuration > 0 &&
            lastPosition >= lastDuration - 2.0

        let trackChanged =
            lastTrackID != 0 &&
            trackID != lastTrackID

        let playbackStopped =
            wasPlaying &&
            player.playbackState == .stopped

        let restarted =
            wasPlaying &&
            nearEnd &&
            position < 1.5

        if queue.count() > 0 &&
           !manualPause &&
           player.repeatMode != .one &&
           nearEnd &&
           (trackChanged || playbackStopped || restarted) {

            playNextQueuedTrack()

            return
        }

        lastPosition = position
        lastDuration = duration
        lastTrackID = trackID
        wasPlaying = playing
    }

    // キューの先頭を再生

    func playNextQueuedTrack() {

        guard !queueTransitioning,

              let track = queue.peekNext() else {
            return
        }

        queueTransitioning = true
        manualPause = false

        Task { @MainActor in

            defer {

                queueTransitioning = false

                resetPlaybackTracking()
            }

            do {

                try await catalog.play(track.id)

                _ = queue.remove(track.queueId)

            } catch {

                print(
                    "Queue playback error:",
                    error.localizedDescription
                )
            }
        }
    }
}
