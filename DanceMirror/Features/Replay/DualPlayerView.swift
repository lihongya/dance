import SwiftUI
import AVFoundation

/// 双画面并排对比：上「我」，下「老师」，共用一个播放进度。
struct DualPlayerView: View {
    let playback: DualPlaybackController
    let myTrack: PoseTrack?
    let refTrack: PoseTrack?
    var hasReference: Bool = true

    var body: some View {
        VStack(spacing: 8) {
            pane(title: "我", player: playback.myPlayer, track: myTrack, height: hasReference ? 152 : 320)
            if hasReference {
                pane(title: "老师", player: playback.refPlayer, track: refTrack, height: 152)
            }
            controls
        }
    }

    // MARK: - 画面

    @ViewBuilder
    private func pane(title: String, player: AVPlayer, track: PoseTrack?, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if let track {
                PoseOverlayPlayer(player: player, track: track)
            } else {
                PlayerLayerView(player: player)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(.black.opacity(0.45), in: Capsule())
                .padding(8)
        }
        .frame(height: height)
    }

    // MARK: - 控制

    private var controls: some View {
        HStack(spacing: 12) {
            Button {
                playback.toggle()
            } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.bordered)

            Slider(
                value: Binding(
                    get: { playback.currentTime },
                    set: { playback.seek(to: $0) }
                ),
                in: 0...max(playback.duration, 1)
            )

            Text(timeText(playback.currentTime))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .trailing)
        }
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
