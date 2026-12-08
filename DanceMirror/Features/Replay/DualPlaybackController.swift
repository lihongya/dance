import Foundation
import AVFoundation
import Observation

/// 双画面播放控制器：我的视频当主时间轴，老师画面按对齐关系跟随。
@MainActor
@Observable
final class DualPlaybackController {
    let myPlayer = AVPlayer()
    let refPlayer = AVPlayer()

    var isPlaying = false
    var currentTime: Double = 0
    var duration: Double = 0
    var alignment: TimeAlignment?

    private var tickingTask: Task<Void, Never>?

    func load(myURL: URL, refURL: URL?) {
        pause()
        myPlayer.replaceCurrentItem(with: AVPlayerItem(url: myURL))
        if let refURL {
            refPlayer.replaceCurrentItem(with: AVPlayerItem(url: refURL))
        } else {
            refPlayer.replaceCurrentItem(with: nil)
        }
        myPlayer.actionAtItemEnd = .pause
        refPlayer.actionAtItemEnd = .pause
        currentTime = 0
        duration = 0
        loadDuration()
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    func play() {
        isPlaying = true
        myPlayer.play()

        if let alignment {
            let time = myPlayer.currentTime().seconds
            refPlayer.seek(to: cmTime(alignment.refTime(forMy: time)),
                           toleranceBefore: .zero,
                           toleranceAfter: .zero)
            refPlayer.rate = Float(clampedRate(alignment.rate(forMy: time)))
        }

        startTicking()
    }

    func pause() {
        isPlaying = false
        myPlayer.pause()
        refPlayer.pause()
        tickingTask?.cancel()
        tickingTask = nil
    }

    /// 拖动进度或点分段时调用
    func seek(to time: Double) {
        currentTime = time
        myPlayer.seek(to: cmTime(time), toleranceBefore: .zero, toleranceAfter: .zero)
        if let alignment {
            refPlayer.seek(to: cmTime(alignment.refTime(forMy: time)),
                           toleranceBefore: .zero,
                           toleranceAfter: .zero)
        }
    }

    // MARK: - 内部

    private func startTicking() {
        tickingTask?.cancel()
        tickingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    private func tick() {
        let time = myPlayer.currentTime().seconds
        guard time.isFinite else { return }
        currentTime = time

        guard isPlaying, let alignment else { return }

        if duration > 0, time >= duration - 0.1 {
            pause()
            return
        }

        let target = alignment.refTime(forMy: time)
        let actual = refPlayer.currentTime().seconds
        if abs(actual - target) > 0.35 {
            refPlayer.seek(to: cmTime(target), toleranceBefore: .zero, toleranceAfter: .zero)
        }

        // 老师视频播完后，如果还没到段尾，重新拉起来继续跟
        if refPlayer.timeControlStatus != .playing {
            refPlayer.rate = Float(clampedRate(alignment.rate(forMy: time)))
        }
    }

    private func loadDuration() {
        Task {
            guard let asset = myPlayer.currentItem?.asset else { return }
            guard let value = try? await asset.load(.duration) else { return }
            let seconds = CMTimeGetSeconds(value)
            if seconds.isFinite, seconds > 0 {
                duration = seconds
            }
        }
    }

    /// 速率限制在 0.25x–4x，超出范围播放就会变成噪音，不如老老实实跟漂移
    private func clampedRate(_ rate: Double) -> Double {
        guard rate.isFinite, rate > 0 else { return 1 }
        return min(max(rate, 0.25), 4)
    }

    private func cmTime(_ seconds: Double) -> CMTime {
        CMTime(seconds: max(0, seconds), preferredTimescale: 600)
    }
}
