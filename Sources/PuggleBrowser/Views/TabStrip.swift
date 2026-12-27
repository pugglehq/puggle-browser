import SwiftUI

/// The tabs at the top, right of the window's buttons.
struct TabStrip: View {
    @Environment(Browser.self) private var browser

    private static let tabWidth: ClosedRange<CGFloat> = 110...220

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { scroller in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(browser.tabs) { tab in
                            TabItem(tab: tab)
                                // The tabs share the width, then scroll.
                                .containerRelativeFrame(.horizontal) { width, _ in
                                    let share = width / CGFloat(browser.tabs.count)
                                    return min(max(share, Self.tabWidth.lowerBound), Self.tabWidth.upperBound)
                                }
                        }
                    }
                    .background(Theme.hover, in: .capsule)
                }
                .scrollIndicators(.never)
                .onChange(of: browser.selectedTab.id, initial: true) { _, id in
                    scroller.scrollTo(id)
                }
            }
            .frame(height: 32)
            .clipShape(.capsule)
            NewTabButton()
        }
        .padding(.leading, Chrome.windowButtonsWidth + 6)
        .frame(height: Chrome.rowHeight)
    }
}

struct NewTabButton: View {
    @Environment(Browser.self) private var browser

    var body: some View {
        ChromeButton(title: "New Tab", icon: .plus) { browser.openTab() }
            .contextMenu { Button("New Private Tab", action: browser.openPrivateTab) }
    }
}
