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
        try fm.createDirectory(at: root.appendingPathComponent(".folder"), withIntermediateDirectories: false)
        for files in [false, true] {
            for folders in [false, true] {
                guard case .directory(_, let items) = try Destination.read(root, hidden: files, hiddenFolders: folders)
                else { fatalError() }
                precondition(items.contains { $0.name == ".secret" } == files)
                precondition(items.contains { $0.name == ".folder" } == folders)
            }
        }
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
        do { _ = try Destination.read(root.appendingPathComponent("missing"), hidden: false); fatalError() }
        catch { print("Path and directory tests passed") }
    }
}
