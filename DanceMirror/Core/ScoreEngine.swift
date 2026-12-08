import Foundation

/// 两段骨架序列的对比评分。
/// 先粗对齐整段时间轴（处理长度不同的情况），再逐段精细比对角度的相似度。
enum ScoreEngine {
    static let coarseCount = 300
    static let fineCount = 120

    /// 代价换算成分数的容差：代价达到该值记 0 分。真实数据跑过后可以再调。
    static let tolerance: Double = 0.30

    static func analyze(my: PoseTrack,
                        reference: PoseTrack,
                        sectionCount: Int = 3) -> AnalysisResult {
        let count = max(1, min(sectionCount, 12))
        guard my.frameCount > 0, reference.frameCount > 0 else {
            return AnalysisResult(generatedAt: .now, overallScore: 0, sections: [])
        }

        // 1. 整段粗对齐，得到一条时间对应关系
        let mySequence = AngleFeature.resample(my, range: nil, count: coarseCount)
        let refSequence = AngleFeature.resample(reference, range: nil, count: coarseCount)
        let coarse = DTW.align(mySequence, refSequence, bandRatio: 0.25)
        let path = coarse.path
        guard path.count >= count else {
            return AnalysisResult(generatedAt: .now, overallScore: 0, sections: [])
        }

        // 2. 沿对齐路径切成若干舞段，逐段精细评分
        var sections: [DanceSection] = []
        for step in 0..<count {
            let low = path.count * step / count
            let high = max(low + 1, path.count * (step + 1) / count)
            let slice = Array(path[low..<min(high, path.count)])
            guard let first = slice.first, let last = slice.last else { continue }

            let myStart = time(my, atResampledIndex: first.0)
            let myEnd = time(my, atResampledIndex: last.0)
            let refStart = time(reference, atResampledIndex: first.1)
            let refEnd = time(reference, atResampledIndex: last.1)

            guard myEnd - myStart > 0.05 else { continue }

            let myFine = AngleFeature.resample(my, range: myStart...myEnd, count: fineCount)
            let refRange = refEnd > refStart ? refStart...refEnd : refStart...(refStart + 0.1)
            let refFine = AngleFeature.resample(reference, range: refRange, count: fineCount)
            guard !myFine.isEmpty, !refFine.isEmpty else { continue }

            let fine = DTW.align(myFine, refFine, bandRatio: 0.3)
            sections.append(DanceSection(index: sections.count,
                                         myStart: myStart,
                                         myEnd: myEnd,
                                         refStart: refStart,
                                         refEnd: refEnd,
                                         score: scoreValue(for: fine.cost),
                                         weakJoints: weakJoints(myFine, refFine, path: fine.path)))
        }

        let overall = sections.isEmpty
            ? 0
            : sections.reduce(0) { $0 + $1.score } / Double(sections.count)
        return AnalysisResult(generatedAt: .now, overallScore: overall, sections: sections)
    }

    static func scoreValue(for cost: Double) -> Double {
        max(0, min(100, 100 * (1 - cost / tolerance)))
    }

    /// 找出这个舞段里偏差最大的几个关节。
    static func weakJoints(_ a: [[Float]], _ b: [[Float]], path: [(Int, Int)]) -> [WeakJoint] {
        guard !path.isEmpty else { return [] }

        var sums = [Double](repeating: 0, count: AngleFeature.dimension)
        var counts = [Int](repeating: 0, count: AngleFeature.dimension)

        for (i, j) in path {
            guard i < a.count, j < b.count else { continue }
            let va = a[i]
            let vb = b[j]
            for k in 0..<AngleFeature.dimension {
                if va[k].isNaN || vb[k].isNaN { continue }
                sums[k] += Double(abs(va[k] - vb[k]))
                counts[k] += 1
            }
        }

        var result: [WeakJoint] = []
        for k in 0..<AngleFeature.dimension where counts[k] > 0 {
            result.append(WeakJoint(name: AngleFeature.definitions[k].name,
                                    error: sums[k] / Double(counts[k])))
        }
        return Array(result.sorted { $0.error > $1.error }.prefix(3))
    }

    private static func time(_ track: PoseTrack, atResampledIndex index: Int) -> Double {
        let clamped = min(max(index, 0), track.times.count - 1)
        return Double(track.times[clamped])
    }
}
