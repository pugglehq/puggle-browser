import Foundation

/// Turns what is typed in the address field into a URL: an address if it looks like one,
/// a search otherwise.
enum Address {
    static func url(for input: String, searchEngine: SearchEngine) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return page(for: text) ?? searchEngine.url(for: text)
    }

    /// The address typed, or nil if it is a search.
    static func page(for text: String) -> URL? {
        explicitURL(text) ?? inferredURL(text)
    }

    /// `https://example.com`, or a local file. Other schemes are searched for, not opened.
    private static func explicitURL(_ text: String) -> URL? {
        guard let url = URL(string: text) else { return nil }
        let isPage = url.isFileURL ? url.path().count > 1 : url.isWeb && url.host()?.isEmpty == false
        return isPage ? url : nil
    }

    /// `example.com/page`, `localhost:3000`, `192.168.1.1`.
    private static func inferredURL(_ text: String) -> URL? {
        guard !text.contains(where: \.isWhitespace),
              var components = URLComponents(string: "https://\(text)"),
              components.user == nil,
              let host = components.host
        else { return nil }

        if host == "localhost" || isIPv4(host) {
            components.scheme = "http"
        } else if !isDomainName(host) {
            return nil
        }
        return components.url
    }

    private static func isIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { UInt8($0) != nil }
    }

    private static func isDomainName(_ host: String) -> Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }), let tld = labels.last else {
            return false
        }
        return tld.count >= 2 && (tld.allSatisfy(\.isLetter) || tld.hasPrefix("xn--"))
    }
}
