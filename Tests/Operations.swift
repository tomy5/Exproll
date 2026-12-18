import Foundation

@main struct OperationTests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = root.appendingPathComponent("入力", isDirectory: true)
        let target = root.appendingPathComponent("出力", isDirectory: true)
        let nested = folder.appendingPathComponent("中", isDirectory: true)
        try fm.createDirectory(at: nested, withIntermediateDirectories: true)
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let file = folder.appendingPathComponent("1.txt")
        let data = Data("sample".utf8)
        try data.write(to: file)
        let copy = try FileOperations.paste(file, into: target)
        let duplicate = try FileOperations.paste(file, into: target)
        precondition(duplicate.lastPathComponent == "1 のコピー.txt")
        let same = try FileOperations.paste(file, into: folder)
        precondition(same.lastPathComponent == "1 のコピー.txt")
        let moved = try FileOperations.paste(file, into: target, cut: .init(file))
        precondition(moved.lastPathComponent == "1 のコピー 2.txt")
        precondition(!fm.fileExists(atPath: file.path))
        for item in [copy, duplicate, moved, same] {
            let value = try Data(contentsOf: item)
            precondition(value == data)
        }
        let link = root.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: nested)
        for dir in [folder, nested, link] {
            do { _ = try FileOperations.paste(folder, into: dir); fatalError() }
            catch FileOperations.Failure.recursive {}
        }
        let copiedFolder = try FileOperations.paste(folder, into: target)
        let movedFolder = try FileOperations.paste(folder, into: target, cut: .init(folder))
        precondition(!fm.fileExists(atPath: folder.path))
        for url in [copiedFolder, movedFolder] {
            precondition(fm.fileExists(atPath: url.appendingPathComponent("中").path))
            precondition(fm.fileExists(atPath: url.appendingPathComponent(same.lastPathComponent).path))
        }
        do { _ = try FileOperations.paste(copy, into: root, cut: .init(duplicate)); fatalError() }
        catch FileOperations.Failure.stale {}
        let noOp = try FileOperations.paste(copy, into: target, cut: .init(copy))
        precondition(noOp == copy)
        precondition(FileOperations.inTrash(FileOperations.trash.appendingPathComponent("sample")))
        print("Copy, move, conflict and recursive folder tests passed")
        if CommandLine.arguments.contains("--trash") {
            let scratch = root.appendingPathComponent("Exproll-test-" + UUID().uuidString + ".txt")
            try data.write(to: scratch)
            let trashed = try FileOperations.discard(scratch)
            precondition(!fm.fileExists(atPath: scratch.path))
            if let trashed, trashed.lastPathComponent == scratch.lastPathComponent {
                try fm.moveItem(at: trashed, to: scratch)
                let recovered = try Data(contentsOf: scratch)
                precondition(recovered == data)
            }
            print("Trash test passed")
        }
    }
}
