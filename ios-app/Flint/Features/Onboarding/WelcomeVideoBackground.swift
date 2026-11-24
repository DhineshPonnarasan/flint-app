import AVFoundation
import SwiftUI

/// Full-screen looping Welcome background. The processed asset is already
/// crossfaded at its boundary; AVPlayerLooper repeats it without a restart cut.
struct WelcomeVideoBackground: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { PlayerView(frame: .zero) }
    func updateUIView(_ uiView: UIView, context: Context) {}

    final class PlayerView: UIView {
        private var playerLayer: AVPlayerLayer?
        private var queuePlayer: AVQueuePlayer?
        private var looper: AVPlayerLooper?

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .black
            isUserInteractionEnabled = false
            guard let url = Bundle.main.url(forResource: "golden_hour_loop", withExtension: "mp4") else {
                return
            }
            let item = AVPlayerItem(url: url)
            let player = AVQueuePlayer(playerItem: item)
            player.isMuted = true
            looper = AVPlayerLooper(player: player, templateItem: item)
            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspectFill
            layer.frame = bounds
            self.layer.addSublayer(layer)
            playerLayer = layer
            queuePlayer = player
            player.play()
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

        override func layoutSubviews() {
            super.layoutSubviews()
            playerLayer?.frame = bounds
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            if newWindow == nil { queuePlayer?.pause() } else { queuePlayer?.play() }
        }

        deinit {
            queuePlayer?.pause()
            looper = nil
            queuePlayer = nil
        }
    }
}
