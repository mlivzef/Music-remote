import Foundation
import MediaPlayer
import MusicKit

final class CatalogController {

    static let shared = CatalogController()

    // MARK: - Apple Music認証

    func authorize() async -> Bool {

        let status = await MusicAuthorization.request()

        return status == .authorized
    }

    // MARK: - 検索データ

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

    // MARK: - 文字列正規化

    private func normalize(_ text: String) -> String {

        return text.folding(
            options: [
                .caseInsensitive,
                .diacriticInsensitive,
                .widthInsensitive
            ],
            locale: Locale(identifier: "ja_JP")
        )
        .components(
            separatedBy: CharacterSet.alphanumerics.inverted
        )
        .joined()
    }

    // MARK: - API検索

    private func fetchTracks(
        keyword: String,
        attribute: String? = nil,
        limit: Int = 100
    ) async throws -> [Track] {

        var components = URLComponents(
            string: "https://itunes.apple.com/search"
        )!

        var items = [

            URLQueryItem(
                name: "term",
                value: keyword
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
                value: String(limit)
            ),

            URLQueryItem(
                name: "lang",
                value: "ja_jp"
            )
        ]

        if let attribute = attribute {

            items.append(
                URLQueryItem(
                    name: "attribute",
                    value: attribute
                )
            )
        }

        components.queryItems = items

        guard let url = components.url else {

            throw makeError(
                "検索URLの作成に失敗しました"
            )
        }

        var request = URLRequest(url: url)

        request.timeoutInterval = 15

        let (data, response) =
            try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else {

            throw makeError(
                "サーバーから応答がありません"
            )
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

        return decoded.results
    }

    // MARK: - 検索スコア

    private func score(
        track: Track,
        keyword: String
    ) -> Int {

        let query = normalize(keyword)

        guard !query.isEmpty else {
            return 0
        }

        let title = normalize(
            track.trackName ?? ""
        )

        let artist = normalize(
            track.artistName ?? ""
        )

        let album = normalize(
            track.collectionName ?? ""
        )

        var result = 0

        if title == query {
            result += 150
        }

        if artist == query {
            result += 140
        }

        if album == query {
            result += 110
        }

        if title.contains(query) {
            result += 70
        }

        if artist.contains(query) {
            result += 65
        }

        if album.contains(query) {
            result += 40
        }

        if title.hasPrefix(query) {
            result += 30
        }

        if artist.hasPrefix(query) {
            result += 25
        }

        let combined = title + artist + album

        let words = keyword.split {
            $0.isWhitespace
        }

        for word in words {

            let normalizedWord = normalize(
                String(word)
            )

            if !normalizedWord.isEmpty &&
                combined.contains(normalizedWord) {

                result += 25
            }
        }

        return result
    }

    // MARK: - メイン検索

    func search(
        _ keyword: String
    ) async throws -> [[String: Any]] {

        let term = keyword.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !term.isEmpty else {
            return []
        }

        // 通常検索

        var tracks = try await fetchTracks(
            keyword: term,
            limit: 100
        )

        // アーティスト・曲名・アルバム検索

        async let artistResults = try? fetchTracks(
            keyword: term,
            attribute: "artistTerm",
            limit: 100
        )

        async let songResults = try? fetchTracks(
            keyword: term,
            attribute: "songTerm",
            limit: 100
        )

        async let albumResults = try? fetchTracks(
            keyword: term,
            attribute: "albumTerm",
            limit: 100
        )

        tracks += await artistResults ?? []
        tracks += await songResults ?? []
        tracks += await albumResults ?? []

        // 重複除去

        var usedIDs = Set<Int64>()

        let uniqueTracks = tracks.filter { track in

            guard let id = track.trackId else {
                return false
            }

            guard track.isStreamable != false else {
                return false
            }

            return usedIDs.insert(id).inserted
        }

        // 関連度順に並び替え

        let rankedTracks = uniqueTracks
            .enumerated()
            .sorted { first, second in

                let firstScore = score(
                    track: first.element,
                    keyword: term
                )

                let secondScore = score(
                    track: second.element,
                    keyword: term
                )

                if firstScore == secondScore {
                    return first.offset < second.offset
                }

                return firstScore > secondScore
            }
            .map { $0.element }

        // 最大200件

        return rankedTracks.prefix(200)
            .compactMap { track -> [String: Any]? in

                guard let id = track.trackId else {
                    return nil
                }

                return [

                    "id": String(id),

                    "title": track.trackName
                        ?? "不明な曲",

                    "artist": track.artistName
                        ?? "",

                    "album": track.collectionName
                        ?? "",

                    "duration":
                        Double(track.trackTimeMillis ?? 0)
                        / 1000.0,

                    "artwork": track.artworkUrl100
                        ?? ""
                ]
            }
    }

    // MARK: - Apple Music再生

    @MainActor
    func play(_ id: String) async throws {

        guard !id.isEmpty,
              Int64(id) != nil else {

            throw makeError(
                "無効な楽曲IDです"
            )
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

    // MARK: - エラー処理

    private func makeError(
        _ message: String
    ) -> NSError {

        return NSError(
            domain: "MusicRemote",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: message
            ]
        )
    }
}
