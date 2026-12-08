import Foundation

/// 一个舞段的对比结果。时间单位都是秒。
struct DanceSection: Codable, Identifiable {
    var index: Int
    var myStart: Double
    var myEnd: Double
    var refStart: Double
    var refEnd: Double
    var score: Double
    var weakJoints: [WeakJoint]

    var id: Int { index }
    var duration: Double { max(0, myEnd - myStart) }
}

struct WeakJoint: Codable, Identifiable {
    var name: String
    /// 归一化角度差（0 表示完全一致）
    var error: Double

    var id: String { name }
    var degrees: Int { Int((error * 180).rounded()) }
}

struct AnalysisResult: Codable {
    var generatedAt: Date
    var overallScore: Double
    var sections: [DanceSection]
}
