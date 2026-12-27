import Foundation
import Network
import Testing

/// A small local HTTP server: `/file` is an attachment, `/slow` never ends, everything
/// else is an HTML page.
final class TestServer: Sendable {
    private let listener: NWListener
    private static let queue = DispatchQueue(label: "TestServer")

    init() async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        self.listener = listener
        listener.newConnectionHandler = { connection in
            connection.start(queue: Self.queue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                let request = String(decoding: data ?? Data(), as: UTF8.self)
                let path = request.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
                connection.send(content: Data(Self.response(to: path, request: request).utf8), completion: .contentProcessed { _ in
                    if path != "/slow" { connection.cancel() }
                })
            }
        }
        listener.start(queue: Self.queue)
        for _ in 0..<100 where (listener.port?.rawValue ?? 0) == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    deinit { listener.cancel() }

    func url(_ path: String) -> URL {
        URL(string: "http://127.0.0.1:\(listener.port?.rawValue ?? 0)\(path)")!
    }

    private static func response(to path: String, request: String) -> String {
        let attachment = "Content-Type: text/plain\r\nContent-Disposition: attachment; filename=\"note.txt\"\r\n"
        switch path {
        case "/file":
            return "HTTP/1.1 200 OK\r\n\(attachment)Content-Length: 7\r\nConnection: close\r\n\r\ncontent"
        case "/slow":
            return "HTTP/1.1 200 OK\r\n\(attachment)Content-Length: 1000000\r\n\r\n"
                + String(repeating: "x", count: 20_000)
        case "/protected" where !request.contains("Basic \(Data("ana:secret".utf8).base64EncodedString())"):
            return "HTTP/1.1 401 Unauthorized\r\nWWW-Authenticate: Basic realm=\"Zone\"\r\n"
                + "Content-Length: 0\r\nConnection: close\r\n\r\n"
        case "/icon.svg":
            let body = "<svg xmlns='http://www.w3.org/2000/svg' width='32' height='32'>"
                + "<rect width='32' height='32' fill='#ff0000'/></svg>"
            return "HTTP/1.1 200 OK\r\nContent-Type: image/svg+xml\r\n"
                + "Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        case "/favicon.ico":
            return "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        default:
            let icon = path == "/icon" ? "<link rel='shortcut icon' href='/icon.svg'>" : ""
            let body = "\(icon)<title>Page \(path)</title><a href='/file' target='_blank'>x</a>"
            return "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(body.utf8.count)\r\n"
                + "Connection: close\r\n\r\n\(body)"
        }
    }
}

/// Waits for a condition to become true, for at most eight seconds.
@MainActor
func wait(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
    for _ in 0..<400 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
    try #require(condition(), sourceLocation: sourceLocation)
}
