import Foundation

public enum Fuzzy {
    /// Scores text against a query typed as a subsequence; nil when it does not match.
    /// Matches at word starts and runs of consecutive letters rank higher.
    public static func score(_ query: String, in text: String) -> Int? {
        let needle = Array(query.lowercased().filter { !$0.isWhitespace })
        guard !needle.isEmpty else { return 0 }
        let haystack = Array(text.lowercased())
        var matched = 0
        var score = 0
        var previous = -2
        for (index, character) in haystack.enumerated() where matched < needle.count && character == needle[matched] {
            score += 1
            if index == previous + 1 { score += 4 }
            if index == 0 || !(haystack[index - 1].isLetter || haystack[index - 1].isNumber) { score += 6 }
            previous = index
            matched += 1
        }
        guard matched == needle.count else { return nil }
        return score * 100 - haystack.count
    }
}

public enum PathDisplay {
    /// Replaces the home directory with a tilde.
    public static func abbreviate(_ path: String, home: String = NSHomeDirectory()) -> String {
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }
}
