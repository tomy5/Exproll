import Foundation

struct Entry: Identifiable, Sendable {
    let url: URL
    let folder: Bool
    let modified: Date?
    let size: Int?

    private static let timestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    var modifiedText: String {
        modified.map { Self.timestamp.string(from: $0) } ?? "—"
    }

    var displaySize: (value: String, unit: String)? {
        guard !folder, let size else { return nil }
        return Self.sizeParts(size)
    }

    static func sizeText(_ bytes: Int) -> String {
        let parts = sizeParts(bytes)
        return parts.value + " " + parts.unit
    }

    private static func sizeParts(_ size: Int) -> (value: String, unit: String) {
        let units = ["B", "KB", "MB", "GB", "TB", "PB", "EB"]
        var value = Double(size)
        var index = 0
        // Keep decimal file sizes and promote values that round to 1000.
        while value >= 999.5 && index < units.count - 1 {
            value /= 1000
            index += 1
        }
        let digits = index == 0 || value >= 100 ? 0 : (value >= 10 ? 1 : 2)
        let format = FloatingPointFormatStyle<Double>.number
            .locale(Locale(identifier: "en_US_POSIX")).precision(.fractionLength(0...digits))
        return (value.formatted(format), units[index])
    }

    var selection: NSRange {
        let stem = folder || url.pathExtension.isEmpty ? name : (name as NSString).deletingPathExtension
        return NSRange(location: 0, length: stem.utf16.count)
    }

    func rename(to newName: String) throws {
        guard !newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              newName != ".", newName != "..", !newName.contains("/"), !newName.utf8.contains(0)
        else { throw RenameError.invalid }
        if newName == name { return }
        let target = url.deletingLastPathComponent().appendingPathComponent(newName, isDirectory: folder)
        // Refuse an existing destination atomically, including dangling symlinks.
        if renamex_np(url.path, target.path, UInt32(RENAME_EXCL)) != 0 {
            let code = errno
            if code == EEXIST { throw RenameError.duplicate }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        }
    }

    enum RenameError: LocalizedError {
        case invalid, duplicate
        var errorDescription: String? {
            switch self {
            case .invalid: "空白だけの名前、.、..、/ を含む名前は使えません。"
            case .duplicate: "同じ名前の項目があります。別の名前を入力してください。"
            }
        }
    }

    var id: URL { url }
    var name: String { url.lastPathComponent }
}

struct EntryOrder: Sendable, Equatable {
    enum Column: String, Sendable {
        case name = "名前"
        case modified = "変更日"
        case size = "サイズ"
    }

    private(set) var column: Column = .name
    private(set) var ascending = true

    mutating func select(_ next: Column) {
        ascending = next == column ? !ascending : next == .name
        column = next
    }

    func precedes(_ a: Entry, _ b: Entry) -> Bool {
        if a.folder != b.folder { return a.folder }
        switch column {
        case .modified where a.modified != b.modified:
            return compare(a.modified, b.modified)
        case .size where !a.folder && a.size != b.size:
            return compare(a.size, b.size)
        default:
            let result = a.name.localizedStandardCompare(b.name)
            return result == (column == .name && !ascending ? .orderedDescending : .orderedAscending)
        }
    }

    private func compare<T: Comparable>(_ a: T?, _ b: T?) -> Bool {
        guard let a, let b else { return a != nil }
        return ascending ? a < b : a > b
    }
}

enum Destination: Sendable {
    case directory(URL, [Entry])
    case file(URL)

    static func parse(_ input: String, from base: URL) -> URL? {
        var path = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if path.count >= 2, let first = path.first, first == path.last, first == "'" || first == "\"" {
            path = String(path.dropFirst().dropLast())
        }
        guard !path.isEmpty else { return nil }
        if path.lowercased().hasPrefix("file:") {
            guard let url = URL(string: path), url.isFileURL,
                  ["", "localhost"].contains(url.host ?? ""), url.path.hasPrefix("/") else { return nil }
            path = url.path
        }
        if path == "~" || path.hasPrefix("~/") {
            path = (path as NSString).expandingTildeInPath
        }
        return URL(fileURLWithPath: path, isDirectory: false, relativeTo: base).absoluteURL.standardized
    }

    static func read(_ url: URL, hidden: Bool, hiddenFolders: Bool = false, order: EntryOrder = EntryOrder()) throws -> Destination {
        let target = url.resolvingSymlinksInPath()
        let info = try target.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        guard info.isDirectory == true, info.isPackage != true else { return .file(url) }
        let directory = URL(fileURLWithPath: url.path, isDirectory: true)
        let keys: Set<URLResourceKey> = [.isHiddenKey, .isDirectoryKey, .isPackageKey, .contentModificationDateKey, .fileSizeKey]
        let urls = try FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: Array(keys), options: hidden || hiddenFolders ? [] : [.skipsHiddenFiles])
        let entries = urls.compactMap { item -> Entry? in
            let values = try? item.resourceValues(forKeys: keys)
            let folder = values?.isDirectory == true && values?.isPackage != true
            if values?.isHidden == true || item.lastPathComponent.hasPrefix(".") {
                guard folder ? hiddenFolders : hidden else { return nil }
            }
            return Entry(url: item, folder: folder,
                         modified: values?.contentModificationDate, size: values?.fileSize)
        }.sorted(by: order.precedes)
        return .directory(directory, entries)
    }
}
