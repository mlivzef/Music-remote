import Foundation

final class QueueController {

    static let shared = QueueController()

    struct Track {

        let queueId: String
        let id: String
        let title: String
        let artist: String
        let album: String
        let artwork: String
        let duration: Double

        var json: [String: Any] {
            return [
                "queueId": queueId,
                "id": id,
                "title": title,
                "artist": artist,
                "album": album,
                "artwork": artwork,
                "duration": duration
            ]
        }
    }

    private var tracks: [Track] = []
    private let lock = NSLock()

    // キュー一覧

    func list() -> [[String: Any]] {

        lock.lock()
        defer { lock.unlock() }

        return tracks.map { $0.json }
    }

    // 曲を追加

    func add(
        id: String,
        title: String,
        artist: String,
        album: String,
        artwork: String,
        duration: Double,
        next: Bool = false
    ) {

        let track = Track(
            queueId: UUID().uuidString,
            id: id,
            title: title,
            artist: artist,
            album: album,
            artwork: artwork,
            duration: duration
        )

        lock.lock()
        defer { lock.unlock() }

        if next {
            tracks.insert(track, at: 0)
        } else {
            tracks.append(track)
        }
    }

    // 曲を削除

    func remove(_ queueId: String) -> Bool {

        lock.lock()
        defer { lock.unlock() }

        guard let index = tracks.firstIndex(
            where: { $0.queueId == queueId }
        ) else {
            return false
        }

        tracks.remove(at: index)

        return true
    }

    // 曲順の変更

    func move(
        _ queueId: String,
        direction: Int
    ) -> Bool {

        lock.lock()
        defer { lock.unlock() }

        guard direction == -1 ||
              direction == 1 else {
            return false
        }

        guard let index = tracks.firstIndex(
            where: { $0.queueId == queueId }
        ) else {
            return false
        }

        let destination = index + direction

        guard tracks.indices.contains(
            destination
        ) else {
            return false
        }

        tracks.swapAt(index, destination)

        return true
    }

    // 次の曲を確認

    func peekNext() -> Track? {

        lock.lock()
        defer { lock.unlock() }

        return tracks.first
    }

    // 次の曲を取り出す

    func popNext() -> Track? {

        lock.lock()
        defer { lock.unlock() }

        guard !tracks.isEmpty else {
            return nil
        }

        return tracks.removeFirst()
    }

    // キューをクリア

    func clear() {

        lock.lock()
        defer { lock.unlock() }

        tracks.removeAll()
    }

    // 曲数

    func count() -> Int {

        lock.lock()
        defer { lock.unlock() }

        return tracks.count
    }
}
