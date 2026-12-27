import SwiftUI
import WebKit

/// Privacy settings: clear everything, or manage the data site by site.
struct PrivacySettings: View {
    @Environment(Browser.self) private var browser
    @State private var siteData: SiteData
    @State private var period = ClearingPeriod.hour
    @State private var clearsHistory = true
    @State private var clearsSiteData = true
    @State private var isConfirming = false

    init(siteData: SiteData = SiteData()) {
        _siteData = State(initialValue: siteData)
    }

    var body: some View {
        Form {
            Section("Clear") {
                Picker("Period", selection: $period) {
                    ForEach(ClearingPeriod.allCases) { Text($0.title) }
                }
                Toggle("History", isOn: $clearsHistory)
                Toggle("Cookies and Site Data", isOn: $clearsSiteData)
                Button("Clear…") { isConfirming = true }
                    .disabled(!clearsHistory && !clearsSiteData)
            }

            Section {
                if siteData.records.isEmpty {
                    Text("No Data Stored").foregroundStyle(.secondary)
                }
                ForEach(siteData.records, id: \.self) { record in
                    LabeledContent(record.displayName) {
                        ChromeButton(title: "Remove", icon: .trash) {
                            Task { await siteData.remove(record) }
                        }
                    }
                }
            } header: {
                Text("Sites with Cookies or Data")
            }
        }
        .formStyle(.grouped)
        .frame(height: 440)
        .task { await siteData.refresh() }
        .confirmationDialog("Clear this data?", isPresented: $isConfirming) {
            Button("Clear", role: .destructive, action: clear)
        } message: {
            Text(
                clearsSiteData
                    ? "You will be signed out of the sites concerned. This cannot be undone."
                    : "This cannot be undone."
            )
        }
    }

    private func clear() {
        let start = period.start(from: .now)
        if clearsHistory { browser.clearHistory(since: start) }
        if clearsSiteData { Task { await siteData.clear(since: start) } }
    }
}

enum ClearingPeriod: CaseIterable, Identifiable {
    case hour, today, week, all

    var id: Self { self }

    var title: String {
        switch self {
        case .hour: "Last Hour"
        case .today: "Today"
        case .week: "Last 7 Days"
        case .all: "Everything"
        }
    }

    func start(from now: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .hour: now.addingTimeInterval(-3600)
        case .today: calendar.startOfDay(for: now)
        case .week: calendar.date(byAdding: .day, value: -7, to: now) ?? .distantPast
        case .all: .distantPast
        }
    }
}
