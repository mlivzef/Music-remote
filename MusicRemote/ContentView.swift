import SwiftUI
import Swifter
import MediaPlayer
import UIKit

struct ContentView: View {
    @State private var server = HttpServer()
    @State private var status = "停止中"
    @State private var running = false
    @State private var darkMode = false
    @State private var oldBrightness: CGFloat = 0.5

    private let music = MusicController.shared

    var body: some View {
        ZStack {
            VStack(spacing: 24) {
                Text("MusicRemote")
                    .font(.largeTitle)
                    .bold()

                Text("Version 0.5")
                    .foregroundColor(.secondary)

                Text(status)

                Button("サーバー起動") {
                    startServer()
                }
                .buttonStyle(.borderedProminent)
                .disabled(running)

                Button("サーバー停止") {
                    server.stop()
                    UIApplication.shared.isIdleTimerDisabled = false
                    running = false
                    status = "停止中"
                }
                .buttonStyle(.bordered)
                .disabled(!running)

                Button("疑似消灯モード") {
                    oldBrightness = UIScreen.main.brightness
                    UIScreen.main.brightness = 0
                    darkMode = true
                }
                .buttonStyle(.bordered)
                .disabled(!running)

                Text("消灯中は画面タップで復帰")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding()

            if darkMode {
                Color.black
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        UIScreen.main.brightness = oldBrightness
                        darkMode = false
                    }
                    .persistentSystemOverlaysHidden()
            }
        }
        .statusBar(hidden: darkMode)
    }

    func startServer() {
        MPMediaLibrary.requestAuthorization { _ in }

        server["/"] = { _ in
            .ok(.html(webPage))
        }

        server["/status"] = { _ in
            let data = DispatchQueue.main.sync {
                music.status()
            }
            return .ok(.json(data))
        }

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

        server.POST["/play"] = { _ in
            DispatchQueue.main.async { music.play() }
            return .ok(.text("OK"))
        }

        server.POST["/pause"] = { _ in
            DispatchQueue.main.async { music.pause() }
            return .ok(.text("OK"))
        }

        server.POST["/next"] = { _ in
            DispatchQueue.main.async { music.next() }
            return .ok(.text("OK"))
        }

        server.POST["/previous"] = { _ in
            DispatchQueue.main.async { music.previous() }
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

        server.POST["/seek/:seconds"] = { request in
            if let value = request.params[":seconds"],
               let seconds = Double(value) {
                DispatchQueue.main.sync {
                    music.seek(seconds)
                }
            }
            return .ok(.text("OK"))
        }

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

        // プレイリスト内の曲一覧

        server["/playlist/:id"] = { request in
            let id = request.params[":id"] ?? ""

            let data = DispatchQueue.main.sync {
                music.playlistTracks(id)
            }

            return .ok(.json(data))
        }

        // プレイリスト通常再生

        server.POST["/playlist/:id/play"] = { request in
            let id = request.params[":id"] ?? ""

            let success = DispatchQueue.main.sync {
                music.playPlaylist(id)
            }

            return .ok(.json(["success": success]))
        }

        // プレイリストシャッフル再生

        server.POST["/playlist/:id/shuffle"] = { request in
            let id = request.params[":id"] ?? ""

            let success = DispatchQueue.main.sync {
                music.playPlaylist(id, shuffle: true)
            }

            return .ok(.json(["success": success]))
        }

        // 選択した曲から再生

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

            return .ok(.json(["success": success]))
        }

        do {
            try server.start(8080, forceIPv4: true)

            UIApplication.shared.isIdleTimerDisabled = true

            running = true
            status = "サーバー起動中 :8080"

        } catch {
            status = "起動失敗: \(error)"
        }
    }
}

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
    padding: 20px;
}

.container {
    max-width: 400px;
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
    gap: 8px;
    margin-bottom: 20px;
}

