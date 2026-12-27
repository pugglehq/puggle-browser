import SwiftUI

/// One field for addresses and searches: the title and the host at rest, the whole URL while editing.
struct AddressField: View {
    let tab: BrowserTab
    var showsTitle = false
    var fontSize = NSFont.systemFontSize
    /// Replaces the floating list of suggestions, on the page of a blank tab.
    var palette: Palette?
    /// False for a secondary field, when another is already in the middle of the page.
    var takesFocusRequests = true
    var onFocusChange: (Bool) -> Void = { _ in }

    @Environment(Browser.self) private var browser
    @State private var isFocused = false

    var body: some View {
        HStack(spacing: 8) {
            if tab.isPrivate {
                Icon(.glasses)
                    .help("Private Tab")
                    .accessibilityLabel("Private Tab")
            }
            Icon(icon, size: 14).foregroundStyle(isUnsafe ? Theme.bad : Theme.ink3)
            if showsTitle && !isFocused && tab.title != tab.url?.displayHost {
                Text(tab.title)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .layoutPriority(1)
                    .onTapGesture(perform: browser.focusAddressField)
            }
            AddressTextField(
                restingText: tab.url?.displayHost ?? editingText,
                editingText: editingText,
                fontSize: fontSize,
                focusRequest: takesFocusRequests ? browser.focusRequestNumber(for: tab) : nil,
                isFocused: $isFocused,
                suggestionsInset: tab.isPrivate ? 58 : 30,
                browser: browser,
                palette: palette,
                onChoose: {
                    browser.perform($0)
                    tab.focusPage()
                },
                onCancel: tab.focusPage
            )
            .frame(minWidth: 120)
        }
        .onChange(of: isFocused) { onFocusChange(isFocused) }
    }

    private var editingText: String { tab.url?.absoluteString ?? "" }

    private var icon: IconName {
        if isFocused || tab.url == nil { return .search }
        return isUnsafe ? .unlocked : .lock
    }

    private var isUnsafe: Bool { !isFocused && tab.url != nil && !tab.isSecure }
}
