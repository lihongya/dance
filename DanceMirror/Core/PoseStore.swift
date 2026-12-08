import Foundation

/// 骨架数据存成二进制 plist，体积远小于 JSON，读取也快。
enum PoseStore {
    static func url(forFileName fileName: String) -> URL {
        ClipFileStore.directory.appendingPathComponent(fileName)
    }

    static func save(_ track: PoseTrack, fileName: String) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(track)
        try data.write(to: url(forFileName: fileName), options: .atomic)
    }

    static func loadPose(fileName: String) throws -> PoseTrack {
        let data = try Data(contentsOf: url(forFileName: fileName))
        return try PropertyListDecoder().decode(PoseTrack.self, from: data)
    }

    static func save(_ result: AnalysisResult, fileName: String) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(result)
        try data.write(to: url(forFileName: fileName), options: .atomic)
    }

    static func loadAnalysis(fileName: String) throws -> AnalysisResult {
        let data = try Data(contentsOf: url(forFileName: fileName))
        return try PropertyListDecoder().decode(AnalysisResult.self, from: data)
    }

    static func delete(fileName: String) {
        try? FileManager.default.removeItem(at: url(forFileName: fileName))
    }

    static func size(fileName: String) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url(forFileName: fileName).path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }
}
