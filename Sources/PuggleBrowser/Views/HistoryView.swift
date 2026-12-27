import SwiftData
import SwiftUI

/// The History window: the pages visited, by day, with a search.
struct HistoryView: View {
    @Environment(Browser.self) private var browser
    @State private var search = ""

    var body: some View {
        HistoryList(search: search)
            .searchable(text: $search, prompt: "Search History")
            .safeAreaBar(edge: .bottom) {
                if !browser.history.isPersistent {
                    Label {
                        Text("The history could not be opened: it will be lost when the app quits.")
                    } icon: {
                        Icon(.warn)
                    }
                    .padding(8)
                }
            }
            .frame(minWidth: 420, minHeight: 320)
    }
}

private struct HistoryList: View {
    @Environment(Browser.self) private var browser
    @Environment(\.openWindow) private var openWindow
    @Query private var entries: [HistoryEntry]
    @State private var selection: PersistentIdentifier?

    private let isSearching: Bool

    init(search: String) {
        isSearching = !search.isEmpty
        var descriptor = FetchDescriptor<HistoryEntry>(
            predicate: search.isEmpty ? nil : #Predicate {
                $0.title.localizedStandardContains(search) || $0.address.localizedStandardContains(search)
            },
            sortBy: [SortDescriptor(\.lastVisited, order: .reverse)]
        )
        // The search covers everything; only what is shown is limited.
        descriptor.fetchLimit = 1000
        _entries = Query(descriptor)
    }

    var body: some View {
        List(selection: $selection) {
            ForEach(days, id: \.date) { day in
                Section(day.date.formatted(date: .complete, time: .omitted)) {
                    ForEach(day.entries) { HistoryRow(entry: $0).listRowSeparator(.hidden) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.card)
        .tint(Theme.ink)
        .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
            Button("Open in New Tab") { open(ids) }
            Button("Remove from History", role: .destructive) { remove(ids) }
        } primaryAction: { open($0) }
        .onDeleteCommand { if let selection { remove([selection]) } }
        .overlay {
            if entries.isEmpty {
                if isSearching {
                    ContentUnavailableView.search
                } else {
                    ContentUnavailableView {
                        Label { Text("No Pages Visited") } icon: { Icon(.clock, size: 40) }
                    }
                }
            }
        }
    }

    private var days: [(date: Date, entries: [HistoryEntry])] {
        Dictionary(grouping: entries) { Calendar.current.startOfDay(for: $0.lastVisited) }
            .sorted { $0.key > $1.key }
            .map { (date: $0.key, entries: $0.value) }
    }

    private func open(_ ids: Set<PersistentIdentifier>) {
        for entry in entries where ids.contains(entry.id) {
            if let url = entry.url { browser.open(url) }
        }
        openWindow(id: WindowID.main)
    }

    private func remove(_ ids: Set<PersistentIdentifier>) {
        for entry in entries where ids.contains(entry.id) { browser.removeFromHistory(entry) }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        HStack(spacing: 10) {
            if let url = entry.url { SiteBadge(url: url) }
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayTitle).lineLimit(1)
                Text(entry.address)
                    .font(.caption)
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Text(entry.lastVisited, format: .dateTime.hour().minute())
                .foregroundStyle(Theme.ink2)
                .monospacedDigit()
        }
        .help(entry.address)
    }
}
