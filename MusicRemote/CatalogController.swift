import Foundation
import MediaPlayer
import MusicKit

final class CatalogController {

    static let shared = CatalogController()

    // Apple Music利用許可

    func authorize() async -> Bool {
        let status = await MusicAuthorization.request()
        return status == .authorized
    }

    // iTunes Search APIのレスポンス

    private struct SearchResponse: Decodable {
        let resultCount: Int
        let results: [Track]
    }

    private struct Track: Decodable {
        let trackId: Int64?
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let trackTimeMillis: Int?
        let artworkUrl100: String?
        let isStreamable: Bool?
    }

    // 楽曲検索

    func search(_ keyword: String) async throws -> [[String: Any]] {

        let term = keyword.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !term.isEmpty else {
            return []
        }

        var components = URLComponents(
            string: "https://itunes.apple.com/search"
        )!

        components.queryItems = [
            URLQueryItem(
                name: "term",
                value: term
            ),
            URLQueryItem(
                name: "country",
                value: "JP"
            ),
            URLQueryItem(
                name: "media",
                value: "music"
            ),
            URLQueryItem(
                name: "entity",
                value: "song"
            ),
            URLQueryItem(
                name: "limit",
                value: "50"
            ),
            URLQueryItem(
                name: "lang",
                value: "ja_jp"
            )
        ]

        guard let url = components.url else {
            throw makeError("検索URLの作成に失敗しました")
        }

        var request = URLRequest(url: url)

        request.timeoutInterval = 15

        let (data, response) =
            try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw makeError("サーバーから応答がありません")
        }

        guard http.statusCode == 200 else {
            throw makeError(
                "検索エラー HTTP \(http.statusCode)"
            )
        }

        let decoded = try JSONDecoder().decode(
            SearchResponse.self,
            from: data
        )

        var usedIDs = Set<Int64>()

        return decoded.results.compactMap { track -> [String: Any]? in

            guard let id = track.trackId else {
                return nil
            }

            guard track.isStreamable != false else {
                return nil
            }

            guard usedIDs.insert(id).inserted else {
                return nil
            }

            return [
                "id": String(id),

                "title":
                    track.trackName ?? "不明な曲",

                "artist":
                    track.artistName ?? "",

                "album":
                    track.collectionName ?? "",

                "duration":
                    Double(track.trackTimeMillis ?? 0) / 1000.0,

                "artwork":
                    track.artworkUrl100 ?? ""
            ]
        }
    }

    // 検索結果からApple Musicで再生

    @MainActor
    func play(_ id: String) async throws {

        guard !id.isEmpty,
              Int64(id) != nil else {
            throw makeError("無効な楽曲IDです")
        }

        guard await authorize() else {
            throw makeError(
                "Apple Musicへのアクセスが許可されていません"
            )
        }

        let player =
            MPMusicPlayerController.systemMusicPlayer

        player.setQueue(with: [id])

        player.shuffleMode = .off

        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Void, Error>) in

            player.prepareToPlay { error in

                if let error = error {

                    continuation.resume(
                        throwing: error
                    )

                } else {

                    continuation.resume(
                        returning: ()
                    )

                }
            }
        }

        player.play()
    }

    // エラー生成

    private func makeError(_ message: String) -> NSError {

        return NSError(
            domain: "MusicRemote",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: message
            ]
        )
    }
}
