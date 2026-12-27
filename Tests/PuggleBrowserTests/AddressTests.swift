import Testing
@testable import PuggleBrowser

@Suite struct AddressTests {
    @Test(arguments: [
        ("https://example.com/a?b=c", "https://example.com/a?b=c"),
        ("  example.com  ", "https://example.com"),
        ("example.com/page", "https://example.com/page"),
        ("localhost:3000/x", "http://localhost:3000/x"),
        ("192.168.1.1", "http://192.168.1.1"),
    ])
    func addresses(input: String, expected: String) {
        #expect(Address.url(for: input, searchEngine: .duckDuckGo)?.absoluteString == expected)
    }

    @Test(arguments: [
        ("black cat", "black%20cat"),
        ("c++", "c%2B%2B"),
        ("a&b", "a%26b"),
        ("3.14", "3.14"),
        ("swift", "swift"),
    ])
    func searches(input: String, query: String) {
        #expect(Address.url(for: input, searchEngine: .duckDuckGo)?.absoluteString == "https://duckduckgo.com/?q=\(query)")
    }

    @Test(arguments: ["javascript:alert(1)", "data:text/html,x", "me@example.com"])
    func otherSchemesAreSearched(input: String) {
        #expect(Address.url(for: input, searchEngine: .duckDuckGo)?.host() == "duckduckgo.com")
    }

    @Test func emptyInput() {
        #expect(Address.url(for: "  \n", searchEngine: .duckDuckGo) == nil)
    }

    @Test func searchesUseTheChosenEngine() {
        #expect(
            Address.url(for: "black cat", searchEngine: .google)?.absoluteString
                == "https://www.google.com/search?q=black%20cat"
        )
        #expect(Address.url(for: "example.com", searchEngine: .google)?.host() == "example.com")
        for engine in SearchEngine.allCases {
            #expect(engine.url(for: "a+b")?.query(percentEncoded: true) == "q=a%2Bb")
        }
    }
}
