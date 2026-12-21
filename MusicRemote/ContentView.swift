import SwiftUI
import Swifter
import MediaPlayer
import UIKit
import MusicKit
import Combine

struct ContentView: View {

    @State private var server = HttpServer()
    @State private var status = "停止中"
    @State private var running = false
    @State private var darkMode = false
    @State private var oldBrightness: CGFloat = 0.5

    @State private var serverURL = ""
    @State private var qrImage: UIImage?
    @State private var copied = false
    @State private var bonjourPublished = false
    @State private var bonjourStatus = "準備中"
    @State private var authStatus = ""

    @AppStorage("autoStart")
    private var autoStart = false

    private let music = MusicController.shared
    private let catalog = CatalogController.shared
    private let queue = QueueController.shared
    private let network = NetworkController.shared
    private let bonjour = BonjourController.shared

    private let networkTimer = Timer.publish(
        every: 3,
        on: .main,
        in: .common
    ).autoconnect()

    var body: some View {

        ZStack {

            ScrollView {

                VStack(spacing: 18) {

                    Image("MusicRemoteLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .cornerRadius(20)

                    Text("MusicRemote")
                        .font(.largeTitle)
                        .bold()

                    Text("Version \(AppVersion.current)")
                        .foregroundColor(.secondary)

                    HStack {

                        Circle()
                            .fill(running ? Color.green : Color.gray)
                            .frame(width: 10, height: 10)

                        Text(status)
                            .font(.subheadline)
                    }

                    if running {

                        connectionCard
                    }

                    Button {

                        if running {
                            stopServer()
                        } else {
                            startServer()
                        }

                    } label: {

                        Label(
                            running
                                ? "サーバー停止"
                                : "サーバー起動",
                            systemImage: running
                                ? "stop.circle.fill"
                                : "play.circle.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(running ? .red : .pink)

                    Toggle(
                        "アプリ起動時に自動起動",
                        isOn: $autoStart
                    )
                    .padding(12)
                    .background(Color.secondary.opacity(0.08))
                    .cornerRadius(12)

                    Button("Apple Music認証") {

                        Task {

                            let authorized =
                                await catalog.authorize()

                            authStatus = authorized
                                ? "Apple Music認証成功"
                                : "Apple Music認証失敗"
                        }
                    }
                    .buttonStyle(.bordered)

                    if !authStatus.isEmpty {

                        Text(authStatus)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Button {

                        oldBrightness =
                            UIScreen.main.brightness

                        UIScreen.main.brightness = 0

                        darkMode = true

                    } label: {

                        Label(
                            "疑似消灯モード",
                            systemImage: "moon.fill"
                        )
                    }
                    .buttonStyle(.bordered)
                    .disabled(!running)

                    Text("消灯中は画面タップで復帰")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Text("MusicRemote Server v\(AppVersion.current)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                }
                .padding(20)
            }

            if darkMode {

                Color.black
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {

                        UIScreen.main.brightness =
                            oldBrightness

                        darkMode = false
                    }
                    .persistentSystemOverlaysHidden()
            }
        }
        .statusBar(hidden: darkMode)

        .onAppear {

            if autoStart && !running {
                startServer()
            }
        }

        .onReceive(networkTimer) { _ in

            if running {
                refreshNetwork()
            }
        }
    }

    // 接続情報カード

    private var connectionCard: some View {

        VStack(spacing: 12) {

            Text("接続用URL")
                .font(.headline)

            Text(
                serverURL.isEmpty
                    ? "Wi-FiのIPアドレスを取得できません"
                    : serverURL
            )
            .font(.system(
                size: 16,
                design: .monospaced
            ))
            .multilineTextAlignment(.center)
            .textSelection(.enabled)

            Button {

                UIPasteboard.general.string =
                    serverURL

                copied = true

                DispatchQueue.main.asyncAfter(
                    deadline: .now() + 2
                ) {
                    copied = false
                }

            } label: {

                Label(
                    copied
                        ? "コピーしました"
                        : "URLをコピー",
                    systemImage: copied
                        ? "checkmark"
                        : "doc.on.doc"
                )
            }
            .buttonStyle(.bordered)
            .disabled(serverURL.isEmpty)

            if let image = qrImage {

                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 150, height: 150)
                    .padding(12)
                    .background(Color.white)
                    .cornerRadius(12)

                Text("操作端末のカメラで読み取ってください")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()

            HStack {

                Image(systemName: "wifi")
                    .foregroundColor(
                        bonjourPublished
                            ? Color.green
                            : Color.secondary
                    )

                Text("Bonjour：\(bonjourStatus)")
                    .font(.caption)
            }

            if bonjourPublished {

                Text(bonjour.serviceName)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Button {

                refreshNetwork()

            } label: {

                Label(
                    "接続情報を更新",
                    systemImage: "arrow.clockwise"
                )
                .font(.caption)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(16)
    }

    // ネットワーク情報更新

    private func refreshNetwork() {

        let newURL =
            network.getServerURL() ?? ""

        if serverURL != newURL {

            serverURL = newURL

            qrImage = newURL.isEmpty
                ? nil
                : network.generateQRCode(from: newURL)
        }

        bonjourPublished = bonjour.isPublished

        if bonjour.isPublished {

            bonjourStatus = "公開中"

        } else {

            bonjourStatus =
                bonjour.lastError ?? "準備中"
        }
    }

    // サーバー停止

    private func stopServer() {

        music.stopQueueMonitor()

        bonjour.stop()

        server.stop()

        UIApplication.shared.isIdleTimerDisabled =
            false

        running = false
        status = "停止中"

        serverURL = ""
        qrImage = nil

        bonjourPublished = false
        bonjourStatus = "停止中"

        copied = false

        if darkMode {

            UIScreen.main.brightness =
                oldBrightness

            darkMode = false
        }
    }

    // サーバー起動

    func startServer() {

        guard !running else {
            return
        }

        MPMediaLibrary.requestAuthorization { _ in }

        server["/"] = { _ in

            .ok(.html(webPage))
        }

        // 再生状態

        server["/status"] = { _ in

            let data = DispatchQueue.main.sync {
                music.status()
            }

            return .ok(.json(data))
        }

        // ジャケット画像

        server["/artwork"] = { _ in

            let data = DispatchQueue.main.sync {
                music.artwork()
            }

            guard let data = data else {
                return .notFound
            }

            return .raw(
                200,
                "OK",
                [
                    "Content-Type": "image/jpeg",
                    "Cache-Control": "no-cache"
                ],
                { writer in
                    try writer.write(data)
                }
            )
        }

        // サーバー情報

        server["/info"] = { _ in

            return .ok(.json([
                "name": "MusicRemote",
                "version": AppVersion.current,
                "port": 8080,
                "platform": "iOS"
            ] as [String: Any]))
        }

        // 基本操作

        server.POST["/play"] = { _ in

            DispatchQueue.main.async {
                music.play()
            }

            return .ok(.text("OK"))
        }

        server.POST["/pause"] = { _ in

            DispatchQueue.main.async {
                music.pause()
            }

            return .ok(.text("OK"))
        }

        server.POST["/next"] = { _ in

            DispatchQueue.main.async {
                music.next()
            }

            return .ok(.text("OK"))
        }

        server.POST["/previous"] = { _ in

            DispatchQueue.main.async {
                music.previous()
            }

            return .ok(.text("OK"))
        }

        server.POST["/shuffle"] = { _ in

            DispatchQueue.main.async {
                music.toggleShuffle()
            }

            return .ok(.text("OK"))
        }

        server.POST["/repeat"] = { _ in

            DispatchQueue.main.async {
                music.toggleRepeat()
            }

            return .ok(.text("OK"))
        }

        // シーク

        server.POST["/seek/:seconds"] = { request in

            if let value = request.params[":seconds"],
               let seconds = Double(value) {

                DispatchQueue.main.sync {
                    music.seek(seconds)
                }
            }

            return .ok(.text("OK"))
        }

        // 音量

        server.POST["/volume/:value"] = { request in

            if let value = request.params[":value"],
               let volume = Float(value) {

                DispatchQueue.main.sync {
                    music.setVolume(volume)
                }
            }

            return .ok(.text("OK"))
        }

        // プレイリスト一覧

        server["/playlists"] = { _ in

            let data = DispatchQueue.main.sync {
                music.playlists()
            }

            return .ok(.json(data))
        }

        // プレイリスト内の曲

        server["/playlist/:id"] = { request in

            let id = request.params[":id"] ?? ""

            let data = DispatchQueue.main.sync {
                music.playlistTracks(id)
            }

            return .ok(.json(data))
        }

        // プレイリスト再生

        server.POST["/playlist/:id/play"] = { request in

            let id = request.params[":id"] ?? ""

            let success = DispatchQueue.main.sync {
                music.playPlaylist(id)
            }

            return .ok(.json([
                "success": success
            ]))
        }

        // プレイリストシャッフル

        server.POST["/playlist/:id/shuffle"] = { request in

            let id = request.params[":id"] ?? ""

            let success = DispatchQueue.main.sync {
                music.playPlaylist(id, shuffle: true)
            }

            return .ok(.json([
                "success": success
            ]))
        }

        // プレイリスト内の曲を指定

        server.POST["/playlist/:id/track/:index"] = { request in

            let id = request.params[":id"] ?? ""

            let index = Int(
                request.params[":index"] ?? ""
            ) ?? -1

            let success = DispatchQueue.main.sync {

                music.playTrack(
                    playlistId: id,
                    index: index
                )
            }

            return .ok(.json([
                "success": success
            ]))
        }

        // 楽曲検索（GET互換・JSON POST対応）

        server.GET["/search"] = { request in
            let raw = request.queryParams
                .first(where: { $0.0 == "q" })?.1 ?? ""
            let keyword = raw.removingPercentEncoding ?? raw

            return asyncResponse {
                let songs = try await catalog.search(keyword)
                return [
                    "success": true,
                    "received": raw,
                    "keyword": keyword,
                    "songs": songs
                ]
            }
        }

        server.POST["/search"] = { request in
            guard let json = (try? JSONSerialization.jsonObject(
                with: Data(request.body)
            )) as? [String: Any],
                let keyword = json["q"] as? String else {
                return .ok(.json([
                    "success": false,
                    "error": "検索ワードを受信できませんでした"
                ] as [String: Any]))
            }

            return asyncResponse {
                let songs = try await catalog.search(keyword)
                return [
                    "success": true,
                    "keyword": keyword,
                    "songs": songs
                ]
            }
        }

        // 検索結果から再生

        server.POST["/catalog/play/:id"] = { request in

            let id = request.params[":id"] ?? ""

            return asyncResponse {

                try await catalog.play(id)

                return [
                    "success": true
                ]
            }
        }

        // キュー一覧

        server["/queue"] = { _ in

            return .ok(.json([
                "tracks": queue.list()
            ] as [String: Any]))
        }

        // キュー追加

        server.POST["/queue/add"] = { request in

            let data = Data(request.body)

            guard let json = try? JSONSerialization
                .jsonObject(with: data) as? [String: Any],

                let id = json["id"] as? String,

                Int64(id) != nil else {

                return .ok(.json([
                    "success": false
                ]))
            }

            queue.add(
                id: id,
                title: json["title"] as? String ?? "不明な曲",
                artist: json["artist"] as? String ?? "",
                album: json["album"] as? String ?? "",
                artwork: json["artwork"] as? String ?? "",
                duration: json["duration"] as? Double ?? 0,
                next: json["next"] as? Bool ?? false
            )

            return .ok(.json([
                "success": true,
                "count": queue.count()
            ] as [String: Any]))
        }

        // キュー削除

        server.POST["/queue/remove/:id"] = { request in

            let id = request.params[":id"] ?? ""

            return .ok(.json([
                "success": queue.remove(id)
            ]))
        }

        // キュー並べ替え

        server.POST["/queue/move/:id/:direction"] = { request in

            let id = request.params[":id"] ?? ""

            let direction = Int(
                request.params[":direction"] ?? ""
            ) ?? 0

            return .ok(.json([
                "success": queue.move(
                    id,
                    direction: direction
                )
            ]))
        }

        // キュークリア

        server.POST["/queue/clear"] = { _ in

            queue.clear()

            return .ok(.json([
                "success": true
            ]))
        }

        // キュー再生

        server.POST["/queue/play"] = { _ in

            guard queue.count() > 0 else {

                return .ok(.json([
                    "success": false
                ]))
            }

            DispatchQueue.main.async {
                music.playNextQueuedTrack()
            }

            return .ok(.json([
                "success": true
            ]))
        }

        // HTTPサーバー起動

        do {

            try server.start(
                8080,
                forceIPv4: true
            )

            UIApplication.shared.isIdleTimerDisabled =
                true

            music.startQueueMonitor()

            bonjour.start(port: 8080)

            running = true
            status = "サーバー起動中"

            refreshNetwork()

        } catch {

            running = false

            status = "起動失敗: \(error)"
        }
    }
}

// 非同期レスポンス

private final class ResponseBox {

    private let lock = NSLock()

    private var result: [String: Any] = [
        "success": false,
        "error": "通信タイムアウト"
    ]

    func set(_ value: [String: Any]) {

        lock.lock()

        result = value

        lock.unlock()
    }

    func get() -> [String: Any] {

        lock.lock()

        defer {
            lock.unlock()
        }

        return result
    }
}

private func asyncResponse(
    _ operation: @escaping () async throws -> [String: Any]
) -> HttpResponse {

    let semaphore = DispatchSemaphore(value: 0)

    let box = ResponseBox()

    let task = Task {

        defer {
            semaphore.signal()
        }

        do {

            box.set(
                try await operation()
            )

        } catch {

            box.set([
                "success": false,
                "error": error.localizedDescription
            ])
        }
    }

    if semaphore.wait(
        timeout: .now() + 25
    ) == .timedOut {

        task.cancel()

        return .ok(.json([
            "success": false,
            "error": "通信タイムアウト"
        ] as [String: Any]))
    }

    return .ok(.json(box.get()))
}

// iOSバージョン別処理

extension View {

    @ViewBuilder
    func persistentSystemOverlaysHidden() -> some View {

        if #available(iOS 16.0, *) {

            self.persistentSystemOverlays(.hidden)

        } else {

            self
        }
    }
}

// Webリモコン

private let webPage = """
<!DOCTYPE html>
<html lang="ja">

<head>

<meta charset="UTF-8">

<meta name="viewport"
content="width=device-width, initial-scale=1.0">

<title>MusicRemote</title>

<style>

* {
    box-sizing: border-box;
}

body {
    background: #121212;
    color: white;
    font-family: -apple-system, sans-serif;
    margin: 0;
    padding: 18px;
}

.container {
    max-width: 420px;
    margin: auto;
}

.header {
    text-align: center;
    color: #999;
    font-size: 12px;
    letter-spacing: 2px;
    margin-bottom: 18px;
}

.navigation {
    display: flex;
    gap: 5px;
    margin-bottom: 20px;
}

.navigation button {
    flex: 1;
    font-size: 12px;
    padding: 12px 4px;
    background: #292929;
    border-radius: 10px;
    white-space: nowrap;
}

.navigation button.selected {
    background: #fa2d55;
}

.artwork {
    width: 100%;
    max-width: 300px;
    aspect-ratio: 1;
    margin: auto;
    background: #292929;
    border-radius: 14px;
    overflow: hidden;
    display: flex;
    align-items: center;
    justify-content: center;
    font-size: 80px;
    box-shadow: 0 12px 30px #0008;
}

.artwork img {
    width: 100%;
    height: 100%;
    object-fit: contain;
}

#title {
    font-size: 23px;
    font-weight: bold;
    margin-top: 22px;
    overflow-wrap: anywhere;
}

#artist {
    color: #aaa;
    margin-top: 5px;
}

#album {
    color: #777;
    font-size: 13px;
    margin-top: 4px;
}

input[type=range] {
    width: 100%;
    accent-color: #fa2d55;
    margin: 0;
}

.seek {
    margin-top: 22px;
}

.times {
    display: flex;
    justify-content: space-between;
    color: #aaa;
    font-size: 12px;
    margin-top: 6px;
}

.controls {
    display: flex;
    justify-content: space-around;
    align-items: center;
    margin: 20px 0;
}

button {
    background: transparent;
    color: white;
    border: none;
    font-size: 30px;
    cursor: pointer;
    padding: 10px;
    font-family: inherit;
}

#play {
    font-size: 48px;
}

.active {
    color: #fa2d55;
}

.volume {
    display: flex;
    align-items: center;
    gap: 10px;
    margin: 20px 0 8px;
}

#volumePercent {
    text-align: center;
    color: #aaa;
    font-size: 13px;
}

.modes {
    display: flex;
    justify-content: space-around;
    margin-top: 12px;
}

.modes button {
    font-size: 16px;
}

.library-row {
    display: flex;
    flex-direction: column;
    width: 100%;
    text-align: left;
    padding: 16px 8px;
    border-bottom: 1px solid #333;
    font-size: 16px;
    overflow-wrap: anywhere;
}

.library-row:active {
    background: #292929;
}

.library-subtitle {
    font-size: 12px;
    color: #aaa;
    margin-top: 5px;
}

.playlist-actions,
.queue-actions {
    display: flex;
    gap: 10px;
    margin-bottom: 15px;
}

.playlist-actions button,
.queue-actions button {
    flex: 1;
    background: #fa2d55;
    border-radius: 10px;
    font-size: 14px;
}

.back-button {
    font-size: 15px;
    color: #fa2d55;
}

.message {
    color: #aaa;
    font-size: 13px;
    margin: 12px 0;
    overflow-wrap: anywhere;
}

.search-box {
    display: flex;
    gap: 8px;
    margin-bottom: 15px;
}

.search-box input {
    flex: 1;
    min-width: 0;
    padding: 12px;
    background: #292929;
    border: 1px solid #444;
    border-radius: 10px;
    color: white;
    font-size: 16px;
}

.search-box button {
    background: #fa2d55;
    border-radius: 10px;
    font-size: 15px;
}

.song-row {
    display: flex;
    align-items: center;
    width: 100%;
    gap: 10px;
    padding: 12px 4px;
    border-bottom: 1px solid #333;
}

.song-cover {
    width: 52px;
    height: 52px;
    flex-shrink: 0;
    object-fit: cover;
    background: #292929;
    border-radius: 7px;
}

.song-info {
    flex: 1;
    min-width: 0;
    overflow-wrap: anywhere;
}

.song-title {
    font-size: 15px;
    font-weight: bold;
}

.song-artist {
    font-size: 12px;
    color: #aaa;
    margin-top: 5px;
}

.song-buttons {
    display: flex;
    gap: 3px;
}

.song-buttons button {
    font-size: 20px;
    color: #fa2d55;
    padding: 7px;
}

.queue-buttons {
    display: flex;
    gap: 2px;
}

.queue-buttons button {
    font-size: 18px;
    padding: 6px;
}

.queue-buttons button:disabled {
    opacity: 0.25;
}

.menu {
    position: fixed;
    inset: 0;
    background: #0009;
    display: none;
    align-items: flex-end;
    justify-content: center;
    z-index: 100;
}

.menu-content {
    width: 100%;
    max-width: 450px;
    background: #242424;
    padding: 22px;
    padding-bottom: 35px;
    border-radius: 20px 20px 0 0;
}

.menu-content button {
    display: block;
    width: 100%;
    text-align: left;
    font-size: 17px;
    padding: 16px 8px;
    border-bottom: 1px solid #444;
}

#menuTitle {
    font-size: 19px;
    font-weight: bold;
    margin-bottom: 12px;
}

#toast {
    display: none;
    position: fixed;
    bottom: 30px;
    left: 50%;
    transform: translateX(-50%);
    background: #333;
    color: white;
    padding: 14px 22px;
    border-radius: 14px;
    font-size: 14px;
    white-space: nowrap;
    z-index: 200;
}

.footer {
    text-align: center;
    color: #666;
    font-size: 12px;
    margin-top: 20px;
}

@media (max-height: 750px) {

    .artwork {
        max-width: 230px;
    }
}

</style>

</head>

<body>

<div class="container">

<div class="header">MUSIC REMOTE</div>

<div class="navigation">

    <button id="playerTab"
            class="selected"
            onclick="showPlayer()">
        ♫ 再生中
    </button>

    <button id="libraryTab"
            onclick="showLibrary()">
        ライブラリ
    </button>

    <button id="searchTab"
            onclick="showSearch()">
        🔍 検索
    </button>

    <button id="queueTab"
            onclick="showQueue()">
        キュー 0
    </button>

</div>

<!-- 再生画面 -->

<div id="playerPage">

    <div class="artwork">

        <span id="placeholder">♫</span>

        <img id="cover" style="display:none">

    </div>

    <div id="title">再生していません</div>

    <div id="artist"></div>

    <div id="album"></div>

    <div class="seek">

        <input type="range"
               id="seek"
               min="0"
               max="100"
               value="0">

        <div class="times">

            <span id="position">0:00</span>

            <span id="duration">0:00</span>

        </div>

    </div>

    <div class="controls">

        <button onclick="cmd('previous')">⏮</button>

        <button id="play"
                onclick="togglePlay()">▶</button>

        <button onclick="cmd('next')">⏭</button>

    </div>

    <div class="volume">

        <span>🔈</span>

        <input type="range"
               id="volume"
               min="0"
               max="1"
               step="0.01"
               value="0.5">

        <span>🔊</span>

    </div>

    <div id="volumePercent">50%</div>

    <div class="modes">

        <button id="shuffle"
                onclick="cmd('shuffle')">
            🔀 OFF
        </button>

        <button id="repeat"
                onclick="cmd('repeat')">
            🔁 OFF
        </button>

    </div>

</div>

<!-- ライブラリ -->

<div id="libraryPage" style="display:none">

    <button class="back-button"
            id="backButton"
            onclick="showLibrary()"
            style="display:none">
        ＜ プレイリスト
    </button>

    <h2 id="libraryTitle">プレイリスト</h2>

    <div id="playlistActions"
         class="playlist-actions"
         style="display:none">

        <button onclick="playCurrentPlaylist(false)">
            ▶ 再生
        </button>

        <button onclick="playCurrentPlaylist(true)">
            🔀 シャッフル
        </button>

    </div>

    <div id="libraryMessage" class="message"></div>

    <div id="libraryList"></div>

</div>

<!-- 検索画面 -->

<div id="searchPage" style="display:none">

    <h2>Apple Music</h2>

    <form class="search-box"
          onsubmit="searchMusic(); return false;">

        <input type="search"
               id="searchInput"
               placeholder="曲名・アーティスト名"
               autocomplete="off">

        <button type="submit">検索</button>

    </form>

    <div id="searchMessage" class="message">
        Apple Musicの楽曲を検索
    </div>

    <div id="searchResults"></div>

</div>

<!-- キュー画面 -->

<div id="queuePage" style="display:none">

    <h2>次に再生</h2>

    <div class="queue-actions">

        <button onclick="playQueueNow()">
            ▶ キューを再生
        </button>

        <button onclick="clearQueue()"
                style="background:#333">
            すべて削除
        </button>

    </div>

    <div id="queueMessage" class="message"></div>

    <div id="queueList"></div>

</div>

<div class="footer">

    MusicRemote v\(AppVersion.current)

</div>

</div>

<!-- 曲操作メニュー -->

<div id="songMenu"
     class="menu"
     onclick="if(event.target===this)closeMenu()">

    <div class="menu-content">

        <div id="menuTitle"></div>

        <button onclick="menuPlay()">
            ▶ 今すぐ再生
        </button>

        <button onclick="menuAdd(true)">
            ⏭ 次に再生
        </button>

        <button onclick="menuAdd(false)">
            ＋ 最後に再生
        </button>

        <button onclick="closeMenu()"
                style="color:#aaa">
            キャンセル
        </button>

    </div>

</div>

<div id="toast"></div>

<script>

let playing = false;
let lastTrack = null;
let seeking = false;
let changingVolume = false;
let volumeLockUntil = 0;
let updating = false;

let currentPlaylist = null;
let libraryRequest = 0;
let searchRequest = 0;
let queueRequest = 0;

let libraryPlaying = false;
let queueBusy = false;
let queueLoading = false;
let currentPage = 'player';
let selectedSong = null;
let toastTimer = null;
let lastQueueSignature = null;

const $ = id => document.getElementById(id);

const seek = $('seek');
const volume = $('volume');
const cover = $('cover');
const placeholder = $('placeholder');

// 通知表示

function toast(message) {

    $('toast').textContent = message;

    $('toast').style.display = 'block';

    clearTimeout(toastTimer);

    toastTimer = setTimeout(() => {

        $('toast').style.display = 'none';

    }, 1800);
}

// 基本操作

async function cmd(action) {

    try {

        const response = await fetch(
            '/' + action,
            { method: 'POST' }
        );

        if (!response.ok) throw new Error();

        setTimeout(update, 300);

    } catch(e) {

        toast('通信エラー');
    }
}

function togglePlay() {

    cmd(playing ? 'pause' : 'play');
}

function formatTime(value) {

    value = Math.max(
        0,
        Math.floor(value || 0)
    );

    const min = Math.floor(value / 60);

    const sec = value % 60;

    return min + ':' +
        String(sec).padStart(2, '0');
}

// 音量

function showVolume(value) {

    $('volumePercent').textContent =
        Math.round(Number(value) * 100) + '%';
}

volume.oninput = function() {

    changingVolume = true;

    showVolume(volume.value);
};

volume.onchange = async function() {

    await cmd('volume/' + volume.value);

    volumeLockUntil = Date.now() + 1500;

    changingVolume = false;
};

volume.onpointercancel = function() {

    changingVolume = false;
};

// シークバー

seek.oninput = function() {

    seeking = true;

    $('position').textContent =
        formatTime(seek.value);
};

seek.onchange = async function() {

    await cmd('seek/' + seek.value);

    setTimeout(() => {

        seeking = false;

    }, 500);
};

seek.onpointercancel = function() {

    seeking = false;
};

// ジャケット画像

cover.onload = function() {

    cover.style.display = 'block';

    placeholder.style.display = 'none';
};

cover.onerror = function() {

    cover.style.display = 'none';

    placeholder.style.display = 'block';
};

// 再生状態更新

async function update() {

    if (updating) return;

    updating = true;

    try {

        const response = await fetch(
            '/status',
            { cache: 'no-store' }
        );

        if (!response.ok) throw new Error();

        const s = await response.json();

        $('title').textContent = s.title;

        $('artist').textContent = s.artist;

        $('album').textContent = s.album;

        playing = s.playing;

        $('play').textContent =
            playing ? '⏸' : '▶';

        $('queueTab').textContent =
            'キュー ' + (s.queueCount || 0);

        if (!seeking) {

            seek.max = s.duration || 1;

            seek.value = s.position || 0;

            $('position').textContent =
                formatTime(s.position);
        }

        $('duration').textContent =
            formatTime(s.duration);

        if (!changingVolume &&
            Date.now() >= volumeLockUntil) {

            volume.value = s.volume;

            showVolume(s.volume);
        }

        $('shuffle').textContent =
            s.shuffle ? '🔀 ON' : '🔀 OFF';

        $('shuffle').classList.toggle(
            'active',
            s.shuffle
        );

        const repeat = $('repeat');

        if (s.repeat === 2) {

            repeat.textContent = '🔂 1曲';

        } else if (s.repeat === 3) {

            repeat.textContent = '🔁 全曲';

        } else {

            repeat.textContent = '🔁 OFF';
        }

        repeat.classList.toggle(
            'active',
            s.repeat === 2 || s.repeat === 3
        );

        const trackKey =
            s.trackId + s.title +
            s.artist + s.album;

        if (lastTrack !== trackKey) {

            lastTrack = trackKey;

            cover.style.display = 'none';

            placeholder.style.display = 'block';

            cover.src =
                '/artwork?t=' + Date.now();
        }

    } catch(e) {

        console.log(e);

    } finally {

        updating = false;
    }
}

// 画面切り替え

function selectPage(page) {

    currentPage = page;

    ['player', 'library', 'search', 'queue']
        .forEach(name => {

            $(name + 'Page').style.display =
                name === page ? 'block' : 'none';

            $(name + 'Tab').classList.toggle(
                'selected',
                name === page
            );
        });

    window.scrollTo(0, 0);
}

function showPlayer() {

    libraryRequest++;

    searchRequest++;

    selectPage('player');

    update();
}

function showSearch() {

    libraryRequest++;

    selectPage('search');
}

function showQueue() {

    libraryRequest++;

    searchRequest++;

    selectPage('queue');

    lastQueueSignature = null;

    loadQueue();
}

// ライブラリ

function addLibraryRow(title, subtitle, action) {

    const row = document.createElement('button');

    row.className = 'library-row';

    const name = document.createElement('span');

    name.textContent = title;

    const sub = document.createElement('span');

    sub.className = 'library-subtitle';

    sub.textContent = subtitle;

    row.appendChild(name);

    row.appendChild(sub);

    row.onclick = action;

    $('libraryList').appendChild(row);
}

async function showLibrary() {

    const request = ++libraryRequest;

    searchRequest++;

    selectPage('library');

    $('playlistActions').style.display = 'none';

    $('backButton').style.display = 'none';

    $('libraryTitle').textContent =
        'プレイリスト';

    $('libraryList').innerHTML = '';

    $('libraryMessage').textContent =
        '読み込み中...';

    currentPlaylist = null;

    try {

        const response = await fetch(
            '/playlists',
            { cache: 'no-store' }
        );

        if (!response.ok) throw new Error();

        const playlists = await response.json();

        if (request !== libraryRequest) return;

        $('libraryMessage').textContent =
            playlists.length === 0
            ? 'プレイリストがありません'
            : '';

        playlists.forEach(p => {

            addLibraryRow(
                '♫ ' + p.name,
                p.count + '曲',
                () => openPlaylist(p.id, p.name)
            );
        });

    } catch(e) {

        if (request === libraryRequest) {

            $('libraryMessage').textContent =
                '読み込みに失敗しました';
        }
    }
}

async function openPlaylist(id, name) {

    const request = ++libraryRequest;

    currentPlaylist = id;

    $('libraryTitle').textContent = name;

    $('libraryList').innerHTML = '';

    $('backButton').style.display = 'block';

    $('playlistActions').style.display = 'none';

    $('libraryMessage').textContent =
        '読み込み中...';

    window.scrollTo(0, 0);

    try {

        const response = await fetch(
            '/playlist/' + id,
            { cache: 'no-store' }
        );

        if (!response.ok) throw new Error();

        const tracks = await response.json();

        if (request !== libraryRequest) return;

        $('libraryMessage').textContent =
            tracks.length + '曲';

        if (tracks.length > 0) {

            $('playlistActions').style.display =
                'flex';
        }

        tracks.forEach(track => {

            addLibraryRow(

                (track.index + 1) +
                    '. ' + track.title,

                track.artist + ' ・ ' +
                    formatTime(track.duration),

                () => libraryPlay(
                    '/playlist/' + id +
                    '/track/' + track.index
                )
            );
        });

    } catch(e) {

        if (request === libraryRequest) {

            $('libraryMessage').textContent =
                '曲一覧の取得に失敗しました';
        }
    }
}

async function playCurrentPlaylist(shuffle) {

    if (!currentPlaylist) return;

    const action = shuffle ? 'shuffle' : 'play';

    await libraryPlay(
        '/playlist/' + currentPlaylist +
        '/' + action
    );
}

async function libraryPlay(path) {

    if (libraryPlaying) return;

    libraryPlaying = true;

    try {

        const response = await fetch(
            path,
            { method: 'POST' }
        );

        if (!response.ok) throw new Error();

        const result = await response.json();

        if (result.success) {

            showPlayer();

            setTimeout(update, 700);

        } else {

            alert(
                result.error ||
                '再生できませんでした'
            );
        }

    } catch(e) {

        alert('通信に失敗しました');

    } finally {

        libraryPlaying = false;
    }
}

// 楽曲検索

async function searchMusic() {

    const keyword =
        $('searchInput').value.trim();

    if (!keyword) return;

    const request = ++searchRequest;

    $('searchInput').blur();

    $('searchResults').innerHTML = '';

    $('searchMessage').textContent =
        '検索中...';

    try {

        const response = await fetch(
            '/search',
            {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ q: keyword }),
                cache: 'no-store'
            }
        );

        if (!response.ok) throw new Error();

        const result = await response.json();

        if (request !== searchRequest) return;

        if (!result.success) {

            $('searchMessage').textContent =
                result.error || '検索失敗';

            return;
        }

        const songs = result.songs || [];

        $('searchMessage').textContent =
            songs.length === 0
            ? '楽曲が見つかりませんでした'
            : songs.length + '件の検索結果';

        songs.forEach(addSearchRow);

    } catch(e) {

        if (request === searchRequest) {

            $('searchMessage').textContent =
                '検索通信に失敗しました';
        }
    }
}

// 曲情報表示

function createSongRow(song) {

    const row = document.createElement('div');

    row.className = 'song-row';

    const image = document.createElement('img');

    image.className = 'song-cover';

    image.loading = 'lazy';

    if (song.artwork) {

        image.src = song.artwork;
    }

    image.onerror = function() {

        image.removeAttribute('src');
    };

    const info = document.createElement('div');

    info.className = 'song-info';

    const title = document.createElement('div');

    title.className = 'song-title';

    title.textContent = song.title;

    const artist = document.createElement('div');

    artist.className = 'song-artist';

    artist.textContent =
        song.artist + ' ・ ' +
        formatTime(song.duration);

    info.appendChild(title);

    info.appendChild(artist);

    row.appendChild(image);

    row.appendChild(info);

    return row;
}

function makeButton(label, action) {

    const button = document.createElement('button');

    button.textContent = label;

    button.onclick = action;

    return button;
}

function addSearchRow(song) {

    const row = createSongRow(song);

    const buttons = document.createElement('div');

    buttons.className = 'song-buttons';

    buttons.appendChild(
        makeButton('▶', () => {

            libraryPlay(
                '/catalog/play/' +
                encodeURIComponent(song.id)
            );
        })
    );

    buttons.appendChild(
        makeButton('•••', () => {

            openMenu(song);
        })
    );

    row.appendChild(buttons);

    $('searchResults').appendChild(row);
}

// 曲操作メニュー

function openMenu(song) {

    selectedSong = song;

    $('menuTitle').textContent = song.title;

    $('songMenu').style.display = 'flex';
}

function closeMenu() {

    $('songMenu').style.display = 'none';

    selectedSong = null;
}

function menuPlay() {

    const song = selectedSong;

    closeMenu();

    if (!song) return;

    libraryPlay(
        '/catalog/play/' +
        encodeURIComponent(song.id)
    );
}

function menuAdd(next) {

    const song = selectedSong;

    closeMenu();

    if (!song) return;

    addToQueue(song, next);
}

// キュー追加

async function addToQueue(song, next) {

    try {

        const response = await fetch(
            '/queue/add',
            {
                method: 'POST',

                headers: {
                    'Content-Type': 'application/json'
                },

                body: JSON.stringify({
                    ...song,
                    next: next
                })
            }
        );

        if (!response.ok) throw new Error();

        const result = await response.json();

        if (!result.success) throw new Error();

        $('queueTab').textContent =
            'キュー ' + result.count;

        toast(
            next
            ? '次に再生へ追加しました'
            : 'キューに追加しました'
        );

    } catch(e) {

        toast('追加に失敗しました');
    }
}

// キュー一覧

async function loadQueue() {

    if (currentPage !== 'queue' ||
        queueBusy ||
        queueLoading) return;

    queueLoading = true;

    const request = ++queueRequest;

    try {

        const response = await fetch(
            '/queue',
            { cache: 'no-store' }
        );

        if (!response.ok) throw new Error();

        const result = await response.json();

        if (request !== queueRequest ||
            currentPage !== 'queue') return;

        const tracks = result.tracks || [];

        const signature = JSON.stringify(tracks);

        if (signature === lastQueueSignature) return;

        lastQueueSignature = signature;

        $('queueList').innerHTML = '';

        $('queueMessage').textContent =
            tracks.length === 0
            ? '再生待ちの曲はありません'
            : tracks.length + '曲が再生待ち';

        tracks.forEach((track, index) => {

            const row = createSongRow(track);

            const buttons =
                document.createElement('div');

            buttons.className = 'queue-buttons';

            const up = makeButton(
                '↑',
                () => moveQueue(track.queueId, -1)
            );

            const down = makeButton(
                '↓',
                () => moveQueue(track.queueId, 1)
            );

            const remove = makeButton(
                '✕',
                () => removeQueue(track.queueId)
            );

            up.disabled = index === 0;

            down.disabled =
                index === tracks.length - 1;

            remove.style.color = '#fa2d55';

            buttons.appendChild(up);

            buttons.appendChild(down);

            buttons.appendChild(remove);

            row.appendChild(buttons);

            $('queueList').appendChild(row);
        });

    } catch(e) {

        if (request === queueRequest &&
            currentPage === 'queue') {

            lastQueueSignature = null;

            $('queueMessage').textContent =
                'キューの取得に失敗しました';
        }

    } finally {

        queueLoading = false;
    }
}

// キュー操作

async function queueAction(path) {

    if (queueBusy) return false;

    queueBusy = true;

    queueRequest++;

    try {

        const response = await fetch(
            path,
            { method: 'POST' }
        );

        if (!response.ok) throw new Error();

        const result = await response.json();

        if (!result.success) {

            toast('操作できませんでした');

            return false;
        }

        return true;

    } catch(e) {

        toast('通信エラー');

        return false;

    } finally {

        queueBusy = false;

        lastQueueSignature = null;

        loadQueue();

        update();
    }
}

async function removeQueue(id) {

    const success = await queueAction(
        '/queue/remove/' + id
    );

    if (success) {

        toast('削除しました');
    }
}

async function moveQueue(id, direction) {

    await queueAction(
        '/queue/move/' +
        id + '/' + direction
    );
}

async function clearQueue() {

    if (!confirm(
        '再生待ちの曲をすべて削除しますか？'
    )) return;

    const success = await queueAction(
        '/queue/clear'
    );

    if (success) {

        toast('キューをクリアしました');
    }
}

async function playQueueNow() {

    const success = await queueAction(
        '/queue/play'
    );

    if (success) {

        showPlayer();

        toast('キューの再生を要求しました');

        setTimeout(update, 1000);
    }
}

// 自動更新

setInterval(update, 1000);

setInterval(() => {

    if (currentPage === 'queue') {

        loadQueue();
    }

}, 1500);

update();

</script>

</body>
</html>
"""
