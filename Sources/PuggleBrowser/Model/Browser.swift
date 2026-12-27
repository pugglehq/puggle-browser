import Foundation
import Observation
import WebKit

/// The open tabs and the one on screen. There is always at least one tab.
@MainActor
@Observable
final class Browser {
    private(set) var tabs: [BrowserTab] {
        didSet { scheduleSave() }
    }
    private(set) var selectedTab: BrowserTab {
        didSet {
            selectedTab.activate()
            scheduleSave()
        }
    }
    /// The last closed tabs, oldest first. Never private ones.
    private(set) var closedTabs: [SavedTab] = []

    let history: History
    let downloads: Downloads
    let favorites: Favorites
    /// The last request for focus, meant for the field of one tab: while tabs
    /// change, the field of the tab being left still exists for a moment.
    private var focusRequest: (tab: BrowserTab.ID, number: Int)?

    /// Shared by the private tabs, and thrown away with the last of them.
    @ObservationIgnored private var privateStore: WKWebsiteDataStore?

    /// The tab each favorite opened, as long as it exists.
    @ObservationIgnored private var favoriteTabs: [Favorite.ID: BrowserTab.ID] = [:]

    @ObservationIgnored private let sessionStore: SessionStore?
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    /// Without a `sessionStore`, tabs are neither restored nor saved.
    init(
        history: History,
        downloads: Downloads = Downloads(),
        favorites: Favorites = Favorites(),
        sessionStore: SessionStore? = nil,
        restoresTabs: Bool = true
    ) {
        self.history = history
        self.downloads = downloads
        self.favorites = favorites
        self.sessionStore = sessionStore

        let session = restoresTabs ? sessionStore?.load() : nil
        let restored = (session?.tabs ?? []).map(BrowserTab.init(restoring:))
        let tabs = restored.isEmpty ? [BrowserTab()] : restored
        let index = session?.selectedIndex ?? tabs.count - 1
        self.tabs = tabs
        selectedTab = tabs.indices.contains(index) ? tabs[index] : tabs[0]
        for tab in tabs { tab.delegate = self }
        selectedTab.activate()
    }

    func saveSession() {
        saveTask?.cancel()
        guard let sessionStore else { return }
        var session = Session()
        for tab in tabs {
            guard let saved = tab.snapshot() else { continue }
            if tab === selectedTab { session.selectedIndex = session.tabs.count }
            session.tabs.append(saved)
        }
        sessionStore.save(session)
    }

