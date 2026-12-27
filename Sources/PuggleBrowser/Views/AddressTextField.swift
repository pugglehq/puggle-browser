import AppKit
import SwiftUI

/// A bridge to `NSTextField`: in a toolbar, `FocusState` cannot give
/// the focus from code, which ⌘L needs.
struct AddressTextField: NSViewRepresentable {
    let restingText: String
    let editingText: String
    let fontSize: CGFloat
    /// Every new value gives the field the focus.
    let focusRequest: Int?
    @Binding var isFocused: Bool
    let suggestionsInset: CGFloat
    let browser: Browser
    /// Shown in the page, it replaces the window of suggestions.
    let palette: Palette?
    let onChoose: (Palette.Row.Action) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> SelectAllTextField {
        let field = SelectAllTextField()
        field.delegate = context.coordinator
        field.onFocus = { [weak coordinator = context.coordinator] in coordinator?.beginEditing($0) }
        field.stringValue = restingText
        field.placeholderString = "Address or Search"
        field.font = .systemFont(ofSize: fontSize)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: SelectAllTextField, context: Context) {
        let coordinator = context.coordinator
        let isRequested = focusRequest != nil && coordinator.parent.focusRequest != focusRequest
        coordinator.parent = self
        // At rest, the address steps back behind the title.
        field.textColor = NSColor(isFocused || palette != nil ? Theme.ink : Theme.ink3)

        // A page that loads must not overwrite what is being typed.
        if field.currentEditor() == nil { field.stringValue = restingText }
        if isRequested {
            // After the current update, since taking the focus changes SwiftUI's state.
            Task { field.focus() }
        }
    }

    static func dismantleNSView(_ field: SelectAllTextField, coordinator: Coordinator) {
        coordinator.panel.hide()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: AddressTextField
        let panel = SuggestionPanel()
        private let palette: Palette

        init(_ parent: AddressTextField) {
            self.parent = parent
            palette = parent.palette ?? Palette(browser: parent.browser, isPrivate: false)
        }

        func beginEditing(_ field: NSTextField) {
            field.stringValue = parent.editingText
            parent.isFocused = true
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            palette.input = field.stringValue
            guard parent.palette == nil else { return }
            panel.show(palette, below: field, leadingInset: parent.suggestionsInset) { [weak self, weak field] in
                self?.choose($0, from: field)
            }
        }

        private func choose(_ action: Palette.Row.Action, from control: NSControl?) {
            // Gives the focus back first: the page that should take it is not always shown.
            control?.window?.makeFirstResponder(nil)
            parent.onChoose(action)
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            panel.hide()
            (notification.object as? NSTextField)?.stringValue = parent.restingText
            parent.isFocused = false
            palette.input = ""
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            let isInPage = parent.palette != nil
            let showsList = isInPage || panel.isVisible
            switch selector {
            case #selector(NSResponder.insertNewline):
                if let row = palette.selection {
                    choose(row.action, from: control)
                } else if textView.string.contains(where: { !$0.isWhitespace }) {
                    choose(.submit(textView.string), from: control)
                }
            case #selector(NSResponder.moveDown) where showsList:
                palette.moveSelection(by: 1)
            case #selector(NSResponder.moveUp) where showsList:
                palette.moveSelection(by: -1)
            case #selector(NSResponder.cancelOperation) where isInPage && !textView.string.isEmpty:
                textView.string = ""
                palette.input = ""
            case #selector(NSResponder.cancelOperation) where panel.isVisible:
                panel.hide()
                palette.input = ""
            case #selector(NSResponder.cancelOperation):
                control.window?.makeFirstResponder(nil)
                parent.onCancel()
            default:
                return false
            }
            return true
        }
    }
}

/// Selects all its content when it takes the focus, from the keyboard as from the mouse.
final class SelectAllTextField: NSTextField {
    var onFocus: ((NSTextField) -> Void)?

    /// A focus asked for before the field was in a window, honored when it gets there.
    private var isFocusPending = false

    func focus() {
        guard let window else {
            isFocusPending = true
            return
        }
        isFocusPending = false
        if currentEditor() == nil { window.makeFirstResponder(self) }
        currentEditor()?.selectAll(nil)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Outside of the current update, since taking the focus changes SwiftUI's state.
        if window != nil, isFocusPending { Task { focus() } }
    }

    override func becomeFirstResponder() -> Bool {
        onFocus?(self)
        return super.becomeFirstResponder()
    }

    override func mouseDown(with event: NSEvent) {
        // Once editing, clicks go to the text editor and place the cursor.
        if currentEditor() == nil { focus() } else { super.mouseDown(with: event) }
    }
}
