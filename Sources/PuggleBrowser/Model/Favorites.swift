import AppKit
import Observation

struct Favorite: Codable, Identifiable, Equatable {
    var id = UUID()
    let url: URL
    var title: String
    var icon: Data?
}

/// The sites kept at the top of the sidebar.
@MainActor
@Observable
final class Favorites {
    private(set) var items: [Favorite] {
        didSet { file?.save(items) }
    }

    @ObservationIgnored private let file: PrivateFile<[Favorite]>?
    @ObservationIgnored private var images: [Favorite.ID: NSImage] = [:]

    /// Without a file, favorites are not saved.
    init(fileURL: URL? = nil) {
        file = fileURL.map(PrivateFile.init(fileURL:))
        items = file?.load() ?? []
    }

    func favorite(for url: URL?) -> Favorite? {
        items.first { $0.url == url }
    }

    func add(url: URL, title: String, icon: SiteIcon?) {
        guard favorite(for: url) == nil else { return }
        items.append(Favorite(url: url, title: title, icon: icon?.png))
    }

    /// Completes a favorite added before its page had loaded, without changing what it already has.
    func complete(url: URL, title: String? = nil, icon: SiteIcon? = nil) {
        guard let index = items.firstIndex(where: { $0.url == url }) else { return }
        var favorite = items[index]
        if let title, !title.isEmpty, favorite.title == url.displayHost { favorite.title = title }
        if favorite.icon == nil { favorite.icon = icon?.png }
        if favorite != items[index] { items[index] = favorite }
    }

    func remove(id: Favorite.ID) {
        items.removeAll { $0.id == id }
        images[id] = nil
    }

    /// Drops a favorite in the place of another. False if the identifier is unknown.
    func move(id: Favorite.ID, to target: Favorite.ID) -> Bool {
        items.move(id: id, to: target)
    }

    func image(for favorite: Favorite) -> NSImage? {
        if let image = images[favorite.id] { return image }
        let image = favorite.icon.flatMap(SiteIcon.init(data:))?.image
        images[favorite.id] = image
        return image
    }
}

extension Array where Element: Identifiable {
    /// Moves an element to the place of another. False if an identifier is unknown.
    mutating func move(id: Element.ID, to target: Element.ID) -> Bool {
        guard let source = firstIndex(where: { $0.id == id }),
              let destination = firstIndex(where: { $0.id == target })
        else { return false }
        insert(remove(at: source), at: destination)
        return true
    }
}
