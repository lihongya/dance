import Foundation
import CoreGraphics

/// 把一帧骨架转成 8 维关节夹角。
/// 比坐标差更稳：不受身高、站位、镜头距离影响。
enum AngleFeature {
    struct Definition {
        let a: PoseJoint
        let vertex: PoseJoint
        let c: PoseJoint
        let name: String
    }

    static let definitions: [Definition] = [
        Definition(a: .leftShoulder, vertex: .leftElbow, c: .leftWrist, name: "左肘"),
        Definition(a: .rightShoulder, vertex: .rightElbow, c: .rightWrist, name: "右肘"),
        Definition(a: .leftHip, vertex: .leftShoulder, c: .leftElbow, name: "左肩"),
        Definition(a: .rightHip, vertex: .rightShoulder, c: .rightElbow, name: "右肩"),
        Definition(a: .leftShoulder, vertex: .leftHip, c: .leftKnee, name: "左髋"),
        Definition(a: .rightShoulder, vertex: .rightHip, c: .rightKnee, name: "右髋"),
        Definition(a: .leftHip, vertex: .leftKnee, c: .leftAnkle, name: "左膝"),
        Definition(a: .rightHip, vertex: .rightKnee, c: .rightAnkle, name: "右膝")
    ]

    static var dimension: Int { definitions.count }

    /// 归一化到 0...1 的角度（0 表示完全伸直或完全收拢），缺失为 nan。
    static func vector(_ track: PoseTrack, at index: Int) -> [Float] {
        var result = [Float](repeating: .nan, count: dimension)
        for (offset, def) in definitions.enumerated() {
            guard let a = track.point(def.a, atFrame: index),
                  let vertex = track.point(def.vertex, atFrame: index),
                  let c = track.point(def.c, atFrame: index) else { continue }
            result[offset] = angle(a, vertex, c)
        }
        return result
    }

    /// 把一段时间重采样成固定帧数，便于和长度不同的视频对齐。
    static func resample(_ track: PoseTrack,
                         range: ClosedRange<Double>?,
                         count: Int) -> [[Float]] {
        guard count > 0, track.frameCount > 0 else { return [] }

        let start = range?.lowerBound ?? Double(track.times[0])
        let end = range?.upperBound ?? Double(track.times[track.times.count - 1])
        let span = max(end - start, 0.001)

        var result: [[Float]] = []
        result.reserveCapacity(count)
        for step in 0..<count {
            let ratio = count == 1 ? 0 : Double(step) / Double(count - 1)
            let target = start + span * ratio
            guard let index = track.frameIndex(at: target) else { continue }
            result.append(vector(track, at: index))
        }
        return result
    }

    private static func angle(_ a: CGPoint, _ vertex: CGPoint, _ c: CGPoint) -> Float {
        let v1x = Double(a.x - vertex.x)
        let v1y = Double(a.y - vertex.y)
        let v2x = Double(c.x - vertex.x)
        let v2y = Double(c.y - vertex.y)
        let n1 = (v1x * v1x + v1y * v1y).squareRoot()
        let n2 = (v2x * v2x + v2y * v2y).squareRoot()
        guard n1 > 0.001, n2 > 0.001 else { return .nan }

        let cosine = (v1x * v2x + v1y * v2y) / (n1 * n2)
        let clamped = max(-1, min(1, cosine))
        return Float(acos(clamped) / Double.pi)
    }
}
