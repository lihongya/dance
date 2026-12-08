import AVFoundation
import Photos

struct ImportedVideo {
    let fileName: String
    let duration: Double
    let size: Int64
}

enum ImportError: LocalizedError {
    case assetNotFound
    case exportSessionUnavailable
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .assetNotFound:
            return "相册里找不到这段视频"
        case .exportSessionUnavailable:
            return "无法读取该视频，可能 iCloud 还没下载完"
        case .exportFailed(let message):
            return "视频压缩失败：\(message)"
        }
    }
}

enum PhotoLibraryAccess {
    static func ensureAuthorized() async -> Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let result = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            return result == .authorized || result == .limited
        default:
            return false
        }
    }
}

/// 相册视频 -> HEVC 压缩版，直接落到 App 沙盒。
/// 优先 HEVC 1080p，设备不支持时回退 H.264 1080p。
@MainActor
final class CourseImporter {
    static let shared = CourseImporter()

    private let presets = [AVAssetExportPresetHEVC1920x1080, AVAssetExportPreset1920x1080]

    func importVideo(identifier: String,
                     progress: @escaping @MainActor (Double) -> Void) async throws -> ImportedVideo {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
            throw ImportError.assetNotFound
        }

        let fileName = ClipFileStore.newVideoFileName()
        let destination = ClipFileStore.url(for: fileName)

        var lastError: Error?
        for preset in presets {
            do {
                let session = try await makeExportSession(for: asset, preset: preset)
                try await run(session, to: destination, progress: progress)
                return ImportedVideo(fileName: fileName,
                                     duration: asset.duration,
                                     size: ClipFileStore.fileSize(of: fileName))
            } catch {
                lastError = error
                try? FileManager.default.removeItem(at: destination)
            }
        }
        throw lastError ?? ImportError.exportSessionUnavailable
    }

    private func makeExportSession(for asset: PHAsset, preset: String) async throws -> AVAssetExportSession {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true   // iCloud 优化存储需要先下载
        options.deliveryMode = .highQualityFormat
        options.version = .current

        return try await withCheckedThrowingContinuation { continuation in
            _ = PHImageManager.default().requestExportSession(
                forVideo: asset,
                options: options,
                exportPreset: preset
            ) { session, _ in
                if let session {
                    continuation.resume(returning: session)
                } else {
                    continuation.resume(throwing: ImportError.exportSessionUnavailable)
                }
            }
        }
    }

    private func run(_ session: AVAssetExportSession,
                     to destination: URL,
                     progress: @escaping @MainActor (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: destination)

        guard let fileType = session.supportedFileTypes.contains(.mov)
                ? AVFileType.mov
                : session.supportedFileTypes.first else {
            throw ImportError.exportFailed("没有可用的输出格式")
        }

        session.outputURL = destination
        session.outputFileType = fileType
        session.shouldOptimizeForNetworkUse = true

        let poller = Task {
            while !Task.isCancelled {
                progress(Double(session.progress))
                if session.status != .exporting && session.status != .waiting {
                    break
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        defer { poller.cancel() }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            session.exportAsynchronously {
                switch session.status {
                case .completed:
                    continuation.resume()
                case .failed, .cancelled:
                    continuation.resume(throwing: ImportError.exportFailed(session.error?.localizedDescription ?? "未知错误"))
                default:
                    continuation.resume(throwing: ImportError.exportFailed("导出被中断"))
                }
            }
        }
        progress(1)
    }
}
