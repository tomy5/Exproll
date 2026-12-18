import Foundation

struct Favorites {
    private let defaults: UserDefaults
    private let key = "favoriteFolderPaths"
    private(set) var paths: [String]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        paths = defaults.stringArray(forKey: key) ?? []
    }

    mutating func add(_ url: URL) {
        let path = url.standardized.path
        guard !paths.contains(path) else { return }
        paths.append(path)
        defaults.set(paths, forKey: key)
    }

    mutating func remove(_ url: URL) {
        paths.removeAll { $0 == url.standardized.path }
        defaults.set(paths, forKey: key)
    }

    mutating func discarded(_ url: URL) {
        let path = url.standardized.path
        paths.removeAll { $0 == path || $0.hasPrefix(path + "/") }
        defaults.set(paths, forKey: key)
    }

    mutating func renamed(_ url: URL, to name: String) {
        moved(url, to: url.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true))
    }

    mutating func moved(_ url: URL, to destination: URL) {
        let old = url.standardized.path
        let new = destination.standardized.path
        var seen = Set<String>()
        paths = paths.map { path in
            guard path == old || path.hasPrefix(old + "/") else { return path }
            return new + path.dropFirst(old.count)
        }.filter { seen.insert($0).inserted }
        defaults.set(paths, forKey: key)
    }
}
