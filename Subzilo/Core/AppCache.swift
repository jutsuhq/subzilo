import Foundation

/// Files the app can recreate: copies of imported clips and rendered exports in tmp, plus the URL cache.
/// The Neural Engine build of the model is left alone, rebuilding it takes minutes; it goes with the model.
enum AppCache {
    static var compiledModels: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.subzilo.app", isDirectory: true)
            .appendingPathComponent("com.apple.e5rt.e5bundlecache", isDirectory: true)
    }

    static func size() -> Int {
        let tmp = FileManager.default.temporaryDirectory
        var total = URLCache.shared.currentDiskUsage
        guard let enumerator = FileManager.default.enumerator(
            at: tmp,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey]
        ) else { return total }
        for case let url as URL in enumerator {
            total += (try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0
        }
        return total
    }

    static func clear() {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        for item in items {
            try? fm.removeItem(at: item)
        }
        URLCache.shared.removeAllCachedResponses()
    }
}
