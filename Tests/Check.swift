import Foundation

@main struct Check {
    static func main() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        for (bytes, value, unit) in [(0, "0", "B"), (407, "407", "B"), (718, "718", "B"),
                                     (999, "999", "B"), (1000, "1", "KB"), (837581, "838", "KB"),
                                     (999500, "1", "MB"), (1250000, "1.25", "MB"), (2000000000, "2", "GB")] {
            let item = Entry(url: root, folder: false, modified: nil, size: bytes)
            precondition(item.displaySize?.value == value && item.displaySize?.unit == unit)
        }
        precondition(Entry(url: root, folder: true, modified: nil, size: 123).displaySize == nil)
        print("File size tests passed")
        let samples = [
            Entry(url: root.appendingPathComponent("10.txt"), folder: false, modified: Date(timeIntervalSince1970: 1), size: 2000),
            Entry(url: root.appendingPathComponent("2.txt"), folder: false, modified: Date(timeIntervalSince1970: 2), size: 900),
            Entry(url: root.appendingPathComponent("0"), folder: false, modified: nil, size: nil),
            Entry(url: root.appendingPathComponent("Z"), folder: true, modified: nil, size: 0)
        ]
        var order = EntryOrder()
        func names() -> [String] { samples.sorted(by: order.precedes).map(\.name) }
        precondition(names() == ["Z", "0", "2.txt", "10.txt"])
        order.select(.name)
        precondition(names() == ["Z", "10.txt", "2.txt", "0"])
        order.select(.modified)
        precondition(names() == ["Z", "2.txt", "10.txt", "0"])
        order.select(.modified)
        precondition(names() == ["Z", "10.txt", "2.txt", "0"])
        order.select(.size)
        precondition(names() == ["Z", "10.txt", "2.txt", "0"])
        order.select(.size)
        precondition(names() == ["Z", "2.txt", "10.txt", "0"])
        print("Sorting tests passed")
        let calendar = Calendar(identifier: .gregorian)
        for (hour, expected) in [(0, "00"), (9, "09"), (17, "17")] {
            let date = calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: hour, minute: 3))
            let item = Entry(url: root, folder: true, modified: date, size: nil)
            precondition(item.modifiedText == "2026-01-05 \(expected):03")
        }
        print("Timestamp tests passed")
        let sub = root.appendingPathComponent("日本語 #1", isDirectory: true)
        try fm.createDirectory(at: sub, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        for name in ["2.txt", "10.txt", ".secret"] {
            try Data().write(to: root.appendingPathComponent(name))
        }
        for input in [sub.path, sub.absoluteString, "'日本語 #1'", "\"日本語 #1\"", "./日本語 #1"] {
            let url = Destination.parse(input, from: root)!
            guard case .directory(let dir, _) = try Destination.read(url, hidden: false) else { fatalError(input) }
            precondition(dir.path == sub.path)
        }
        precondition(Destination.parse("..", from: sub)?.path == root.path)
        precondition(Destination.parse("~/Downloads", from: root)?.path == NSHomeDirectory() + "/Downloads")
        precondition(Destination.parse("", from: root) == nil)
        guard case .directory(_, let rows) = try Destination.read(root, hidden: false),
              case .directory(_, let all) = try Destination.read(root, hidden: true),
              case .file = try Destination.read(rows.last!.url, hidden: false) else { fatalError() }
        precondition(rows.map(\.name) == ["日本語 #1", "2.txt", "10.txt"] && all.count == 4)
        try fm.createDirectory(at: root.appendingPathComponent(".folder"), withIntermediateDirectories: false)
        for files in [false, true] {
            for folders in [false, true] {
                guard case .directory(_, let items) = try Destination.read(root, hidden: files, hiddenFolders: folders)
                else { fatalError() }
                precondition(items.contains { $0.name == ".secret" } == files)
                precondition(items.contains { $0.name == ".folder" } == folders)
            }
        }
        let suite = "favorites-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var favorites = Favorites(defaults: defaults)
        favorites.add(sub)
        favorites.add(sub)
        favorites.add(sub.appendingPathComponent("child", isDirectory: true))
        favorites.add(root.appendingPathComponent("日本語 #10", isDirectory: true))
        precondition(Favorites(defaults: defaults).paths.count == 3)
        favorites.renamed(sub, to: "新フォルダ")
        let updated = root.appendingPathComponent("新フォルダ", isDirectory: true)
        precondition(favorites.paths == [updated.path, updated.path + "/child", root.path + "/日本語 #10"])
        favorites.remove(updated)
        precondition(Favorites(defaults: defaults).paths.count == 2)
        precondition(fm.fileExists(atPath: sub.path))
        favorites.moved(updated, to: sub)
        precondition(favorites.paths.first == sub.path + "/child")
        favorites.discarded(sub)
        precondition(favorites.paths == [root.path + "/日本語 #10"])
        print("Favorites tests passed")
        let file = rows[1]
        precondition(file.selection.length == 1)
        for bad in ["", ".", "..", "../bad", "10.txt", "日本語 #1"] {
            do { try file.rename(to: bad); fatalError("Accepted " + bad) }
            catch is Entry.RenameError {}
        }
        try file.rename(to: "新しい名前.txt")
        try rows[0].rename(to: "新フォルダ")
        for name in ["新しい名前.txt", "新フォルダ", "10.txt"] {
            precondition(fm.fileExists(atPath: root.appendingPathComponent(name).path))
        }
        print("Rename and hidden item tests passed")
        let nested = root.appendingPathComponent("新フォルダ/.nested")
        try fm.createDirectory(at: nested, withIntermediateDirectories: true)
        let payload = nested.appendingPathComponent("payload")
        try Data(repeating: 42, count: 512 * 1024).write(to: payload)
        try fm.linkItem(at: payload, to: nested.appendingPathComponent("hardlink"))
        try fm.createSymbolicLink(at: nested.appendingPathComponent("cycle"), withDestinationURL: root)
        let report = try await StorageReport.scan(root) { _, _ in }
        let largest = report.items.first!
        precondition(largest.browsable && largest.id.lastPathComponent == "新フォルダ")
        precondition(largest.bytes >= 512 * 1024 && largest.bytes < 1024 * 1024)
        precondition(report.items.count == 5 && report.skipped == 0)
        let volume = await VolumeSpace.read(root)!
        precondition(volume.total >= volume.free && volume.free >= 0)
        let cancelled = Task {
            try Task.checkCancellation()
            return try await StorageReport.scan(root) { _, _ in }
        }
        cancelled.cancel()
        do { _ = try await cancelled.value; fatalError() } catch is CancellationError {}
        print("Storage tests passed")
        do { _ = try Destination.read(root.appendingPathComponent("missing"), hidden: false); fatalError() }
        catch { print("Path and directory tests passed") }
    }
}
