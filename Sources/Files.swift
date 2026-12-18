import Foundation

struct Entry: Identifiable, Sendable {
    let url: URL
    let folder: Bool
    let modified: Date?
    let size: Int?
    var id: URL { url }
    var name: String { url.lastPathComponent }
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

    static func read(_ url: URL, hidden: Bool) throws -> Destination {
        let target = url.resolvingSymlinksInPath()
        let info = try target.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        guard info.isDirectory == true, info.isPackage != true else { return .file(url) }
        let directory = URL(fileURLWithPath: url.path, isDirectory: true)
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .contentModificationDateKey, .fileSizeKey]
        let urls = try FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: Array(keys), options: hidden ? [] : [.skipsHiddenFiles])
        let entries = urls.map { item in
            let values = try? item.resourceValues(forKeys: keys)
            return Entry(url: item, folder: values?.isDirectory == true && values?.isPackage != true,
                         modified: values?.contentModificationDate, size: values?.fileSize)
        }.sorted {
            if $0.folder != $1.folder { return $0.folder }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        return .directory(directory, entries)
    }
}
