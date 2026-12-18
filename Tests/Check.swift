import Foundation

@main struct Check {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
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
        do { _ = try Destination.read(root.appendingPathComponent("missing"), hidden: false); fatalError() }
        catch { print("Path and directory tests passed") }
    }
}
