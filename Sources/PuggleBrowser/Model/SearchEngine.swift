import Foundation

/// The engine used when what is typed is not an address.
enum SearchEngine: String, CaseIterable, Identifiable {
    case duckDuckGo, google, bing, qwant, ecosia, brave

    static let storageKey = "searchEngine"

    var id: Self { self }

    /// The engine chosen in Settings.
    static var current: SearchEngine {
        UserDefaults.standard.string(forKey: storageKey).flatMap(SearchEngine.init) ?? .duckDuckGo
    }

    var name: String { details.name }

    /// All these engines read the search from the parameter `q`.
    private var details: (name: String, address: String) {
        switch self {
        case .duckDuckGo: ("DuckDuckGo", "https://duckduckgo.com/")
        case .google: ("Google", "https://www.google.com/search")
        case .bing: ("Bing", "https://www.bing.com/search")
        case .qwant: ("Qwant", "https://www.qwant.com/")
        case .ecosia: ("Ecosia", "https://www.ecosia.org/search")
        case .brave: ("Brave Search", "https://search.brave.com/search")
        }
    }

    func url(for query: String) -> URL? {
        guard var components = URLComponents(string: details.address) else { return nil }
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        // URLComponents leaves "+" as it is, which servers read as a space.
        let encodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components.percentEncodedQuery = encodedQuery
        return components.url
    }
}
