import Foundation

/// 把「我的时间」映射到「老师的时间」。
/// 锚点直接取自评分结果里的每个舞段，段内线性插值。
struct TimeAlignment {
    private let anchors: [(my: Double, ref: Double)]

    init?(sections: [DanceSection]) {
        guard !sections.isEmpty else { return nil }

        var points: [(my: Double, ref: Double)] = []
        for section in sections {
            points.append((section.myStart, section.refStart))
            points.append((section.myEnd, section.refEnd))
        }
        points.sort { $0.my < $1.my }

        // 去重并丢弃倒退的锚点，保证单调递增
        var cleaned: [(my: Double, ref: Double)] = []
        for point in points {
            if let last = cleaned.last {
                if point.my - last.my < 0.02 { continue }
                if point.ref < last.ref { continue }
            }
            cleaned.append(point)
        }

        guard cleaned.count >= 2 else { return nil }
        anchors = cleaned
    }

    func refTime(forMy time: Double) -> Double {
        guard let first = anchors.first, let last = anchors.last else { return 0 }
        if time <= first.my { return first.ref }
        if time >= last.my { return last.ref }

        for index in 0..<(anchors.count - 1) {
            let start = anchors[index]
            let end = anchors[index + 1]
            guard time >= start.my, time <= end.my else { continue }
            let span = end.my - start.my
            guard span > 0.001 else { return start.ref }
            let ratio = (time - start.my) / span
            return start.ref + (end.ref - start.ref) * ratio
        }
        return last.ref
    }

    /// 该时间点两侧视频时长的比例，用来给老师画面设置播放速率。
    func rate(forMy time: Double) -> Double {
        for index in 0..<(anchors.count - 1) {
            let start = anchors[index]
            let end = anchors[index + 1]
            guard time >= start.my, time <= end.my else { continue }
            let span = end.my - start.my
            guard span > 0.001 else { return 1 }
            return (end.ref - start.ref) / span
        }
        return 1
    }
}
