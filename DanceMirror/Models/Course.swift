import Foundation
import SwiftData

/// M1：一节课 = 一段从相册导入的压缩视频。
/// M2 起再挂 Section（舞段）、骨架数据与评分。
@Model
final class Course {
    var title: String
    var createdAt: Date
    var style: String
    var teacher: String
    var videoFileName: String
    var duration: Double
    var fileSize: Int64
    var originalDeleted: Bool
    /// 骨架数据文件名；为 nil 表示还没提取过
    var poseFileName: String?
    /// 老师示范视频
    var referenceVideoFileName: String?
    var referencePoseFileName: String?
    /// 评分结果
    var analysisFileName: String?

    init(title: String,
         createdAt: Date = .now,
         style: String = "",
         teacher: String = "",
         videoFileName: String,
         duration: Double,
         fileSize: Int64,
         originalDeleted: Bool = false,
         poseFileName: String? = nil,
         referenceVideoFileName: String? = nil,
         referencePoseFileName: String? = nil,
         analysisFileName: String? = nil) {
        self.title = title
        self.createdAt = createdAt
        self.style = style
        self.teacher = teacher
        self.videoFileName = videoFileName
        self.duration = duration
        self.fileSize = fileSize
        self.originalDeleted = originalDeleted
        self.poseFileName = poseFileName
        self.referenceVideoFileName = referenceVideoFileName
        self.referencePoseFileName = referencePoseFileName
        self.analysisFileName = analysisFileName
    }

    var referenceVideoURL: URL? {
        referenceVideoFileName.map { ClipFileStore.url(for: $0) }
    }

    var poseFileURL: URL? {
        poseFileName.map { PoseStore.url(forFileName: $0) }
    }

    var videoURL: URL {
        ClipFileStore.url(for: videoFileName)
    }

    var durationText: String {
        let total = Int(duration.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var sizeText: String {
        ClipFileStore.formatted(fileSize)
    }

    static func defaultTitle(for date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 舞蹈课"
        return formatter.string(from: date)
    }
}
