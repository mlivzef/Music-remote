import Foundation
import MusicKit
import MediaPlayer

final class CatalogController {

    static let shared = CatalogController()

    func authorize() async -> Bool {
        let status = await MusicAuthorization.request()
        return status == .authorized
    }

    func search(_ keyword: String) async throws -> [[String: Any]] {

        guard await authorize() else {
            throw NSError(
                domain: "MusicRemote",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Apple Musicへのアクセスが許可されていません"
                ]
            )
        }

        var request = MusicCatalogSearchRequest(
            term: keyword,
            types: [Song.self]
        )

        request.limit = 25

        let response = try await request.response()

        return response.songs.map { song in
            [
                "id": song.id.rawValue,
                "title": song.title,
                "artist": song.artistName,
                "album": song.albumTitle ?? "",
                "duration": song.duration ?? 0,
                "artwork": song.artwork?
                    .url(width: 200, height: 200)?
                    .absoluteString ?? ""
            ]
        }
    }

    @MainActor
    func play(_ id: String) async throws {

        guard await authorize() else {
            throw NSError(
                domain: "MusicRemote",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Apple Musicへのアクセスが許可されていません"
                ]
            )
        }

        let player = MPMusicPlayerController.systemMusicPlayer

        player.setQueue(with: [id])
        player.play()
    }
}
