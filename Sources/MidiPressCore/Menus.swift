import ApplicationServices
import Carbon.HIToolbox
import Foundation

/// One command in an app's menu bar, as read through Accessibility.
public struct MenuItemInfo: Hashable, Sendable {
    /// Menu titles from the menu bar down to the command.
    public var path: [String]
    public var shortcut: Shortcut?
    public var isEnabled: Bool

    public init(path: [String], shortcut: Shortcut? = nil, isEnabled: Bool = true) {
        self.path = path
        self.shortcut = shortcut
        self.isEnabled = isEnabled
    }
}

/// Menu titles are compared loosely, so a command is still found when an app writes "Bounce..." instead of
/// "Bounce…" or changes the case.
public enum MenuTitle {
    public static func normalized(_ title: String) -> String {
        var text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("…") || text.hasSuffix(".") { text.removeLast() }
        return text.trimmingCharacters(in: .whitespaces).lowercased()
    }

    public static func matches(_ a: String, _ b: String) -> Bool { normalized(a) == normalized(b) }

    public static func matches(_ a: [String], _ b: [String]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { matches($0, $1) }
    }
}

/// Turns a menu item's key equivalent, as Accessibility reports it, into a shortcut MidiPress can press.
public enum MenuShortcut {
    // kAXMenuItemModifier… bits: none means ⌘ alone.
    static let shiftBit = 1 << 0, optionBit = 1 << 1, controlBit = 1 << 2, noCommandBit = 1 << 3

    /// `character` is the key equivalent (empty when there is none), `glyph` a Carbon menu glyph for keys without a
    /// character (arrows, F-keys), `virtualKey` a key code some apps give instead.
    public static func shortcut(character: String?, virtualKey: Int?, glyph: Int?, modifiers: Int?) -> Shortcut? {
        let code: UInt16?
        if let character, !character.isEmpty {
            code = KeyCatalog.keyCode(forCharacter: character)
        } else if let glyph, glyph > 0 {
            code = keyCode(forGlyph: glyph)
        } else if let virtualKey, virtualKey > 0 {
            code = UInt16(truncatingIfNeeded: virtualKey)
        } else {
            code = nil
        }
        guard let code else { return nil }
        let bits = modifiers ?? 0
        var result = Modifiers()
        if bits & controlBit != 0 { result.insert(.control) }
        if bits & optionBit != 0 { result.insert(.option) }
        if bits & shiftBit != 0 { result.insert(.shift) }
        if bits & noCommandBit == 0 { result.insert(.command) }
        return Shortcut(keyCode: code, modifiers: result)
    }

    /// Carbon's menu glyphs (HIToolbox `kMenu…Glyph`) for keys that have no character.
    static func keyCode(forGlyph glyph: Int) -> UInt16? {
        let code: Int?
        switch glyph {
        case 0x02, 0x03: code = kVK_Tab
        case 0x04: code = kVK_ANSI_KeypadEnter
        case 0x09: code = kVK_Space
        case 0x0A: code = kVK_ForwardDelete
        case 0x0B, 0x0C, 0x0D: code = kVK_Return
        case 0x17: code = kVK_Delete
        case 0x1B: code = kVK_Escape
        case 0x1C: code = kVK_ANSI_KeypadClear
        case 0x62: code = kVK_PageUp
        case 0x64: code = kVK_LeftArrow
        case 0x65: code = kVK_RightArrow
        case 0x66: code = kVK_Home
        case 0x67: code = kVK_Help
        case 0x68: code = kVK_UpArrow
        case 0x69: code = kVK_End
        case 0x6A: code = kVK_DownArrow
        case 0x6B: code = kVK_PageDown
        case 0x6F...0x7A: code = functionKeys[glyph - 0x6F]       // F1–F12
        case 0x87...0x89: code = functionKeys[12 + glyph - 0x87]  // F13–F15
        case 0x8F...0x92: code = functionKeys[15 + glyph - 0x8F]  // F16–F19
        default: code = nil
        }
        return code.map { UInt16($0) }
    }

    static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13,
        kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
}

extension KeyCatalog {
    /// The key that types `character` (a menu's key equivalent): keys like Return and the arrows by their control
    /// or function-key character, the others through the current keyboard layout (or a US layout when it can't be
    /// read on this thread).
    public static func keyCode(forCharacter character: String) -> UInt16? {
        guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else { return nil }
        let fixed: Int?
        switch scalar.value {
        case 0x0D: fixed = kVK_Return
        case 0x03: fixed = kVK_ANSI_KeypadEnter
        case 0x09, 0x19: fixed = kVK_Tab
        case 0x20: fixed = kVK_Space
        case 0x08, 0x7F: fixed = kVK_Delete
        case 0x1B: fixed = kVK_Escape
        case 0xF700: fixed = kVK_UpArrow
        case 0xF701: fixed = kVK_DownArrow
        case 0xF702: fixed = kVK_LeftArrow
        case 0xF703: fixed = kVK_RightArrow
        case 0xF704...0xF717: fixed = MenuShortcut.functionKeys[Int(scalar.value - 0xF704)]  // F1–F20
        case 0xF728: fixed = kVK_ForwardDelete
        case 0xF729: fixed = kVK_Home
        case 0xF72B: fixed = kVK_End
        case 0xF72C: fixed = kVK_PageUp
        case 0xF72D: fixed = kVK_PageDown
        case 0xF746: fixed = kVK_Help
        default: fixed = nil
        }
        if let fixed { return UInt16(fixed) }
        let wanted = character.uppercased()
        if let key = keys.first(where: { $0.fixedName == nil && layoutCharacter(for: $0.code) == wanted }) { return key.code }
        return usLayout[wanted].map { UInt16($0) }
    }

