import SwiftUI

/// The page of a blank tab: the field, then places to go from there.
struct StartPage: View {
    let tab: BrowserTab

    @Environment(Browser.self) private var browser
    @State private var palette: Palette

    init(tab: BrowserTab, browser: Browser) {
        self.tab = tab
        _palette = State(initialValue: Palette(browser: browser, isPrivate: tab.isPrivate))
    }

    var body: some View {
        VStack(spacing: 0) {
            // In a small window, the room goes to the results.
            ViewThatFits(in: .vertical) {
                heading.frame(minHeight: 200)
                Color.clear.frame(height: 24)
            }
            .containerRelativeFrame(.vertical) { height, _ in height > 560 ? height * 0.36 : 24 }
            field
            results.padding(.top, 14)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { browser.focusAddressField() }
    }

    private var heading: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Mascot().frame(width: 64)
            Text(tab.isPrivate ? "Private Browsing" : "Where to?")
                .font(.system(size: 30, weight: .semibold))
                .tracking(-0.8)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.bottom, 26)
    }

    private var field: some View {
        HStack(spacing: 10) {
            AddressField(tab: tab, fontSize: 15, palette: palette)
            let row = palette.selection
            Button { if let row { browser.perform(row.action) } } label: {
                Icon(.send)
                    .foregroundStyle(row == nil ? Theme.ink3 : Theme.card)
                    .frame(width: 28, height: 28)
                    .background(row == nil ? Theme.hover : Theme.ink, in: .circle)
            }
            .buttonStyle(.plain)
            .disabled(row == nil)
            .accessibilityLabel("Open")
        }
        .padding(EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 12))
        .frame(height: 54)
        .floating(radius: 16)
    }

    @ViewBuilder
    private var results: some View {
        let sections = palette.sections
        if !sections.isEmpty {
            PaletteList(palette: palette, sections: sections) { browser.perform($0.action) }
        } else if tab.isPrivate {
            Text("No history and no cookies are kept. Sites and your network can still see your visit.")
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
    }
}
