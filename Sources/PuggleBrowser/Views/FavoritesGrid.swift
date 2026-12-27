import SwiftUI

/// The favorites, as tiles.
struct FavoritesGrid: View {
    @Environment(Browser.self) private var browser

    /// At most four tiles in a row, which share the width.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: min(browser.favorites.items.count, 4))
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(browser.favorites.items) { tile(for: $0) }
        }
    }

    private func tile(for favorite: Favorite) -> some View {
        Button { browser.open(favorite) } label: {
            icon(for: favorite)
                .frame(width: 20, height: 20)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .surface(Theme.raised, radius: 10)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(favorite.title)
        .accessibilityLabel(favorite.title)
        .contextMenu {
            Button("Remove from Favorites") { browser.favorites.remove(id: favorite.id) }
        }
        .draggable(favorite.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap(UUID.init) else { return false }
            return browser.dropOnFavorite(id: id, target: favorite.id)
        }
    }

    @ViewBuilder
    private func icon(for favorite: Favorite) -> some View {
        if let image = browser.favorites.image(for: favorite) {
            Image(nsImage: image).resizable().clipShape(.rect(cornerRadius: 4))
        } else {
            Text(String(favorite.url.displayHost?.first ?? "?").uppercased()).fontWeight(.semibold)
        }
    }
}
