import Foundation

/// A page of the history offered while an address is typed.
struct Suggestion: Identifiable, Equatable {
    let title: String
    let address: String
    let visitCount: Int
    let lastVisited: Date

    var id: String { address }
    var shortAddress: String { Self.shorten(address) }

    /// Keeps the pages that have all the words typed; first those whose address starts
    /// with them, then the most visited, then the most recent.
    static func best(of candidates: [Suggestion], for input: String, limit: Int = 6) -> [Suggestion] {
        let words = words(in: input)
        guard !words.isEmpty else { return [] }
        let start = words.joined(separator: " ")

        return candidates
            .filter { page in
                words.allSatisfy {
                    page.title.localizedStandardContains($0) || page.shortAddress.localizedStandardContains($0)
                }
            }
            .map { (page: $0, isPrefix: $0.shortAddress.lowercased().hasPrefix(start)) }
            .sorted {
                if $0.isPrefix != $1.isPrefix { return $0.isPrefix }
                return ($0.page.visitCount, $0.page.lastVisited) > ($1.page.visitCount, $1.page.lastVisited)
            }
            .prefix(limit)
            .map(\.page)
    }

    static func words(in input: String) -> [String] {
        shorten(input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
    }

    /// Without the scheme or `www.`, which nobody types.
    private static func shorten(_ address: String) -> String {
        var short = Substring(address)
        for prefix in ["https://", "http://", "www."] where short.hasPrefix(prefix) {
            short = short.dropFirst(prefix.count)
        }
        return short.hasSuffix("/") ? String(short.dropLast()) : String(short)
    }
}
