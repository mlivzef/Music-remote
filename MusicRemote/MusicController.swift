import Foundation
import MediaPlayer
import AVFoundation
import UIKit

final class MusicController {
    static let shared = MusicController()

    private let player = MPMusicPlayerController.systemMusicPlayer
    private let volumeView = MPVolumeView(frame: .zero)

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

    func setVolume(_ value: Float) {
        guard value.isFinite else { return }

        let volume = min(max(value, 0), 1)

        if let slider = volumeView.subviews
            .compactMap({ $0 as? UISlider }).first {

            slider.setValue(volume, animated: false)
            slider.sendActions(for: .valueChanged)
        }
    }

    func artwork() -> Data? {
        guard let artwork = player.nowPlayingItem?.artwork,
              let image = artwork.image(
                at: CGSize(width: 500, height: 500)
              ) else {
            return nil
        }

        return image.jpegData(compressionQuality: 0.8)
    }
}
