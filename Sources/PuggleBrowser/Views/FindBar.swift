import SwiftUI

/// Search in the page: Return goes to the next result, Escape closes.
struct FindBar: View {
    @Bindable var search: PageSearch

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Icon(.search, size: 14).foregroundStyle(Theme.ink3)
            TextField("Find in Page", text: $search.query)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onSubmit { search.find() }
                .frame(width: 190)
            if search.hasMatch == false {
                Text("No Results").font(.caption).foregroundStyle(Theme.ink2)
            }
            HStack(spacing: 0) {
                ChromeButton(title: "Previous Result", icon: .up) { search.find(backwards: true) }
                    .disabled(search.hasMatch != true)
                ChromeButton(title: "Next Result", icon: .down) { search.find() }
                    .disabled(search.hasMatch != true)
                ChromeButton(title: "Close Search", icon: .close, action: search.dismiss)
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 4)
        .frame(height: 36)
        .floating(radius: 11)
        .padding(10)
        .onExitCommand(perform: search.dismiss)
        .onChange(of: search.focusRequest, initial: true) {
            // After the field is in place, and the focus the page gets when it is shown.
            Task { isFocused = true }
        }
    }
}
