import SwiftUI
import AVFoundation
import UIKit

/// 播放本地视频并在画面上叠加骨架。
/// 用 AVPlayerLayer 而不是 VideoPlayer，才能自己算视频在容器里的实际显示区域。
struct PoseOverlayPlayer: View {
    let player: AVPlayer
    let track: PoseTrack

    @State private var videoSize: CGSize = .zero

    var body: some View {
        GeometryReader { _ in
            ZStack {
                PlayerLayerView(player: player)

                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { _ in
                    Canvas { context, size in
                        let rect = self.fittedRect(in: size)
                        let time = self.player.currentTime().seconds
                        guard time.isFinite, let index = self.track.frameIndex(at: time) else { return }

                        var bones = Path()
                        for (a, b) in PoseJoint.connections {
                            guard let pa = self.track.point(a, atFrame: index),
                                  let pb = self.track.point(b, atFrame: index) else { continue }
                            bones.move(to: self.map(pa, in: rect))
                            bones.addLine(to: self.map(pb, in: rect))
                        }
                        context.stroke(bones,
                                       with: .color(Color.green.opacity(0.95)),
                                       style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

                        for joint in PoseJoint.allCases {
                            guard let point = self.track.point(joint, atFrame: index) else { continue }
                            let center = self.map(point, in: rect)
                            let dot = Path(ellipseIn: CGRect(x: center.x - 2.5,
                                                             y: center.y - 2.5,
                                                             width: 5,
                                                             height: 5))
                            context.fill(dot, with: .color(.white))
                        }
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .task {
            await loadVideoSize()
        }
    }

    // MARK: - 绘制

    /// Vision 坐标原点在左下，视图原点在左上，这里翻 y。
    private func map(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + point.x * rect.width,
                y: rect.minY + (1 - point.y) * rect.height)
    }

    /// aspectFit 之后视频真正占据的区域
    private func fittedRect(in size: CGSize) -> CGRect {
        guard videoSize.width > 1, videoSize.height > 1 else {
            return CGRect(origin: .zero, size: size)
        }
        let scale = min(size.width / videoSize.width, size.height / videoSize.height)
        let width = videoSize.width * scale
        let height = videoSize.height * scale
        return CGRect(x: (size.width - width) / 2,
                      y: (size.height - height) / 2,
                      width: width,
                      height: height)
    }

    @MainActor
    private func loadVideoSize() async {
        guard let asset = player.currentItem?.asset else { return }
        guard let tracks = try? await asset.loadTracks(withMediaType: .video),
              let videoTrack = tracks.first else { return }
        let natural = (try? await videoTrack.load(.naturalSize)) ?? .zero
        let transform = (try? await videoTrack.load(.preferredTransform)) ?? .identity

        let rotated = CGSize(
            width: abs(natural.width * transform.a + natural.height * transform.c),
            height: abs(natural.width * transform.b + natural.height * transform.d)
        )
        videoSize = rotated.width > 0 ? rotated : natural
    }
}

final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.playerLayer.player = player
    }
}
