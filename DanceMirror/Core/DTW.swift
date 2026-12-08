import Foundation

/// 带带宽限制的 DTW，用来把两条动作序列在时间轴上对齐。
/// 序列在这里都是等长重采样过的，所以 O(n×m) 完全可接受。
enum DTW {
    struct Result {
        /// 每步平均代价（0 表示完全一致）
        var cost: Double
        /// 对齐路径，元素是 (我的下标, 参考下标)
        var path: [(Int, Int)]
    }

    /// 两帧特征的距离。两边都缺失的维度不计入，避免因为遮挡被误判为错误。
    static func distance(_ a: [Float], _ b: [Float]) -> Float {
        var sum: Float = 0
        var used = 0
        for i in 0..<min(a.count, b.count) {
            let x = a[i]
            let y = b[i]
            if x.isNaN || y.isNaN { continue }
            sum += abs(x - y)
            used += 1
        }
        return used > 0 ? sum / Float(used) : 0
    }

    static func align(_ seqA: [[Float]], _ seqB: [[Float]], bandRatio: Double = 0.3) -> Result {
        let n = seqA.count
        let m = seqB.count
        guard n > 0, m > 0 else { return Result(cost: 0, path: []) }

        let inf = Double.greatestFiniteMagnitude
        let band = max(1, Int(Double(max(n, m)) * bandRatio))

        var cost = [[Double]](repeating: [Double](repeating: inf, count: m), count: n)
        var back = [[Int8]](repeating: [Int8](repeating: -1, count: m), count: n)

        for i in 0..<n {
            let low = max(0, i - band)
            let high = min(m - 1, i + band)
            if low > high { continue }
            for j in low...high {
                let d = Double(distance(seqA[i], seqB[j]))
                if i == 0 && j == 0 {
                    cost[i][j] = d
                    continue
                }

                var best = inf
                var direction: Int8 = -1
                if i > 0, j > 0, cost[i - 1][j - 1] < best {
                    best = cost[i - 1][j - 1]
                    direction = 0
                }
                if i > 0, cost[i - 1][j] < best {
                    best = cost[i - 1][j]
                    direction = 1
                }
                if j > 0, cost[i][j - 1] < best {
                    best = cost[i][j - 1]
                    direction = 2
                }
                if direction >= 0 {
                    cost[i][j] = best + d
                    back[i][j] = direction
                }
            }
        }

        guard cost[n - 1][m - 1] < inf else { return Result(cost: 1, path: []) }

        var path: [(Int, Int)] = []
        var i = n - 1
        var j = m - 1
        while true {
            path.append((i, j))
            if i == 0 && j == 0 { break }
            switch back[i][j] {
            case 0:
                i -= 1
                j -= 1
            case 1:
                i -= 1
            case 2:
                j -= 1
            default:
                i = 0
                j = 0
            }
        }
        path.reverse()

        let normalized = cost[n - 1][m - 1] / Double(n + m)
        return Result(cost: normalized, path: path)
    }
}
