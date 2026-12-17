import Foundation
import MediaPlayer

final class MusicController {
    static let shared = MusicController()

    private let player = MPMusicPlayerController.systemMusicPlayer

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
            "volume": AVAudioSession.sharedInstance().outputVolume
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
        case .none:
            player.repeatMode = .all
        case .all:
            player.repeatMode = .one
        case .one:
            player.repeatMode = .none
        default:
            player.repeatMode = .none
        }
    }
}
