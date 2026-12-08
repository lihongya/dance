import Photos

/// 导入完成后按用户确认删除相册原片，系统会弹一次确认框。
enum PhotoLibraryCleaner {
    @discardableResult
    static func deleteAssets(withIdentifiers identifiers: [String]) async throws -> Int {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        var assets: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        guard !assets.isEmpty else { return 0 }

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets as NSArray)
        }
        return assets.count
    }
}
