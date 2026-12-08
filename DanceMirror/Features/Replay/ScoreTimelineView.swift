import SwiftUI

/// 分段分数条：每段一个色块，颜色越绿越好，点一下看具体偏差。
struct ScoreTimelineView: View {
    let analysis: AnalysisResult
    var onSeek: ((Double) -> Void)?

    @State private var selectedIndex: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(analysis.sections) { section in
                        segment(section, totalWidth: geo.size.width)
                    }
                }
            }
            .frame(height: 46)

            if let section = selectedSection {
                VStack(alignment: .leading, spacing: 4) {
                    Text("第 \(section.index + 1) 段 · \(timeText(section.myStart))–\(timeText(section.myEnd)) · \(Int(section.score)) 分")
                        .font(.footnote.weight(.medium))
                    if section.weakJoints.isEmpty {
                        Text("这一段没有明显偏差")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("最需要调整：" + section.weakJoints
                            .map { "\($0.name)差 \($0.degrees)°" }
                            .joined(separator: "、"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("点任意一段查看偏差最大的关节")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var selectedSection: DanceSection? {
        guard let selectedIndex else { return nil }
        return analysis.sections.first { $0.index == selectedIndex }
    }

    private var totalDuration: Double {
        max(analysis.sections.reduce(0) { $0 + $1.duration }, 0.1)
    }

    private func segment(_ section: DanceSection, totalWidth: CGFloat) -> some View {
        let gaps = CGFloat(max(analysis.sections.count - 1, 0)) * 2
        let width = max(6, (section.duration / totalDuration) * (totalWidth - gaps))
        let isSelected = selectedIndex == section.index

        return RoundedRectangle(cornerRadius: 5)
            .fill(color(for: section.score))
            .overlay {
                Text("\(Int(section.score))")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .opacity(width > 26 ? 1 : 0)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(Color.primary.opacity(isSelected ? 0.85 : 0), lineWidth: 2)
            }
            .frame(width: width)
            .onTapGesture {
                selectedIndex = section.index
                onSeek?(section.myStart)
            }
    }

    private func color(for score: Double) -> Color {
        let clamped = max(0, min(100, score)) / 100
        return Color(hue: 0.33 * clamped, saturation: 0.62, brightness: 0.82)
    }

    private func timeText(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
