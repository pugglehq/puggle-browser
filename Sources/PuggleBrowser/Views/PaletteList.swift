import SwiftUI

/// The rows of the palette. The selection follows the keyboard; the pointer does not change it, so
/// Return never opens a page that happened to pass under it.
struct PaletteList: View {
    let palette: Palette
    let sections: [Palette.Section]
    let onChoose: (Palette.Row) -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            rows
            ScrollViewReader { scroller in
                ScrollView { rows }
                    .scrollIndicators(.never)
                    .onChange(of: palette.selectedID) { _, id in scroller.scrollTo(id) }
            }
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sections) { section in
                if let title = section.title {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.ink3)
                        .padding(EdgeInsets(top: 12, leading: 12, bottom: 4, trailing: 12))
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(section.rows) { row in
                    PaletteRow(row: row, palette: palette) { onChoose(row) }
                }
            }
        }
        .padding(.bottom, 12)
    }
}

private struct PaletteRow: View {
    let row: Palette.Row
    let palette: Palette
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        let isSelected = palette.selectedID == row.id

        Button(action: action) {
            HStack(spacing: 12) {
                if let site = row.site {
                    SiteBadge(url: site)
                } else {
                    Tile(side: 22) { Icon(.search, size: 13) }
                }
                Text(row.title).lineLimit(1)
                Spacer(minLength: 12)
                Text(row.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(isSelected || isHovered ? Theme.hover : .clear, in: .rect(cornerRadius: 9))
            .overlay { if isSelected { RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line) } }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A site's icon, or its initial.
struct SiteBadge: View {
    let url: URL

    @Environment(Browser.self) private var browser

    var body: some View {
        Tile(side: 22) {
            if let icon = browser.icon(for: url) {
                Image(nsImage: icon.image)
                    .resizable()
                    .frame(width: 15, height: 15)
                    .clipShape(.rect(cornerRadius: 3))
            } else {
                Text((url.displayHost ?? "?").prefix(1).uppercased())
            }
        }
    }
}
