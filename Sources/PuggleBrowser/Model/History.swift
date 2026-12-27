import Foundation
import Observation
import OSLog
import SwiftData

/// A page that was visited. There is one entry per address, dated with the last visit.
@Model
final class HistoryEntry {
    @Attribute(.unique) var address: String
    var title: String
    var lastVisited: Date
    var visitCount: Int

    init(address: String, title: String, lastVisited: Date) {
        self.address = address
        self.title = title
        self.lastVisited = lastVisited
        visitCount = 1
    }

    var url: URL? { URL(string: address) }
    var displayTitle: String { title.isEmpty ? (url?.displayHost ?? address) : title }
}

/// The icon of a site in the history, erased with its last page.
@Model
final class HistoryIcon {
    @Attribute(.unique) var host: String
    var png: Data

    init(host: String, png: Data) {
        self.host = host
        self.png = png
    }
}

/// The browsing history, saved at every visit.
@MainActor
@Observable
final class History {
    static let retention = Duration.seconds(365 * 24 * 3600)

    let container: ModelContainer
    let isPersistent: Bool
    /// The last pages visited, for the menu.
    private(set) var recent: [HistoryEntry] = []

    /// The icons already read, missing ones included.
    @ObservationIgnored private var icons: [String: SiteIcon?] = [:]

    @ObservationIgnored private let logger = Logger(subsystem: "dev.puggle.browser", category: "History")
    private var context: ModelContext { container.mainContext }

    /// Without a file, the history stays in memory.
    init(storeURL: URL?) throws {
        if let folder = storeURL?.deletingLastPathComponent() {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        container = try ModelContainer(
            for: HistoryEntry.self, HistoryIcon.self,
            configurations: storeURL.map { ModelConfiguration(url: $0) }
                ?? ModelConfiguration(isStoredInMemoryOnly: true)
        )
        isPersistent = storeURL != nil
        removeExpired()
    }

    static func inMemory() -> History {
        do {
            return try History(storeURL: nil)
        } catch {
            fatalError("Invalid history schema: \(error)")
        }
    }

    /// The user's history. If the file cannot be read, it is left as it is and the app
    /// goes on in memory; the History window says so.
    static func standard() -> History {
        let url = URL.supportDirectory.appending(path: "History.store")
        do {
            return try History(storeURL: url)
        } catch {
            let history = inMemory()
            history.logger.error("History cannot be opened: \(error)")
            return history
        }
    }

    func recordVisit(to url: URL, title: String?, at date: Date = .now) {
        guard let address = Self.address(for: url) else { return }
        if let entry = entry(for: address) {
            entry.lastVisited = date
            entry.visitCount += 1
            if let title, !title.isEmpty { entry.title = title }
        } else {
            context.insert(HistoryEntry(address: address, title: title ?? "", lastVisited: date))
        }
        save()
    }

    /// The title often arrives after the address.
    func updateTitle(_ title: String, for url: URL) {
        guard !title.isEmpty, let address = Self.address(for: url),
              let entry = entry(for: address), entry.title != title
        else { return }
        entry.title = title
        save()
    }

    func suggestions(for input: String) -> [Suggestion] {
        // The database filters on one word; the ranking is then done on the most recent ones.
        guard let word = Suggestion.words(in: input).first else { return [] }
        let entries = try? fetch(#Predicate<HistoryEntry> {
            $0.title.localizedStandardContains(word) || $0.address.localizedStandardContains(word)
        }, sortBy: [Self.newestFirst], limit: 500)
        return Suggestion.best(of: (entries ?? []).map(Suggestion.init), for: input)
    }

    /// The most visited pages.
    func frequentPages(limit: Int, excluding addresses: [String]) -> [Suggestion] {
        // `recent` changes at every save: reading it keeps the view up to date.
        guard limit > 0, !recent.isEmpty else { return [] }
        let mostVisited = SortDescriptor(\HistoryEntry.visitCount, order: .reverse)
        let entries = try? fetch(sortBy: [mostVisited, Self.newestFirst], limit: limit + addresses.count)
        return (entries ?? []).filter { !addresses.contains($0.address) }.prefix(limit).map(Suggestion.init)
    }

    func icon(forHost host: String) -> SiteIcon? {
        if let known = icons[host] { return known }
        let icon = storedIcon(for: host).flatMap { SiteIcon(data: $0.png) }
        icons[host] = .some(icon)
        return icon
    }

    /// Only if the page is in the history: it may have been erased from it while open.
    func recordIcon(_ icon: SiteIcon, for url: URL) {
        guard let host = url.host(), let address = Self.address(for: url), entry(for: address) != nil else {
            return
        }
        if let stored = storedIcon(for: host) {
            guard stored.png != icon.png else { return }
            stored.png = icon.png
        } else {
            context.insert(HistoryIcon(host: host, png: icon.png))
        }
        icons[host] = icon
        save()
    }

    private func storedIcon(for host: String) -> HistoryIcon? {
        try? fetch(#Predicate<HistoryIcon> { $0.host == host }, limit: 1).first
    }

    /// An icon would give away a visit whose page was erased.
    private func removeOrphanIcons() {
        do {
            let hosts = Set(try context.fetch(FetchDescriptor<HistoryEntry>()).compactMap { $0.url?.host() })
            for icon in try context.fetch(FetchDescriptor<HistoryIcon>()) where !hosts.contains(icon.host) {
                context.delete(icon)
            }
        } catch {
            logger.error("Icons not erased: \(error)")
        }
        icons.removeAll()
    }

    func remove(_ entry: HistoryEntry) {
        context.delete(entry)
        removeOrphanIcons()
        save()
    }

    /// Erases the pages seen since `date`.
    func clear(since date: Date) {
        delete(where: #Predicate { $0.lastVisited >= date })
    }

    private func removeExpired() {
        let limit = Date.now.addingTimeInterval(-TimeInterval(Self.retention.components.seconds))
        delete(where: #Predicate { $0.lastVisited < limit })
    }

    private func delete(where predicate: Predicate<HistoryEntry>) {
        do {
            // One by one rather than in a batch, so the open views update.
            for entry in try context.fetch(FetchDescriptor(predicate: predicate)) {
                context.delete(entry)
            }
        } catch {
            logger.error("Could not erase: \(error)")
        }
        removeOrphanIcons()
        save()
    }

    private func entry(for address: String) -> HistoryEntry? {
        try? fetch(#Predicate<HistoryEntry> { $0.address == address }, limit: 1).first
    }

    private static let newestFirst = SortDescriptor(\HistoryEntry.lastVisited, order: .reverse)

    private func fetch<Model: PersistentModel>(
        _ predicate: Predicate<Model>? = nil, sortBy: [SortDescriptor<Model>] = [], limit: Int? = nil
    ) throws -> [Model] {
        var descriptor = FetchDescriptor(predicate: predicate, sortBy: sortBy)
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor)
    }

    private func save() {
        do {
            try context.save()
            recent = try fetch(sortBy: [Self.newestFirst], limit: 10)
        } catch {
            logger.error("Could not save: \(error)")
        }
    }

    /// Only web pages are kept, without any credentials they carry.
    static func address(for url: URL) -> String? {
        guard url.isWeb, var components = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return nil }
        components.user = nil
        components.password = nil
        return components.string
    }
}

extension Suggestion {
    init(_ entry: HistoryEntry) {
        self.init(
            title: entry.displayTitle, address: entry.address,
            visitCount: entry.visitCount, lastVisited: entry.lastVisited
        )
    }
}
