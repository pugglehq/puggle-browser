import Foundation
import Observation

/// What can be opened for what is typed, and the current choice. Used by the page of a blank
/// tab and by the list under the address field.
@MainActor
@Observable
final class Palette {
    struct Row: Identifiable {
        enum Action {
            case submit(String)
            case reopen(SavedTab)
        }

        let id: String
        let title: String
        let detail: String
        let action: Action
        /// The site whose icon to show. Nil for a search.
        var site: URL?
    }

    struct Section: Identifiable {
        let title: String?
        let rows: [Row]
        var id: String { title ?? "" }
    }

    /// How many pages are offered when nothing is typed, in all sections together.
    static let restingCount = 8
    private static let submitID = "saisie"

    let isPrivate: Bool
    /// As soon as something is typed, Return opens just that, never a page that was guessed.
    var input = "" {
        didSet {
            suggestions = browser.history.suggestions(for: input)
            selectedID = hasInput ? Self.submitID : nil
        }
    }
    private(set) var suggestions: [Suggestion] = []
    var selectedID: Row.ID?

    @ObservationIgnored private let browser: Browser

    init(browser: Browser, isPrivate: Bool) {
        self.browser = browser
        self.isPrivate = isPrivate
    }

    private var hasInput: Bool { !input.allSatisfy(\.isWhitespace) }

    var sections: [Section] {
        if hasInput { return [Section(title: nil, rows: [submitRow] + suggestions.map(row))] }
        // A private tab shows nothing of the usual browsing before something is typed.
        if isPrivate { return [] }

        let closed = browser.recentlyClosed(limit: 3)
        let frequent = browser.history.frequentPages(
            limit: Self.restingCount - closed.count,
            excluding: closed.map(\.url.absoluteString)
        )
        return [
            Section(title: "Recently Closed", rows: closed.enumerated().map { index, saved in
                Row(
                    id: "closed-\(index)", title: saved.title, detail: saved.url.displayHost ?? "",
                    action: .reopen(saved), site: saved.url
                )
            }),
            Section(title: "Often Opened", rows: frequent.map(row)),
        ].filter { !$0.rows.isEmpty }
    }

    var selection: Row? {
        guard let selectedID else { return nil }
        return sections.flatMap(\.rows).first { $0.id == selectedID }
    }

    func moveSelection(by offset: Int) {
        let rows = sections.flatMap(\.rows)
        guard !rows.isEmpty else { return }
        let index = (rows.firstIndex { $0.id == selectedID } ?? -1) + offset
        // Before the first row nothing is chosen any more, except while typing.
        selectedID = index < 0 && !hasInput ? nil : rows[min(max(index, 0), rows.count - 1)].id
    }

    private var submitRow: Row {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let isPage = Address.page(for: text) != nil
        return Row(
            id: Self.submitID, title: text,
            detail: isPage ? "Open the page" : "Search with \(SearchEngine.current.name)",
            action: .submit(text)
        )
    }

    private func row(for page: Suggestion) -> Row {
        let url = URL(string: page.address)
        return Row(
            id: page.address, title: page.title, detail: url?.displayHost ?? page.shortAddress,
            action: .submit(page.address), site: url
        )
    }
}