    static let usLayout: [String: Int] = [
        "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E, "F": kVK_ANSI_F,
        "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J, "K": kVK_ANSI_K, "L": kVK_ANSI_L,
        "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O, "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R,
        "S": kVK_ANSI_S, "T": kVK_ANSI_T, "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X,
        "Y": kVK_ANSI_Y, "Z": kVK_ANSI_Z, "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3,
        "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket,
        "\\": kVK_ANSI_Backslash, ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, ",": kVK_ANSI_Comma,
        ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash, "`": kVK_ANSI_Grave,
    ]
}

/// Reads and clicks other apps' menu bars through Accessibility (the same permission that lets MidiPress press
/// keys). Safe to call from any thread; each call talks to the app, so keep it off the main thread for big menus.
public enum MenuReader {
    public enum Failure: Error, Hashable, Sendable {
        /// MidiPress isn't allowed under Accessibility.
        case notTrusted
        /// The app has no menu bar MidiPress can read (or didn't answer).
        case noMenuBar
    }

    /// Submenus macOS fills in for every app (and that are slow to read); their commands aren't the app's own.
    static let skippedSubmenus: Set<String> = ["services"]

    /// Every command in the app's menus (items without a submenu), in menu order, skipping the Apple menu,
    /// separators and Services.
    public static func commands(pid: pid_t) -> Result<[MenuItemInfo], Failure> {
        guard AXIsProcessTrusted() else { return .failure(.notTrusted) }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 3)
        guard let bar: AXUIElement = attribute(app, kAXMenuBarAttribute) else { return .failure(.noMenuBar) }
        var result: [MenuItemInfo] = []
        let barItems: [AXUIElement] = attribute(bar, kAXChildrenAttribute) ?? []
        for barItem in barItems.dropFirst() {  // the Apple menu belongs to macOS
            guard let title: String = attribute(barItem, kAXTitleAttribute), !title.isEmpty else { continue }
            for menu in (attribute(barItem, kAXChildrenAttribute) as [AXUIElement]?) ?? [] {
                collect(menu, path: [title], into: &result)
            }
        }
        return .success(result)
    }

    /// The menu item at `path` (titles matched loosely) and what it looks like now, or nil if it isn't there.
    public static func find(_ path: [String], pid: pid_t) -> (item: AXUIElement, info: MenuItemInfo)? {
        guard !path.isEmpty, AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 2)
        guard let bar: AXUIElement = attribute(app, kAXMenuBarAttribute) else { return nil }
        var level: [AXUIElement] = attribute(bar, kAXChildrenAttribute) ?? []
        var found: AXUIElement?
        for (index, title) in path.enumerated() {
            guard let match = level.first(where: { MenuTitle.matches((attribute($0, kAXTitleAttribute) as String?) ?? "", title) })
            else { return nil }
            found = match
            if index < path.count - 1 {
                // A menu bar item, or an item with a submenu, holds one menu whose children are the next level.
                let menus: [AXUIElement] = attribute(match, kAXChildrenAttribute) ?? []
                level = menus.flatMap { (attribute($0, kAXChildrenAttribute) as [AXUIElement]?) ?? [] }
            }
        }
        guard let found else { return nil }
        let values = itemValues(found)
        return (found, MenuItemInfo(path: path, shortcut: values.shortcut, isEnabled: values.isEnabled))
    }

    /// Clicks a menu item, as choosing it with the mouse would.
    public static func press(_ item: AXUIElement) -> Bool {
        AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
    }

    // MARK: Reading

    private static func collect(_ menu: AXUIElement, path: [String], into result: inout [MenuItemInfo]) {
        guard path.count <= 5, result.count < 5000 else { return }
        for item in (attribute(menu, kAXChildrenAttribute) as [AXUIElement]?) ?? [] {
            let values = itemValues(item)
            guard !values.title.isEmpty else { continue }  // separators
            if !values.submenus.isEmpty {
                guard !skippedSubmenus.contains(MenuTitle.normalized(values.title)) else { continue }
                for submenu in values.submenus { collect(submenu, path: path + [values.title], into: &result) }
            } else {
                result.append(MenuItemInfo(path: path + [values.title], shortcut: values.shortcut, isEnabled: values.isEnabled))
            }
        }
    }

    private static let itemAttributes = [
        kAXTitleAttribute, kAXEnabledAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdVirtualKeyAttribute,
        kAXMenuItemCmdGlyphAttribute, kAXMenuItemCmdModifiersAttribute, kAXChildrenAttribute,
    ] as CFArray

    /// One round trip for everything about an item (missing attributes come back as errors and read as nil).
    private static func itemValues(_ item: AXUIElement) -> (title: String, isEnabled: Bool, shortcut: Shortcut?, submenus: [AXUIElement]) {
        var raw: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(item, itemAttributes, AXCopyMultipleAttributeOptions(rawValue: 0), &raw) == .success,
              let values = raw as? [Any], values.count == 7
        else { return ("", false, nil, []) }
        let shortcut = MenuShortcut.shortcut(character: values[2] as? String, virtualKey: values[3] as? Int,
                                             glyph: values[4] as? Int, modifiers: values[5] as? Int)
        return (values[0] as? String ?? "", values[1] as? Bool ?? true, shortcut, values[6] as? [AXUIElement] ?? [])
    }

    private static func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
}