.navigation button {
    flex: 1;
    font-size: 15px;
    background: #292929;
    border-radius: 10px;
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

.library {
    margin-top: 20px;
}

.library h2 {
    font-size: 23px;
    overflow-wrap: anywhere;
}

.library-row {
    display: flex;
    flex-direction: column;
    width: 100%;
    text-align: left;
    padding: 16px 8px;
    border-bottom: 1px solid #333;
    cursor: pointer;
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

.playlist-actions {
    display: flex;
    gap: 10px;
    margin-bottom: 15px;
}

.playlist-actions button {
    flex: 1;
    background: #fa2d55;
    border-radius: 10px;
    font-size: 15px;
}

.back-button {
    font-size: 15px;
    color: #fa2d55;
}

#libraryMessage {
    color: #aaa;
    font-size: 13px;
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
        ☰ ライブラリ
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

    <button onclick="cmd('previous')">
        ⏮
    </button>

    <button id="play"
            onclick="togglePlay()">
        ▶
    </button>

    <button onclick="cmd('next')">
        ⏭
    </button>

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

<!-- ライブラリ画面 -->

<div id="libraryPage"
     class="library"
     style="display:none">

    <button class="back-button"
            id="backButton"
            onclick="showLibrary()"
            style="display:none">
        ＜ プレイリスト
    </button>

    <h2 id="libraryTitle">
        プレイリスト
    </h2>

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

    <div id="libraryMessage"></div>

    <div id="libraryList"></div>

</div>

<div class="footer">
    MusicRemote v0.5
</div>

</div>

<script>

let playing = false;
let lastTrack = null;
let seeking = false;
let changingVolume = false;
let volumeLockUntil = 0;
let updating = false;

let currentPlaylist = null;
let libraryRequest = 0;
let libraryPlaying = false;

const seek =
    document.getElementById('seek');

const volume =
    document.getElementById('volume');

const cover =
    document.getElementById('cover');

const placeholder =
    document.getElementById('placeholder');

const playerPage =
    document.getElementById('playerPage');

const libraryPage =
    document.getElementById('libraryPage');

const libraryList =
    document.getElementById('libraryList');

const libraryTitle =
    document.getElementById('libraryTitle');

const libraryMessage =
    document.getElementById('libraryMessage');

const playlistActions =
    document.getElementById('playlistActions');

const backButton =
    document.getElementById('backButton');

const playerTab =
    document.getElementById('playerTab');

const libraryTab =
    document.getElementById('libraryTab');


// 音量表示

function showVolume(value) {
    document.getElementById(
        'volumePercent'
    ).textContent =
        Math.round(Number(value) * 100) + '%';
}


// 基本操作

async function cmd(action) {
    try {
        const response = await fetch(
            '/' + action,
            { method: 'POST' }
        );

        if (!response.ok) {
            throw new Error('通信エラー');
        }

        setTimeout(update, 300);

    } catch(e) {
        console.log(e);
    }
}

function togglePlay() {
    cmd(playing ? 'pause' : 'play');
}


// 再生時間の変換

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


// シークバー

seek.oninput = function() {
    seeking = true;

    document.getElementById(
        'position'
    ).textContent =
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


// 音量スライダー

volume.oninput = function() {
    changingVolume = true;
    showVolume(volume.value);
};

volume.onchange = async function() {
    changingVolume = true;

    await cmd('volume/' + volume.value);

    volumeLockUntil = Date.now() + 1500;

    changingVolume = false;
};

volume.onpointercancel = function() {
    changingVolume = false;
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


// 再生状態の更新

async function update() {
    if (updating) return;

    updating = true;

    try {
        const response = await fetch(
            '/status',
            { cache: 'no-store' }
        );

        if (!response.ok) {
            throw new Error('通信エラー');
        }

        const s = await response.json();

        document.getElementById(
            'title'
        ).textContent = s.title;

        document.getElementById(
            'artist'
        ).textContent = s.artist;

        document.getElementById(
            'album'
        ).textContent = s.album;

        playing = s.playing;

        document.getElementById(
            'play'
        ).textContent =
            playing ? '⏸' : '▶';

        if (!seeking) {
            seek.max = s.duration || 1;
            seek.value = s.position || 0;

            document.getElementById(
                'position'
            ).textContent =
                formatTime(s.position);
        }

        document.getElementById(
            'duration'
        ).textContent =
            formatTime(s.duration);

        if (!changingVolume &&
            Date.now() >= volumeLockUntil) {

            volume.value = s.volume;
            showVolume(s.volume);
        }

        const shuffle =
            document.getElementById('shuffle');

        shuffle.textContent =
            s.shuffle ? '🔀 ON' : '🔀 OFF';

        shuffle.classList.toggle(
            'active',
            s.shuffle
        );

        const repeat =
            document.getElementById('repeat');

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
            s.trackId +
            s.title +
            s.artist +
            s.album;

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


// 再生画面に切り替え

function showPlayer() {
    libraryRequest++;

    playerPage.style.display = 'block';

    libraryPage.style.display = 'none';

    playerTab.classList.add('selected');

    libraryTab.classList.remove('selected');

    window.scrollTo(0, 0);

    update();
}


// ライブラリの項目を追加

function addLibraryRow(title, subtitle, action) {

    const row =
        document.createElement('button');

    row.className = 'library-row';

    const name =
        document.createElement('span');

    name.textContent = title;

    const sub =
        document.createElement('span');

    sub.className = 'library-subtitle';

    sub.textContent = subtitle;

    row.appendChild(name);

    row.appendChild(sub);

    row.onclick = action;

    libraryList.appendChild(row);
}


// プレイリスト一覧

async function showLibrary() {

    const request = ++libraryRequest;

    playerPage.style.display = 'none';

    libraryPage.style.display = 'block';

    playerTab.classList.remove('selected');

    libraryTab.classList.add('selected');

    playlistActions.style.display = 'none';

    backButton.style.display = 'none';

    libraryTitle.textContent =
        'プレイリスト';

    libraryList.innerHTML = '';

    libraryMessage.textContent =
        '読み込み中...';

    currentPlaylist = null;

    window.scrollTo(0, 0);

    try {

        const response = await fetch(
            '/playlists',
            { cache: 'no-store' }
        );

        if (!response.ok) throw new Error();

        const playlists =
            await response.json();

        if (request !== libraryRequest) return;

        libraryMessage.textContent = '';

        if (playlists.length === 0) {

            libraryMessage.textContent =
                'プレイリストがありません';

            return;
        }

        playlists.forEach(p => {

            addLibraryRow(
                '♫ ' + p.name,
                p.count + '曲',
                () => openPlaylist(
                    p.id,
                    p.name
                )
            );

        });

    } catch(e) {

        if (request === libraryRequest) {

            libraryMessage.textContent =
                '読み込みに失敗しました';

        }
    }
}


// プレイリスト内の曲一覧

async function openPlaylist(id, name) {

    const request = ++libraryRequest;

    currentPlaylist = id;

    libraryTitle.textContent = name;

    libraryList.innerHTML = '';

    backButton.style.display = 'block';

    playlistActions.style.display = 'none';

    libraryMessage.textContent =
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

        libraryMessage.textContent =
            tracks.length + '曲';

        if (tracks.length > 0) {

            playlistActions.style.display =
                'flex';

        }

        tracks.forEach(track => {

            addLibraryRow(

                (track.index + 1) +
                    '. ' + track.title,

                track.artist + ' ・ ' +
                    formatTime(track.duration),

                () => playTrack(
                    id,
                    track.index
                )
            );

        });

    } catch(e) {

        if (request === libraryRequest) {

            libraryMessage.textContent =
                '曲一覧の取得に失敗しました';

        }
    }
}


// プレイリスト再生

async function playCurrentPlaylist(shuffle) {

    if (!currentPlaylist) return;

    const action =
        shuffle ? 'shuffle' : 'play';

    await libraryPlay(
        '/playlist/' +
        currentPlaylist +
        '/' +
        action
    );
}


// 曲を指定して再生

async function playTrack(id, index) {

    await libraryPlay(
        '/playlist/' +
        id +
        '/track/' +
        index
    );
}


// ライブラリからの再生処理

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

            alert('再生できませんでした');

        }

    } catch(e) {

        alert('通信に失敗しました');

    } finally {

        libraryPlaying = false;

    }
}


// 1秒ごとに再生状態を更新

setInterval(update, 1000);

update();

</script>

</body>
</html>
"""
