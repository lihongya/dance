import Foundation
import AVFoundation
import Vision
import ImageIO

enum PoseError: LocalizedError {
    case noVideoTrack
    case readerFailed(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .noVideoTrack:
            return "视频里没有可用的画面轨道"
        case .readerFailed(let message):
            return "读取视频失败：\(message)"
        case .empty:
            return "整段视频都没识别到人体，请确认全身入镜"
        }
    }
}

/// 线程安全的进度盒子：后台线程写，主线程读。
final class ProgressBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Double = 0

    func set(_ newValue: Double) {
        lock.lock()
        value = newValue
        lock.unlock()
    }

    var current: Double {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// 离线批量提骨架。故意不绑定 Actor，调用方用 Task.detached 跑。
enum PoseExtractor {
    static func extract(url: URL,
                        targetFPS: Double = 10,
                        progress: @escaping (Double) -> Void) throws -> PoseTrack {
        let asset = AVURLAsset(url: url)
        guard let videoTrack = asset.tracks(withMediaType: .video).first else {
            throw PoseError.noVideoTrack
        }

        let duration = CMTimeGetSeconds(asset.duration)
        guard duration > 0 else { throw PoseError.empty }

        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw PoseError.readerFailed(error.localizedDescription)
        }

        let settings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        let output = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw PoseError.readerFailed("无法添加轨道输出") }
        reader.add(output)
        reader.startReading()

        let orientation = exifOrientation(from: videoTrack.preferredTransform)
        let interval = 1.0 / max(targetFPS, 1)
        let request = VNDetectHumanBodyPoseRequest()

        var times: [Float] = []
        var coords: [Float] = []
        var confidence: [Float] = []
        var nextSampleTime = 0.0
        var lastReported = -1.0

        while reader.status == .reading, let sample = output.copyNextSampleBuffer() {
            let time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
            if time + 0.0001 < nextSampleTime { continue }
            nextSampleTime = time + interval

            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sample) else { continue }

            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer,
                                                orientation: orientation,
                                                options: [:])
            try? handler.perform([request])

            var frameCoords = [Float](repeating: 0, count: PoseJoint.count * 2)
            var frameConfidence = [Float](repeating: 0, count: PoseJoint.count)

            if let observation = request.results?.first,
               let recognized = try? observation.recognizedPoints(.all) {
                for joint in PoseJoint.allCases {
                    guard let name = visionName(for: joint),
                          let point = recognized[name],
                          point.confidence > 0.25 else { continue }
                    frameCoords[joint.rawValue * 2] = Float(point.location.x)
                    frameCoords[joint.rawValue * 2 + 1] = Float(point.location.y)
                    frameConfidence[joint.rawValue] = point.confidence
                }
            }

            times.append(Float(time))
            coords.append(contentsOf: frameCoords)
            confidence.append(contentsOf: frameConfidence)

            let ratio = min(1, time / duration)
            if ratio - lastReported >= 0.01 {
                lastReported = ratio
                progress(ratio)
            }
        }

        if reader.status == .failed {
            throw PoseError.readerFailed(reader.error?.localizedDescription ?? "未知错误")
        }
        guard !times.isEmpty else { throw PoseError.empty }

        progress(1)
        return PoseTrack(fps: targetFPS,
                         frameCount: times.count,
                         times: times,
                         coords: coords,
                         confidence: confidence)
    }

    // MARK: - Helpers

    private static func visionName(for joint: PoseJoint) -> VNHumanBodyPoseObservation.JointName? {
        switch joint {
        case .nose: return .nose
        case .neck: return .neck
        case .root: return .root
        case .leftShoulder: return .leftShoulder
        case .rightShoulder: return .rightShoulder
        case .leftElbow: return .leftElbow
        case .rightElbow: return .rightElbow
        case .leftWrist: return .leftWrist
        case .rightWrist: return .rightWrist
        case .leftHip: return .leftHip
        case .rightHip: return .rightHip
        case .leftKnee: return .leftKnee
        case .rightKnee: return .rightKnee
        case .leftAnkle: return .leftAnkle
        case .rightAnkle: return .rightAnkle
        case .leftEye: return .leftEye
        case .rightEye: return .rightEye
        case .leftEar: return .leftEar
        case .rightEar: return .rightEar
        }
    }

    /// 竖拍视频的旋转信息藏在 preferredTransform 里，读错骨架会整体躺倒。
    private static func exifOrientation(from transform: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (transform.a, transform.b, transform.c, transform.d) {
        case (0, 1, -1, 0): return .right
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        default: return .up
        }
    }
}
