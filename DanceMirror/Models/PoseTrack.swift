import Foundation
import CoreGraphics

/// Vision 输出的 19 个关节点，顺序固定，索引即存储下标。
enum PoseJoint: Int, CaseIterable {
    case nose = 0
    case neck
    case root
    case leftShoulder
    case rightShoulder
    case leftElbow
    case rightElbow
    case leftWrist
    case rightWrist
    case leftHip
    case rightHip
    case leftKnee
    case rightKnee
    case leftAnkle
    case rightAnkle
    case leftEye
    case rightEye
    case leftEar
    case rightEar

    static var count: Int { allCases.count }

    /// 骨架连线，只用于绘制
    static let connections: [(PoseJoint, PoseJoint)] = [
        (.nose, .neck),
        (.nose, .leftEye), (.leftEye, .leftEar),
        (.nose, .rightEye), (.rightEye, .rightEar),
        (.neck, .leftShoulder), (.neck, .rightShoulder), (.neck, .root),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.root, .leftHip), (.root, .rightHip),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle)
    ]
}

/// 一段视频的骨架时间序列。
/// 用扁平 Float 数组存储，避免逐帧字典带来的体积膨胀。
struct PoseTrack: Codable {
    var fps: Double
    var frameCount: Int
    var times: [Float]        // 每帧时间戳（秒）
    var coords: [Float]       // 帧 × 关节 × [x, y]，Vision 归一化坐标（原点左下）
    var confidence: [Float]   // 帧 × 关节

    func frameIndex(at time: Double) -> Int? {
        guard frameCount > 0, !times.isEmpty else { return nil }
        if time <= Double(times[0]) { return 0 }
        if time >= Double(times[times.count - 1]) { return times.count - 1 }

        var low = 0
        var high = times.count - 1
        while low <= high {
            let mid = (low + high) / 2
            if Double(times[mid]) < time {
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return min(max(low, 0), times.count - 1)
    }

    /// 置信度为 0 表示该帧没有识别到该关节。
    func point(_ joint: PoseJoint, atFrame index: Int) -> CGPoint? {
        guard index >= 0, index < frameCount else { return nil }
        let confIndex = index * PoseJoint.count + joint.rawValue
        guard confIndex < confidence.count, confidence[confIndex] > 0.05 else { return nil }

        let base = confIndex * 2
        guard base + 1 < coords.count else { return nil }
        return CGPoint(x: CGFloat(coords[base]), y: CGFloat(coords[base + 1]))
    }
}
