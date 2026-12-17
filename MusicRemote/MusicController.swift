import Foundation
import MediaPlayer
import AVFoundation
import UIKit

final class MusicController {
    static let shared = MusicController()

    private let player = MPMusicPlayerController.systemMusicPlayer
    private let volumeView = MPVolumeView(frame: .zero)

    // MARK: - 再生状態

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
            "trackId": String(item?.persistentID ?? 0)
        ]
    }

    // MARK: - 基本操作

    func play() {
        player.play()
    }

    func pause() {
        player.pause()
    }

    func next() {
        player.skipToNextItem()
    }

    func previous() {
        player.skipToPreviousItem()
    }

    func seek(_ seconds: Double) {
        guard seconds.isFinite,
              let item = player.nowPlayingItem else { return }

        player.currentPlaybackTime =
            min(max(seconds, 0), item.playbackDuration)
    }

    func toggleShuffle() {
        player.shuffleMode =
            player.shuffleMode == .songs ? .off : .songs
    }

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

    // MARK: - 音量調節

    func setVolume(_ value: Float) {
        guard value.isFinite else { return }

        let volume = min(max(value, 0), 1)

        if let slider = volumeView.subviews
            .compactMap({ $0 as? UISlider }).first {

            slider.setValue(volume, animated: false)
            slider.sendActions(for: .valueChanged)
        }
    }

    // MARK: - ジャケット画像

    func artwork() -> Data? {
        guard let artwork = player.nowPlayingItem?.artwork,
              let image = artwork.image(
                at: CGSize(width: 500, height: 500)
              ) else {
            return nil
        }

        return image.jpegData(compressionQuality: 0.8)
    }

    // MARK: - プレイリスト取得

    private func allPlaylists() -> [MPMediaPlaylist] {
        let query = MPMediaQuery.playlists()

        return query.collections?
            .compactMap { $0 as? MPMediaPlaylist } ?? []
    }

    private func findPlaylist(_ id: String) -> MPMediaPlaylist? {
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

    // MARK: - プレイリスト内の曲一覧

    func playlistTracks(_ id: String) -> [[String: Any]] {
        guard let playlist = findPlaylist(id) else {
            return []
        }

        return playlist.items.enumerated().map { index, item in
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

    // MARK: - プレイリスト再生

    @discardableResult
    func playPlaylist(
        _ id: String,
        shuffle: Bool = false
    ) -> Bool {

        guard let playlist = findPlaylist(id),
              !playlist.items.isEmpty else {
            return false
        }

        player.setQueue(
            with: MPMediaItemCollection(
                items: playlist.items
            )
        )

        player.shuffleMode = shuffle ? .songs : .off
        player.play()

        return true
    }

    // MARK: - 選択した曲から再生

    @discardableResult
    func playTrack(
        playlistId: String,
        index: Int
    ) -> Bool {

        guard let playlist = findPlaylist(playlistId),
              playlist.items.indices.contains(index) else {
            return false
        }

        let items = playlist.items

        let collection = MPMediaItemCollection(
            items: items
        )

        let descriptor = MPMusicPlayerMediaItemQueueDescriptor(
            itemCollection: collection
        )

        descriptor.startItem = items[index]

        player.setQueue(with: descriptor)
        player.shuffleMode = .off
        player.play()

        return true
    }
}
