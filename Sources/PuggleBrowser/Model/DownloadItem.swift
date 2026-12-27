import Combine
import Foundation
import Observation
import WebKit

/// A file that is downloading, or done.
@MainActor
@Observable
final class DownloadItem: NSObject, Identifiable {
    enum State: Equatable {
        case running, finished, cancelled
        case failed(String)
    }

    nonisolated let id = UUID()

    private(set) var state = State.running
    private(set) var destination: URL?
    private(set) var receivedBytes: Int64 = 0
    /// Nil when the server does not say the size.
    private(set) var totalBytes: Int64?
    var progress: Double {
        if state == .finished { return 1 }
        return totalBytes.map { min(Double(receivedBytes) / Double($0), 1) } ?? 0
    }

    @ObservationIgnored private var download: WKDownload
    @ObservationIgnored private let request: URLRequest?
    /// Keeps the session of a private tab alive when it is closed before the end.
    @ObservationIgnored private let dataStore: WKWebsiteDataStore
    @ObservationIgnored private let chooseDestination: (String) -> URL?
    @ObservationIgnored private var progressObservation: AnyCancellable?
    /// WebKit needs a view to start a download again.
    @ObservationIgnored private var retryWebView: WKWebView?

    init(
        download: WKDownload,
        dataStore: WKWebsiteDataStore,
        chooseDestination: @escaping (String) -> URL?
    ) {
        self.download = download
        self.dataStore = dataStore
        self.chooseDestination = chooseDestination
        request = download.originalRequest
        super.init()
        follow(download)
    }

    var isActive: Bool { state == .running }
    var canRetry: Bool { request != nil && !isActive && state != .finished }
    var name: String { destination?.lastPathComponent ?? request?.url?.displayHost ?? "Download" }

    func cancel() {
        guard isActive else { return }
        state = .cancelled
        progressObservation = nil
        Task {
            await download.cancel()
            removePartialFile()
        }
    }

    /// Starts over from the beginning.
    func retry() {
        guard canRetry, let request else { return }
        let webView = WKWebView(frame: .zero, configuration: .browser(dataStore: dataStore))
        retryWebView = webView
        state = .running
        destination = nil
        receivedBytes = 0
        totalBytes = nil
        // Not the `async` version: the delegate must be in place before the server answers.
        webView.startDownload(using: request) { [weak self] download in
            guard let self, isActive else { return download.cancel { _ in } }
            follow(download)
        }
    }

    private func follow(_ download: WKDownload) {
        self.download = download
        download.delegate = self
        // `Progress` changes on any thread, and very often.
        progressObservation = download.progress.publisher(for: \.completedUnitCount)
            .throttle(for: .milliseconds(100), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] _ in self?.updateProgress() }
    }

    private func updateProgress() {
        let current = download.progress
        receivedBytes = current.completedUnitCount
        totalBytes = current.totalUnitCount > 0 ? current.totalUnitCount : nil
    }

    private func removePartialFile() {
        guard let destination, state != .finished else { return }
        try? FileManager.default.removeItem(at: destination)
    }

    /// Marks the file as coming from the Internet, so macOS checks it when it is opened.
    private func quarantine() throws {
        guard var file = destination else { return }
        var properties: [String: Any] = [
            kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String,
            kLSQuarantineAgentNameKey as String: "Puggle Browser",
        ]
        // macOS archives this address: it is left out for a private tab.
        if dataStore.isPersistent, let url = request?.url {
            properties[kLSQuarantineDataURLKey as String] = url
        }
        var values = URLResourceValues()
        values.quarantineProperties = properties
        try file.setResourceValues(values)
    }
}

extension DownloadItem: WKDownloadDelegate {
    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String
    ) async -> URL? {
        destination = chooseDestination(suggestedFilename)
        return destination
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard isActive else { return }
        updateProgress()
        progressObservation = nil
        retryWebView = nil
        do {
            try quarantine()
            state = .finished
        } catch {
            // Without this mark macOS would not check the file: it is not kept.
            state = .failed(error.localizedDescription)
            removePartialFile()
        }
    }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        guard isActive else { return }
        progressObservation = nil
        retryWebView = nil
        state = .failed(error.localizedDescription)
        removePartialFile()
    }
}
