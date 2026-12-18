import Foundation

struct VolumeSpace: Sendable {
    let free: Int
    let total: Int

    static func read(_ url: URL) async -> Self? {
        guard let attrs = try? FileManager.default.attributesOfFileSystem(forPath: url.path),
              let total = attrs[.systemSize] as? NSNumber,
              let free = attrs[.systemFreeSize] as? NSNumber, total.intValue > 0 else { return nil }
        return Self(free: free.intValue, total: total.intValue)
    }
}

struct Usage: Identifiable, Sendable {
    let id: URL
    var browsable: Bool
    var bytes = 0
    var partial = false
}

struct StorageReport: Sendable {
    var items: [Usage] = []
    var skipped = 0
    var visited = 0

    // Read allocated blocks only. Never follow links or cross onto another volume.
    static func scan(_ directory: URL, progress: @MainActor @Sendable (Int, String) -> Void) async throws -> Self {
        try Task.checkCancellation()
        let fm = FileManager.default
        let root = directory.resolvingSymlinksInPath()
        var base = stat()
        guard lstat(root.path, &base) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let children = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isPackageKey])
        var report = Self()
        var nextUpdate = ContinuousClock.now
        for child in children {
            var stack = [child]
            var item = Usage(id: child, browsable: false)
            var links = Set<ino_t>()
            while let url = stack.popLast() {
                try Task.checkCancellation()
                report.visited += 1
                if ContinuousClock.now >= nextUpdate {
                    await progress(report.visited, child.lastPathComponent)
                    nextUpdate = ContinuousClock.now + .milliseconds(150)
                }
                var info = stat()
                guard lstat(url.path, &info) == 0, info.st_dev == base.st_dev else {
                    report.skipped += 1
                    item.partial = true
                    continue
                }
                let folder = info.st_mode & S_IFMT == S_IFDIR
                if folder && url == child {
                    item.browsable = (try? child.resourceValues(forKeys: [.isPackageKey]).isPackage) != true
                }
                if !folder && info.st_nlink > 1 && !links.insert(info.st_ino).inserted { continue }
                item.bytes += Int(info.st_blocks) * 512
                if folder {
                    do {
                        let files = try autoreleasepool {
                            try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [])
                        }
                        stack.append(contentsOf: files)
                    } catch {
                        item.partial = true
                        report.skipped += 1
                    }
                }
            }
            report.items.append(item)
        }
        try Task.checkCancellation()
        report.items.sort {
            if $0.bytes != $1.bytes { return $0.bytes > $1.bytes }
            return $0.id.lastPathComponent.localizedStandardCompare($1.id.lastPathComponent) == .orderedAscending
        }
        return report
    }
}
