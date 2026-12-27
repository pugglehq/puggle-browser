import Foundation
import OSLog

/// A small data file that only the user can read.
struct PrivateFile<Content: Codable> {
    let fileURL: URL

    private var logger: Logger { Logger(subsystem: "dev.puggle.browser", category: "Files") }

    func load() -> Content? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        do {
            return try PropertyListDecoder().decode(Content.self, from: Data(contentsOf: fileURL))
        } catch {
            logger.error("\(fileURL.lastPathComponent) cannot be read: \(error)")
            setAside()
            return nil
        }
    }

    /// Keeps the unreadable file beside it: the next save would overwrite it.
    private func setAside() {
        let copy = fileURL.appendingPathExtension("unreadable")
        do {
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.moveItem(at: fileURL, to: copy)
        } catch {
            logger.error("\(fileURL.lastPathComponent) not set aside: \(error)")
        }
    }

    func save(_ content: Content) {
        do {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let manager = FileManager.default
            try manager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(content).write(to: fileURL, options: .atomic)
            try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            logger.error("\(fileURL.lastPathComponent) not saved: \(error)")
        }
    }
}

extension URL {
    /// The folder of the app's data.
    static var supportDirectory: URL {
        applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "dev.puggle.browser")
    }
}
