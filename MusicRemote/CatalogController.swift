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

    // MARK: - APIデータ

    private struct SearchResponse: Decodable {
        let resultCount: Int
        let results: [Track]
    }

    private struct Track: Decodable {
        let wrapperType: String?
        let artistId: Int64?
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
        .applyingTransform(
            .hiraganaToKatakana,
            reverse: false
        )?
        .components(
            separatedBy: CharacterSet.alphanumerics.inverted
        )
        .joined() ?? text.lowercased()
    }

    // MARK: - API通信

    private func request(
        endpoint: String,
        parameters: [URLQueryItem]
    ) async throws -> [Track] {

        var components = URLComponents(
            string: "https://itunes.apple.com/\(endpoint)"
        )!

        components.queryItems = parameters + [
            URLQueryItem(name: "country", value: "JP"),
            URLQueryItem(name: "lang", value: "ja_jp")
        ]

        guard let url = components.url else {
            throw makeError("URLの作成に失敗しました")
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10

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

        return decoded.results
    }

    // MARK: - 通常楽曲検索

    private func searchSongs(
        _ keyword: String
    ) async throws -> [Track] {

        return try await request(
            endpoint: "search",
            parameters: [
                URLQueryItem(name: "term", value: keyword),
                URLQueryItem(name: "media", value: "music"),
                URLQueryItem(name: "entity", value: "song"),
                URLQueryItem(name: "limit", value: "200")
            ]
        )
    }

    // MARK: - アーティスト検索

    private func searchArtists(
        _ keyword: String
    ) async throws -> [Track] {

        return try await request(
            endpoint: "search",
            parameters: [
                URLQueryItem(name: "term", value: keyword),
                URLQueryItem(name: "media", value: "music"),
                URLQueryItem(name: "entity", value: "musicArtist"),
                URLQueryItem(name: "attribute", value: "artistTerm"),
                URLQueryItem(name: "limit", value: "20")
            ]
        )
    }

    // MARK: - アーティストIDから楽曲取得

    private func lookupArtistSongs(
        _ artistID: Int64
    ) async throws -> [Track] {

        return try await request(
            endpoint: "lookup",
            parameters: [
                URLQueryItem(
                    name: "id",
                    value: String(artistID)
                ),
                URLQueryItem(name: "entity", value: "song"),
                URLQueryItem(name: "limit", value: "200")
            ]
        )
    }

    // MARK: - 関連度判定

    private func score(
        _ track: Track,
        keyword: String,
        artistIDs: Set<Int64>
    ) -> Int {

        let query = normalize(keyword)

        guard !query.isEmpty else {
            return 0
        }

        let title = normalize(track.trackName ?? "")
        let artist = normalize(track.artistName ?? "")
        let album = normalize(track.collectionName ?? "")

        var points = 0

        if let id = track.artistId,
           artistIDs.contains(id) {

            points += 300
        }

        if title == query {
            points += 200
        }

        if artist == query {
            points += 180
        }

        if album == query {
            points += 150
        }

        if title.contains(query) {
            points += 100
        }

        if artist.contains(query) {
            points += 90
        }

        if album.contains(query) {
            points += 70
        }

        let words = keyword
            .split(whereSeparator: { $0.isWhitespace })
            .map { normalize(String($0)) }
            .filter { !$0.isEmpty }

        let combined = title + artist + album

        if words.count > 1 &&
            words.allSatisfy({ combined.contains($0) }) {

            points += 120
        }

        return points
    }

    // MARK: - メイン検索

    func search(
        _ keyword: String
    ) async throws -> [[String: Any]] {

        let term = keyword.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !normalize(term).isEmpty else {
            return []
        }

        // 通常検索とアーティスト検索を同時実行

        async let songTask = searchSongs(term)
        async let artistTask = try? searchArtists(term)

        var tracks = try await songTask

        let artists = await artistTask ?? []

        let query = normalize(term)

        var artistIDs = Set<Int64>()

        // 名前が一致するアーティストを取得

        for artist in artists {

            guard let id = artist.artistId,
                  let name = artist.artistName else {
                continue
            }

            if normalize(name) == query {
                artistIDs.insert(id)
            }
        }

        // 一致したアーティストの楽曲を追加

        let additionalTracks = await withTaskGroup(
            of: [Track].self
        ) { group -> [Track] in

            for id in artistIDs.prefix(3) {

                group.addTask {

                    return (
                        try? await self.lookupArtistSongs(id)
                    ) ?? []
                }
            }

            var results: [Track] = []

            for await songs in group {
                results += songs
            }

            return results
        }

        tracks += additionalTracks

        // 重複・無関係な曲を除外

        var usedIDs = Set<Int64>()

        var ranked: [(track: Track, points: Int, order: Int)] = []

        for (index, track) in tracks.enumerated() {

            guard let id = track.trackId else {
                continue
            }

            guard track.isStreamable != false else {
                continue
            }

            let points = score(
                track,
                keyword: term,
                artistIDs: artistIDs
            )

            // 関連度0の曲は表示しない

            guard points > 0 else {
                continue
            }

            guard usedIDs.insert(id).inserted else {
                continue
            }

            ranked.append(
                (
                    track: track,
                    points: points,
                    order: index
                )
            )
        }

        // 関連度順に並び替え

        ranked.sort {

            if $0.points == $1.points {
                return $0.order < $1.order
            }

            return $0.points > $1.points
        }

        // 最大200件を返す

        return ranked.prefix(200).compactMap { result in

            let track = result.track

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

                    continuation.resume(throwing: error)

                } else {

                    continuation.resume(returning: ())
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
