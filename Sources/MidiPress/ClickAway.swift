import AppKit

/// Clicking outside a text field ends its editing. AppKit only moves the focus when the click lands on something that
/// takes it, and a form's rows, labels, steppers and buttons don't, so a number field would keep its focus ring and
/// swallow the next keys. The typed value is committed first, so a stepper clicked next counts on from it.
@MainActor
enum ClickAway {
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            MainActor.assumeIsolated { endEditing(for: event) }
            return event
        }
    }

    private static func endEditing(for event: NSEvent) {
        // Sheets keep their focus: the command picker's search field stays ready while its list is clicked.
        guard let window = event.window, window.sheetParent == nil,
              let editor = window.firstResponder as? NSTextView, editor.isFieldEditor,
              let field = editor.delegate as? NSView,
              !field.bounds.contains(field.convert(event.locationInWindow, from: nil)) else { return }
        window.makeFirstResponder(nil)
    }
}
