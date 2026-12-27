import SwiftUI

enum Position: String, CaseIterable, Identifiable {
    case sidebar, top

    var id: Self { self }
    var title: String { self == .sidebar ? "Sidebar" : "Top" }
}

/// The window's layout, kept from one launch to the next.
struct LayoutPreferences: DynamicProperty {
    @AppStorage("tabPosition") var tabs = Position.sidebar
    @AppStorage("addressPosition") var address = Position.top
    @AppStorage("sidebarHidden") var isSidebarHidden = false
    @AppStorage("sidebarWidth") var sidebarWidth = 236.0

    var clampedSidebarWidth: Double { Self.clamp(sidebarWidth) }

    static func clamp(_ width: Double) -> Double { min(max(width, 190), 380) }
}

/// The two layout choices, shared by Settings and the View menu.
struct LayoutPickers: View {
    private var layout = LayoutPreferences()

    var body: some View {
        Picker("Tabs", selection: layout.$tabs) {
            ForEach(Position.allCases) { Text($0.title) }
        }
        Picker("Address Bar", selection: layout.$address) {
            // "Top" comes first: it is the usual place.
            ForEach(Position.allCases.reversed()) { Text($0.title) }
        }
        // Without tabs on the side there is no sidebar.
        .disabled(layout.tabs == .top)
    }
}
