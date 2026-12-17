import SwiftUI
import MediaPlayer

struct ContentView: View {
    let player = MPMusicPlayerController.systemMusicPlayer

    var body: some View {
        VStack(spacing: 25) {
            Image(systemName: "music.note.house")
                .font(.system(size: 70))

            Text("MusicRemote")
                .font(.largeTitle)
                .bold()

            Text("Apple Music Controller")
                .foregroundColor(.secondary)

            HStack(spacing: 35) {
                Button {
                    player.skipToPreviousItem()
                } label: {
                    Image(systemName: "backward.fill")
                }

                Button {
                    player.play()
                } label: {
                    Image(systemName: "play.fill")
                }

                Button {
                    player.pause()
                } label: {
                    Image(systemName: "pause.fill")
                }

                Button {
                    player.skipToNextItem()
                } label: {
                    Image(systemName: "forward.fill")
                }
            }
            .font(.system(size: 30))

            Text("MusicRemote v0.1")
                .font(.caption)
                .foregroundColor(.gray)
        }
        .padding()
    }
}
