import Foundation

enum FileOperations {
    static let trash = FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)

    enum Failure: LocalizedError {
        case recursive, stale, invalidTarget, protectedTrash
        var errorDescription: String? {
            switch self {
            case .recursive: "フォルダ自身やその中には貼り付けられません。"
            case .stale: "元の項目が変更されました。もう一度カットしてください。"
            case .invalidTarget: "貼り付け先のフォルダを確認してください。"
            case .protectedTrash: "ゴミ箱自体の移動やゴミ箱内での削除はできません。"
            }
        }
    }

    struct Identity: Equatable, Sendable {
        let device: dev_t
        let inode: ino_t

        init(_ url: URL) throws {
            var info = stat()
            guard lstat(url.path, &info) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
            device = info.st_dev
            inode = info.st_ino
        }
    }

    static func inTrash(_ url: URL) -> Bool {
        let path = url.standardized.path
        return path == trash.path || path.hasPrefix(trash.path + "/")
    }

    @discardableResult
    static func discard(_ source: URL) throws -> URL? {
        guard !inTrash(source) else { throw Failure.protectedTrash }
        var result: NSURL?
        try FileManager.default.trashItem(at: source, resultingItemURL: &result)
        return result as URL?
    }

    static func paste(_ source: URL, into directory: URL, cut: Identity? = nil) throws -> URL {
        let fm = FileManager.default
        guard source.isFileURL, directory.isFileURL, source.path != "/",
              try directory.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw Failure.invalidTarget
        }
        let id = try Identity(source)
        if let cut, id != cut { throw Failure.stale }
        let folder = try source.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        let target = directory.resolvingSymlinksInPath()
        if folder {
            let relation = try relationship(of: source, to: target)
            guard relation == .other else { throw Failure.recursive }
        }
        if cut != nil {
            guard source.standardized.path != trash.path else { throw Failure.protectedTrash }
            if try Identity(target) == Identity(source.deletingLastPathComponent().resolvingSymlinksInPath()) {
                return source
            }
        }

        let ext = folder || source.pathExtension.isEmpty ? "" : "." + source.pathExtension
        let stem = source.lastPathComponent.dropLast(ext.count)
        var number = 0
        while true {
            let suffix = number == 0 ? "" : (number == 1 ? " のコピー" : " のコピー \(number)")
            let output = directory.appendingPathComponent(String(stem) + suffix + ext, isDirectory: folder)
            if (try? Identity(output)) != nil {
                number += 1
                continue
            }
            if cut != nil {
                try fm.moveItem(at: source, to: output)
            } else {
                try fm.copyItem(at: source, to: output)
            }
            return output
        }
    }

    private static func relationship(of source: URL, to destination: URL) throws -> FileManager.URLRelationship {
        var relation = FileManager.URLRelationship.other
        try FileManager.default.getRelationship(&relation, ofDirectoryAt: source.resolvingSymlinksInPath(), toItemAt: destination)
        return relation
    }
}
