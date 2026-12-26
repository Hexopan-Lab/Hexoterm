import AppKit
import HexotermKit
import Quartz

/// Shows a picture from a terminal in Quick Look, without leaving Hexoterm. Space or Escape closes it.
final class PicturePreview: NSObject, QLPreviewPanelDataSource {
    static let shared = PicturePreview()
    private(set) var path: String?

    /// False if the link is not a picture on this Mac.
    func show(link: String) -> Bool {
        var isDirectory: ObjCBool = false
        guard let path = LocalFile.path(fromLink: link), LocalFile.isPicture(path),
              FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue,
              let panel = QLPreviewPanel.shared() else { return false }
        self.path = path
        if panel.isVisible { panel.reloadData() } else { panel.makeKeyAndOrderFront(nil) }
        return true
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { path == nil ? 0 : 1 }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        path.map { NSURL(fileURLWithPath: $0) }
    }
}

/// Files and pictures from the clipboard or a drag, as text for the program in a terminal.
/// Agents turn the path of a picture into the picture itself.
enum Attachments {
    static let types: [NSPasteboard.PasteboardType] = [.fileURL, .png, .tiff]

    /// Nil if there is plain text to paste instead, or nothing useful.
    static func text(from pasteboard: NSPasteboard) -> String? {
        let files = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !files.isEmpty {
            let text = LocalFile.pasteText(for: files.map(\.path))
            return text.isEmpty ? nil : text
        }
        guard pasteboard.string(forType: .string) == nil, let path = savePicture(from: pasteboard) else { return nil }
        return LocalFile.pasteText(for: [path])
    }

    /// A screenshot on the clipboard has no file yet, so it gets one in the temporary folder, which macOS clears.
    private static func savePicture(from pasteboard: NSPasteboard) -> String? {
        let png = pasteboard.data(forType: .png)
            ?? pasteboard.data(forType: .tiff).flatMap(NSBitmapImageRep.init(data:))?.representation(using: .png, properties: [:])
        guard let png else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Hexoterm", isDirectory: true)
        let file = folder.appendingPathComponent("image-\(UUID().uuidString.prefix(8)).png")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try png.write(to: file)
            return file.path
        } catch { return nil }
    }
}
