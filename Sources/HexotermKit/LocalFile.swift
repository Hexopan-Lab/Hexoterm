import Foundation
import UniformTypeIdentifiers

/// Files on this Mac as they appear in terminals: behind links, and as paths typed for an agent.
public enum LocalFile {
    /// The path a link leads to, or nil if it is not a file here. Agents link pictures as file:// addresses.
    public static func path(fromLink link: String) -> String? {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("/") { return trimmed }
        if trimmed == "~" || trimmed.hasPrefix("~/") { return (trimmed as NSString).expandingTildeInPath }
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "file" else { return nil }
        guard ["", "localhost"].contains((url.host ?? "").lowercased()), url.path.hasPrefix("/") else { return nil }
        return url.path
    }

    public static func isPicture(_ path: String) -> Bool {
        UTType(filenameExtension: (path as NSString).pathExtension)?.conforms(to: .image) ?? false
    }

    /// Paths the way a shell and the agents read them: special characters behind a backslash, a space after each.
    /// A name with a line break or another control character is left out, because it could act as a key press.
    public static func pasteText(for paths: [String]) -> String {
        paths.filter { !$0.isEmpty && !$0.unicodeScalars.contains { $0.properties.generalCategory == .control } }
            .map { escaped($0) + " " }
            .joined()
    }

    private static func escaped(_ path: String) -> String {
        var result = ""
        for character in path {
            let plain = character.isLetter || character.isNumber || !character.isASCII || "/._-+,:@%=".contains(character)
            if !plain { result.append("\\") }
            result.append(character)
        }
        return result
    }
}
