import Observation
import WebKit

/// Cookies, local storage and caches of the sites, kept by WebKit between launches.
@MainActor
@Observable
final class SiteData {
    /// The persistent store all tabs share.
    static let store = WKWebsiteDataStore.default()

    private(set) var records: [WKWebsiteDataRecord] = []

    private let store: WKWebsiteDataStore
    private let types = WKWebsiteDataStore.allWebsiteDataTypes()

    init(store: WKWebsiteDataStore = SiteData.store) {
        self.store = store
    }

    func refresh() async {
        records = await store.dataRecords(ofTypes: types)
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    func remove(_ record: WKWebsiteDataRecord) async {
        await store.removeData(ofTypes: types, for: [record])
        await refresh()
    }

    func clear(since date: Date) async {
        await store.removeData(ofTypes: types, modifiedSince: date)
        await refresh()
    }
}