    /// Groups changes that come close together, without waiting for the app to quit, in case it crashes.
    private func scheduleSave() {
        guard sessionStore != nil else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.saveSession() }
        }
    }

    func openPrivateTab() { openTab(isPrivate: true) }

    func openTab(isPrivate: Bool = false) {
        // One blank tab is enough: go back to it rather than pile them up.
        if let blank = tabs.first(where: { $0.isBlank && $0.isPrivate == isPrivate }) {
            selectedTab = blank
        } else {
            let tab = isPrivate ? BrowserTab(dataStore: sharedPrivateStore()) : BrowserTab()
            insert(tab, after: tabs.last, selecting: true)
        }
        focusAddressField()
    }

    private func sharedPrivateStore() -> WKWebsiteDataStore {
        let store = privateStore ?? .nonPersistent()
        privateStore = store
        return store
    }

    /// The last closed tabs, newest first, without duplicates.
    func recentlyClosed(limit: Int) -> [SavedTab] {
        var seen: Set<URL> = []
        return Array(closedTabs.reversed().filter { seen.insert($0.url).inserted }.prefix(limit))
    }

    func icon(for url: URL) -> SiteIcon? {
        guard let host = url.host() else { return nil }
        return history.icon(forHost: host)
            ?? tabs.first { !$0.isPrivate && $0.icon != nil && $0.url?.host() == host }?.icon
    }

    /// Runs a row of the palette in the blank tab on screen.
    func perform(_ action: Palette.Row.Action) {
        switch action {
        case .submit(let text):
            guard let url = Address.url(for: text, searchEngine: .current) else { return }
            selectedTab.load(url)
        case .reopen(let saved):
            guard let index = closedTabs.lastIndex(of: saved) else { return }
            closedTabs.remove(at: index)
            let blank = selectedTab
            insert(BrowserTab(restoring: saved), after: blank, selecting: true)
            if blank.isBlank { remove(blank) }
        }
    }

    /// Opens a page in the tab on screen if it is blank, in a new one otherwise.
    func open(_ url: URL) {
        if !selectedTab.isBlank { insert(BrowserTab(), after: selectedTab, selecting: true) }
        selectedTab.load(url)
    }

    /// Goes back to the favorite's tab if it is already open, even if it has moved on since.
    func open(_ favorite: Favorite) {
        let existing = tabs.first { $0.id == favoriteTabs[favorite.id] }
            ?? tabs.first { !$0.isPrivate && $0.url == favorite.url }
        if let existing {
            selectedTab = existing
        } else {
            if selectedTab.isPrivate || !selectedTab.isBlank {
                insert(BrowserTab(), after: selectedTab, selecting: true)
            }
            selectedTab.load(favorite.url)
        }
        favoriteTabs[favorite.id] = selectedTab.id
    }

    func canBeFavorite(_ tab: BrowserTab) -> Bool {
        !tab.isPrivate && !tab.isBlank && tab.url?.isWeb == true
    }

    func isFavorite(_ tab: BrowserTab) -> Bool {
        favorites.favorite(for: tab.url) != nil
    }

    func toggleFavorite(_ tab: BrowserTab) {
        guard canBeFavorite(tab), let url = tab.url else { return }
        if let favorite = favorites.favorite(for: url) {
            favorites.remove(id: favorite.id)
        } else {
            favorites.add(url: url, title: tab.title, icon: tab.icon)
        }
    }

    /// A favorite that is dropped changes place; a tab that is dropped becomes a favorite.
    func dropOnFavorite(id: UUID, target: Favorite.ID) -> Bool {
        if favorites.move(id: id, to: target) { return true }
        guard let tab = tabs.first(where: { $0.id == id }), canBeFavorite(tab), !isFavorite(tab) else {
            return false
        }
        toggleFavorite(tab)
        return true
    }

    func reopenClosedTab() {
        guard let saved = closedTabs.popLast() else { return }
        insert(BrowserTab(restoring: saved), after: selectedTab, selecting: true)
    }

    /// Clears the history, and the closed tabs that keep a trace of it.
    func clearHistory(since date: Date) {
        history.clear(since: date)
        closedTabs.removeAll()
    }

    /// Removes a page from the history, and the closed tabs that showed it.
    func removeFromHistory(_ entry: HistoryEntry) {
        let address = entry.address
        closedTabs.removeAll { History.address(for: $0.url) == address }
        history.remove(entry)
    }

    func close(_ tab: BrowserTab) {
        if let saved = tab.snapshot() { closedTabs = (closedTabs + [saved]).suffix(20) }
        remove(tab)
    }

    private func remove(_ tab: BrowserTab) {
        guard let index = tabs.firstIndex(where: { $0 === tab }) else { return }
        tab.tearDown()
        tabs.remove(at: index)
        if !tabs.contains(where: \.isPrivate) { privateStore = nil }

        if tabs.isEmpty {
            insert(BrowserTab(), after: nil, selecting: true)
        } else if tab === selectedTab {
            selectedTab = tabs[min(index, tabs.count - 1)]
        }
    }

    func select(id: BrowserTab.ID) {
        guard let tab = tabs.first(where: { $0.id == id }) else { return }
        selectedTab = tab
    }

    /// Moves to a neighboring tab, going round at the ends.
    func selectTab(offsetBy offset: Int) {
        guard let index = tabs.firstIndex(where: { $0 === selectedTab }) else { return }
        let count = tabs.count
        selectedTab = tabs[((index + offset) % count + count) % count]
    }

    /// Drops a tab in the place of another. False if the identifier is unknown.
    func moveTab(id: BrowserTab.ID, to target: BrowserTab) -> Bool {
        tabs.move(id: id, to: target.id)
    }

    func focusAddressField() {
        focusRequest = (selectedTab.id, (focusRequest?.number ?? 0) + 1)
    }

    /// The number of the current request for this tab; a new number gives the focus.
    func focusRequestNumber(for tab: BrowserTab) -> Int? {
        focusRequest?.tab == tab.id ? focusRequest?.number : nil
    }

    private func insert(_ tab: BrowserTab, after other: BrowserTab?, selecting: Bool) {
        tab.delegate = self
        let index = tabs.firstIndex { $0 === other }.map { $0 + 1 } ?? tabs.endIndex
        tabs.insert(tab, at: index)
        if selecting { selectedTab = tab }
    }
}

extension Browser: BrowserTabDelegate {
    func tab(_ tab: BrowserTab, didOpen child: BrowserTab, inBackground: Bool) {
        insert(child, after: tab, selecting: !inBackground)
    }

    func tab(_ tab: BrowserTab, didVisit url: URL, title: String?) {
        guard !tab.isPrivate else { return }
        scheduleSave()
        history.recordVisit(to: url, title: title)
    }

    func tab(_ tab: BrowserTab, didRetitle url: URL, to title: String) {
        guard !tab.isPrivate else { return }
        scheduleSave()
        history.updateTitle(title, for: url)
        favorites.complete(url: url, title: title)
    }

    func tab(_ tab: BrowserTab, didFind icon: SiteIcon, for url: URL) {
        guard !tab.isPrivate else { return }
        history.recordIcon(icon, for: url)
        favorites.complete(url: url, icon: icon)
    }

    func tab(_ tab: BrowserTab, didStart download: WKDownload) {
        downloads.add(download, dataStore: tab.dataStore)
    }

    func tabDidRequestClose(_ tab: BrowserTab) {
        remove(tab)
    }
}
