import SwiftUI
import MediaPlayer
import Swifter

struct ContentView: View {
    @State private var server = HttpServer()
    @State private var status = "停止中"

    private let music = MusicController.shared

    var body: some View {
        VStack(spacing: 25) {
            Image(systemName: "music.note.house")
                .font(.system(size: 70))
                .foregroundColor(.pink)

            Text("MusicRemote")
                .font(.largeTitle)
                .bold()

            Text(status)

            Button("サーバー起動") {
                startServer()
            }
            .buttonStyle(.borderedProminent)
            .tint(.pink)

            Button("サーバー停止") {
                server.stop()
                status = "停止中"
                UIApplication.shared.isIdleTimerDisabled = false
            }

            Text("Port: 8080")
                .foregroundColor(.gray)

            Text("MusicRemote v0.3")
                .font(.caption)
        }
        .padding()
    }

    func startServer() {
        guard !server.operating else { return }

        server["/"] = { _ in
            return .ok(.html(webPage))
        }

        server["/status"] = { _ in
            let data = DispatchQueue.main.sync {
                music.status()
            }
            return .ok(.json(data))
        }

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

        server.POST["/seek/:seconds"] = { request in
            if let value = request.params[":seconds"],
               let seconds = Double(value) {
                DispatchQueue.main.async {
                    music.seek(seconds)
                }
            }
            return .ok(.text("OK"))
        }

        do {
            try server.start(8080, forceIPv4: true)
            status = "サーバー稼働中"
            UIApplication.shared.isIdleTimerDisabled = true
        } catch {
            status = "エラー: \(error.localizedDescription)"
        }
    }

    private var webPage: String {
        """
        <!DOCTYPE html>
        <html lang="ja">
        <head>
        <meta charset="UTF-8">
        <meta name="viewport"
              content="width=device-width, initial-scale=1">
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
            padding: 25px;
        }

        .player {
            max-width: 420px;
            margin: auto;
        }

        .artwork {
            aspect-ratio: 1;
            background: linear-gradient(145deg,
                        #fa2d48, #59152b);
            border-radius: 20px;
            display: flex;
            align-items: center;
            justify-content: center;
            font-size: 100px;
            margin: 25px 0;
        }

        h1 {
            font-size: 23px;
        }

        #title {
            font-size: 25px;
            font-weight: bold;
        }

        #artist {
            color: #aaa;
            margin-top: 5px;
        }

        input[type=range] {
            width: 100%;
            accent-color: #fa2d48;
        }

        .time {
            display: flex;
            justify-content: space-between;
            color: #aaa;
            font-size: 13px;
        }

        .controls {
            display: flex;
            justify-content: space-around;
            align-items: center;
            margin: 25px 0;
        }

        button {
            background: transparent;
            color: white;
            border: none;
            font-size: 30px;
            padding: 12px;
            cursor: pointer;
        }

        #playButton {
            font-size: 45px;
        }

        .active {
            color: #fa2d48;
        }

        .options {
            display: flex;
            justify-content: space-around;
        }

        .options button {
            font-size: 16px;
            background: #252525;
            border-radius: 12px;
        }

        footer {
            text-align: center;
            color: #666;
            margin-top: 35px;
            font-size: 12px;
        }
        </style>
        </head>

        <body>
        <div class="player">

        <h1>MusicRemote</h1>

        <div class="artwork">♫</div>

        <div id="title">読み込み中...</div>
        <div id="artist"></div>

        <br>

        <input id="seek" type="range"
               min="0" max="100" value="0" step="1">

        <div class="time">
            <span id="position">0:00</span>
            <span id="duration">0:00</span>
        </div>

        <div class="controls">
            <button onclick="send('previous')">⏮</button>
            <button id="playButton"
                    onclick="togglePlay()">▶</button>
            <button onclick="send('next')">⏭</button>
        </div>

        <div class="options">
            <button id="shuffle"
                    onclick="send('shuffle')">
                シャッフル
            </button>

            <button id="repeat"
                    onclick="send('repeat')">
                リピート
            </button>
        </div>

        <footer>MusicRemote v0.3</footer>

        </div>

        <script>
        let playing = false;
        let dragging = false;

        const seek = document.getElementById('seek');

        function formatTime(seconds) {
            seconds = Math.max(0, Math.floor(seconds || 0));
            const m = Math.floor(seconds / 60);
            const s = seconds % 60;
            return m + ':' + String(s).padStart(2, '0');
        }

        async function send(command) {
            try {
                await fetch('/' + command, {
                    method: 'POST'
                });
                setTimeout(update, 300);
            } catch(e) {
                console.log(e);
            }
        }

        function togglePlay() {
            send(playing ? 'pause' : 'play');
        }

        seek.addEventListener('input', () => {
            dragging = true;
            document.getElementById('position').textContent =
                formatTime(Number(seek.value));
        });

        seek.addEventListener('change', async () => {
            await send('seek/' + seek.value);
            dragging = false;
        });

        async function update() {
            try {
                const response = await fetch('/status', {
                    cache: 'no-store'
                });

                const s = await response.json();

                playing = s.playing;

                document.getElementById('title').textContent =
                    s.title;

                document.getElementById('artist').textContent =
                    s.artist;

                document.getElementById('playButton').textContent =
                    playing ? '⏸' : '▶';

                if (!dragging) {
                    seek.max = Math.max(1, s.duration);
                    seek.value = s.position;

                    document.getElementById('position').textContent =
                        formatTime(s.position);
                }

                document.getElementById('duration').textContent =
                    formatTime(s.duration);

                document.getElementById('shuffle')
                    .classList.toggle('active', s.shuffle);

                const repeat = document.getElementById('repeat');

                repeat.classList.toggle(
                    'active', s.repeat === 2 || s.repeat === 3
                );

                repeat.textContent =
                    s.repeat === 2 ? 'リピート：1曲' :
                    s.repeat === 3 ? 'リピート：全曲' :
                    'リピート：OFF';

            } catch(e) {
                console.log(e);
            }
        }

        setInterval(update, 1000);
        update();
        </script>

        </body>
        </html>
        """
    }
}
