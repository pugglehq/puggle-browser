import Foundation
import Observation
import WebKit

/// The downloads started since the app opened.
@MainActor
@Observable
final class Downloads {
    private(set) var items: [DownloadItem] = []
    var isListPresented = false

    @ObservationIgnored private let directory: URL

    init(directory: URL = .downloadsDirectory) {
        self.directory = directory
    }

    var hasActiveItems: Bool { items.contains(where: \.isActive) }

    /// The average progress of the downloads under way.
    var progress: Double {
        let active = items.filter(\.isActive)
        return active.isEmpty ? 1 : active.map(\.progress).reduce(0, +) / Double(active.count)
    }

    func add(_ download: WKDownload, dataStore: WKWebsiteDataStore) {
        let item = DownloadItem(download: download, dataStore: dataStore) { [weak self] name in
            self?.availableURL(for: name)
        }
        items.insert(item, at: 0)
    }

    func clearInactive() {
        items.removeAll { !$0.isActive }
        if items.isEmpty { isListPresented = false }
    }

    /// A free name in the folder: "report.pdf", then "report 2.pdf"…
    func availableURL(for suggestedName: String) -> URL {
        // The name comes from the server: no path, no hidden file.
        let lastComponent = (suggestedName as NSString).lastPathComponent
        let trimmed = String(lastComponent.drop { $0 == "." || $0 == "/" })
        let name = trimmed.isEmpty ? "Download" : trimmed

        let base = (name as NSString).deletingPathExtension
        let pathExtension = (name as NSString).pathExtension
        let reserved = Set(items.filter(\.isActive).compactMap(\.destination))

        var candidate = directory.appending(path: name)
        var number = 2
        while reserved.contains(candidate) || FileManager.default.fileExists(atPath: candidate.path) {
            let suffix = pathExtension.isEmpty ? "" : ".\(pathExtension)"
            candidate = directory.appending(path: "\(base) \(number)\(suffix)")
            number += 1
        }
        return candidate
    }
}
