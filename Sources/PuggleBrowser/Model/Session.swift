import Foundation

/// What it takes to reopen a tab: its page, and WebKit's state (back, forward, scrolling).
struct SavedTab: Codable, Equatable {
    let url: URL
    let title: String
    let state: Data?
    var icon: Data?
}

/// The open tabs, without the private and the blank ones.
struct Session: Codable, Equatable {
    static let restoresTabsKey = "restoresTabs"

    var tabs: [SavedTab] = []
    /// Nil if the tab on screen is not saved.
    var selectedIndex: Int?
}

typealias SessionStore = PrivateFile<Session>
