import Foundation
import SwiftUI
import SwiftData
import PhotosUI
import Observation

@MainActor
@Observable
final class ImportViewModel {
    var isImporting = false
    var currentIndex = 0
    var total = 0
    var currentProgress: Double = 0
    var statusText = ""
    var errorMessage: String?
    /// 本轮导入成功的相册 id，用于“删除原片”
    var importedAssetIDs: [String] = []

    var overallProgress: Double {
        guard total > 0 else { return 0 }
        let finished = Double(max(currentIndex - 1, 0))
        return min(1, (finished + currentProgress) / Double(total))
    }

    func importItems(_ items: [PhotosPickerItem], context: ModelContext) async {
        guard !items.isEmpty else { return }
        guard await PhotoLibraryAccess.ensureAuthorized() else {
            errorMessage = "需要相册权限才能导入视频"
            return
        }

        isImporting = true
        total = items.count
        currentIndex = 0
        importedAssetIDs = []
        defer {
            isImporting = false
            statusText = ""
        }

        for (offset, item) in items.enumerated() {
            currentIndex = offset + 1
            currentProgress = 0

            guard let identifier = item.itemIdentifier else {
                errorMessage = "有一项无法读取，可能来自共享相册"
                continue
            }

            statusText = "正在压缩第 \(offset + 1)/\(items.count) 段"
            do {
                let imported = try await CourseImporter.shared.importVideo(identifier: identifier) { ratio in
                    self.currentProgress = ratio
                }
                let course = Course(
                    title: Course.defaultTitle(),
                    videoFileName: imported.fileName,
                    duration: imported.duration,
                    fileSize: imported.size
                )
                context.insert(course)
                try? context.save()
                importedAssetIDs.append(identifier)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func deleteOriginals() async {
        guard !importedAssetIDs.isEmpty else { return }
        do {
            try await PhotoLibraryCleaner.deleteAssets(withIdentifiers: importedAssetIDs)
        } catch {
            errorMessage = "删除原片失败：\(error.localizedDescription)"
        }
        importedAssetIDs = []
    }
}
