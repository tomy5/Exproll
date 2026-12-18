import Foundation

@main struct MediaTests {
    static func main() async throws {
        func media(_ path: String, folder: Bool = false, modified: Date? = nil) -> MediaFile? {
            MediaFile(Entry(url: URL(fileURLWithPath: path), folder: folder, modified: modified, size: nil))
        }
        precondition(media("photo.jpg", folder: true) == nil)
        precondition(media("note.txt") == nil)
        precondition(media("movie.MOV")?.video == true)
        precondition(media("photo.HEIC")?.video == false)
        precondition(media("photo.jpg") != media("photo.jpg", modified: Date()))
        precondition(MediaFile.previewSize == CGSize(width: 204, height: 144))
        precondition(MediaFile.pixelLimit == 408)
        let missing = await media("missing.png")!.preview()
        precondition(missing == nil)
        let image = await media("docs/icon.png")!.preview()
        precondition(image?.width == 256 && image?.height == 256)
        if let path = CommandLine.arguments.dropFirst().first {
            let clip = media(path)!
            let frame = await clip.preview()
            precondition(clip.video && frame != nil)
            precondition(max(frame!.width, frame!.height) <= MediaFile.pixelLimit)
            print("Video preview: \(frame!.width) × \(frame!.height)")
        }
        print("Media tests passed")
    }
}
