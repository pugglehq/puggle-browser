import AppKit
import WebKit

/// A site's icon, brought down to a small picture.
struct SiteIcon {
    let image: NSImage
    let png: Data

    private static let side = 64
    private static let maximumBytes = 1_000_000
    private static let maximumPixels = 4096

    /// Reads or shrinks a picture, from the disk or from a site (PNG, ICO, SVG…).
    init?(data: Data) {
        guard let source = NSImage(data: data), source.size.width > 0, source.size.height > 0,
            source.representations.allSatisfy({ max($0.pixelsWide, $0.pixelsHigh) <= Self.maximumPixels }),
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Self.side, pixelsHigh: Self.side,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)
        else { return nil }

        let scale = CGFloat(Self.side) / max(source.size.width, source.size.height)
        let size = NSSize(width: source.size.width * scale, height: source.size.height * scale)
        let origin = NSPoint(x: (CGFloat(Self.side) - size.width) / 2, y: (CGFloat(Self.side) - size.height) / 2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        source.draw(in: NSRect(origin: origin, size: size))
        NSGraphicsContext.restoreGraphicsState()

        guard let png = bitmap.representation(using: .png, properties: [:]) else { return nil }
        self.png = png
        image = NSImage(size: NSSize(width: Self.side, height: Self.side))
        image.addRepresentation(bitmap)
    }

    /// Looks for the icon of the page on screen. The site itself is asked for it, without cookies.
    @MainActor
    static func load(from webView: WKWebView) async -> SiteIcon? {
        // An isolated world: the page cannot tamper with the search.
        let result = try? await webView.callAsyncJavaScript(
            findScript, arguments: [:], in: nil, contentWorld: .defaultClient
        )
        for address in (result as? [String] ?? []).prefix(4) {
            if Task.isCancelled { return nil }
            guard let url = URL(string: address), let data = await download(url) else { continue }
            if let icon = SiteIcon(data: data) { return icon }
        }
        return nil
    }

    /// The icons announced, from the best fit to the worst, then the usual address.
    private static let findScript = """
        const wanted = 64;
        const score = link => {
            if (link.type === "image/svg+xml" || link.sizes.contains("any")) return 0;
            const size = Math.max(0, ...[...link.sizes].map(value => parseInt(value) || 0));
            if (size === 0) return 500;
            return size >= wanted ? size - wanted : 1000 - size;
        };
        const icons = [...document.querySelectorAll('link[rel~="icon" i][href]')]
            .filter(link => !link.media || matchMedia(link.media).matches)
            .sort((a, b) => score(a) - score(b))
            .slice(0, 3)
            .map(link => link.href);
        return [...icons, new URL("/favicon.ico", location.href).href];
        """

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration)
    }()

    private static func download(_ url: URL) async -> Data? {
        guard let scheme = url.scheme?.lowercased(), ["http", "https", "data"].contains(scheme),
            let (bytes, response) = try? await session.bytes(from: url)
        else { return nil }
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 { return nil }

        var data = Data()
        do {
            for try await byte in bytes {
                data.append(byte)
                if data.count > maximumBytes { return nil }
            }
        } catch {
            return nil
        }
        return data
    }
}
