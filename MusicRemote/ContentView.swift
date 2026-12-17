import SwiftUI
import MediaPlayer
import Swifter

struct ContentView: View {
    let player = MPMusicPlayerController.systemMusicPlayer

    @State private var server = HttpServer()
    @State private var status = "停止中"

    var body: some View {
        VStack(spacing: 25) {
            Image(systemName: "music.note.house")
                .font(.system(size: 70))

            Text("MusicRemote")
                .font(.largeTitle)
                .bold()

            Text(status)
                .foregroundColor(.green)

            Button("サーバー起動") {
                startServer()
            }
            .buttonStyle(.borderedProminent)

            Button("サーバー停止") {
                server.stop()
                status = "停止中"
                UIApplication.shared.isIdleTimerDisabled = false
            }

            Text("Port: 8080")
                .foregroundColor(.gray)

            Text("MusicRemote v0.2")
                .font(.caption)
        }
        .padding()
    }

    func startServer() {
        guard !server.operating else { return }

        server["/"] = { _ in
            return .ok(.html("""
            <!DOCTYPE html>
            <html lang="ja">
            <head>
                <meta charset="UTF-8">
                <meta name="viewport"
                      content="width=device-width, initial-scale=1">
                <title>MusicRemote</title>
                <style>
                    body {
                        background: #121212;
                        color: white;
                        font-family: sans-serif;
                        text-align: center;
                        padding: 30px;
                    }
                    button {
                        background: #fa2d48;
                        color: white;
                        border: none;
                        border-radius: 15px;
                        padding: 20px;
                        margin: 8px;
                        font-size: 22px;
                    }
                </style>
            </head>
            <body>
                <h1>MusicRemote</h1>
                <p>Apple Music Remote Controller</p>

                <button onclick="send('previous')">⏮</button>
                <button onclick="send('play')">▶</button>
                <button onclick="send('pause')">⏸</button>
                <button onclick="send('next')">⏭</button>

                <script>
                    function send(command) {
                        fetch('/' + command, {method: 'POST'});
                    }
                </script>
            </body>
            </html>
            """))
        }

        server.POST["/play"] = { _ in
            DispatchQueue.main.async {
                player.play()
            }
            return .ok(.text("OK"))
        }

        server.POST["/pause"] = { _ in
            DispatchQueue.main.async {
                player.pause()
            }
            return .ok(.text("OK"))
        }

        server.POST["/next"] = { _ in
            DispatchQueue.main.async {
                player.skipToNextItem()
            }
            return .ok(.text("OK"))
        }

        server.POST["/previous"] = { _ in
            DispatchQueue.main.async {
                player.skipToPreviousItem()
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
}
