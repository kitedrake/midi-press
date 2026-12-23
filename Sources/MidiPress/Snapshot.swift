import AppKit
import MidiPressCore
import SwiftUI

/// A made-up setup for screenshots and demos: no MIDI is opened, no keys are pressed, nothing is saved.
enum Demo {
    static let logic = AppRef(bundleID: "com.apple.logic10", name: "Logic Pro")
    static let finalCut = AppRef(bundleID: "com.apple.FinalCut", name: "Final Cut Pro")
    static let notes = AppRef(bundleID: "com.apple.Notes", name: "Notes")
    static let runningApps = [logic, finalCut, notes, AppRef(bundleID: "com.apple.Safari", name: "Safari")]
    /// Screenshots draw symbols instead of the real Mac's app icons.
    static let appSymbols = [
        logic.bundleID: "waveform", finalCut.bundleID: "film", notes.bundleID: "note.text", "com.apple.Safari": "safari",
    ]

    static let trackInPlace = MenuCommand(app: logic, path: ["File", "Bounce", "Track in Place…"])

    /// A made-up menu bar for the command picker's screenshot.
    static let menus: [String: [MenuItemInfo]] = {
        func item(_ path: String, _ key: UInt16? = nil, _ modifiers: Modifiers = [.command]) -> MenuItemInfo {
            MenuItemInfo(path: path.components(separatedBy: " > "), shortcut: key.map { Shortcut(keyCode: $0, modifiers: modifiers) })
        }
        return [logic.bundleID: [
            item("File > New…", 0x2D), item("File > Open…", 0x1F), item("File > Save", 0x01),
            item("File > Bounce > Project or Section…", 0x0B), item("File > Bounce > Regions in Place…", 0x0B, [.control, .command]),
            item("File > Bounce > Track in Place…"), item("File > Export > All Tracks as Audio Files…", 0x0E, [.shift, .command]),
            item("Edit > Undo", 0x06), item("Edit > Redo", 0x06, [.shift, .command]), item("Edit > Split Regions at Playhead", 0x11),
            item("Edit > Join Regions", 0x26), item("Edit > Select All", 0x00),
            item("Track > New Tracks…", 0x2D, [.option, .command]), item("Track > Delete Track", 0x33), item("Track > Freeze Track"),
            item("Navigate > Set Locators by Selection", 0x20), item("Navigate > Go to Beginning", KeyCode.returnKey, []),
            item("Record > Record", KeyCode.r, []), item("Record > Capture as Recording", KeyCode.r, [.shift]),
            item("Window > Open Mixer", 0x13), item("Window > Open Event List", 0x1D),
        ]]
    }()

    static let launchpad = SourceRef(uniqueID: 101, name: "Pad Controller")
    static let faders = SourceRef(uniqueID: 102, name: "Fader Box")

    static let logicSet = MappingSet(name: "Logic Pro")
    static let videoSet = MappingSet(name: "Video Editing", isEnabled: false)

    static var setup: Setup {
        Setup(sets: [logicSet, videoSet], mappings: [
            Mapping(name: "Bounce in Place", setID: logicSet.id,
                    trigger: Trigger(kind: .controlChange, channel: 0, number: 119, value: .exactly(1), source: launchpad),
                    target: Target(app: logic, mode: .bringToFront, returnToPrevious: true),
                    steps: [.shortcut(KeyCode.b, [.control, .command]), .delay(400), .shortcut(KeyCode.returnKey)]),
            Mapping(name: "Bounce Track in Place", setID: logicSet.id,
                    trigger: Trigger(kind: .noteOn, channel: 9, number: 39, source: launchpad),
                    target: Target(app: logic, mode: .bringToFront),
                    steps: [Step(.menuCommand(trackInPlace)), .delay(300), .shortcut(KeyCode.returnKey)]),
            Mapping(name: "Zoom In", setID: logicSet.id, trigger: Trigger(kind: .controlChange, number: 20, value: .exactly(1), source: faders),
                    target: Target(app: logic), steps: [.shortcut(KeyCode.rightArrow, [.command])]),
            Mapping(name: "Zoom Out", setID: logicSet.id, trigger: Trigger(kind: .controlChange, number: 20, value: .exactly(127), source: faders),
                    target: Target(app: logic), steps: [.shortcut(KeyCode.leftArrow, [.command])]),
            Mapping(name: "Nudge Region Right ×4", setID: logicSet.id, trigger: Trigger(kind: .noteOn, channel: 9, number: 38),
                    target: Target(app: logic), steps: [.shortcut(KeyCode.rightArrow, [.option], times: 4)], stepPauseMS: 30),
            Mapping(name: "Blade at Playhead", setID: videoSet.id, trigger: Trigger(kind: .noteOn, channel: 9, number: 36),
                    target: Target(app: finalCut), steps: [.shortcut(KeyCode.b, [.command])]),
            Mapping(name: "Session Note", trigger: Trigger(kind: .programChange, number: 5),
                    target: Target(app: notes, mode: .bringToFront, returnToPrevious: true),
                    steps: [.shortcut(0x2D, [.command]), Step(.text("Take 3: keep the second chorus")), .shortcut(KeyCode.returnKey)]),
            Mapping(name: "Save Everywhere", isEnabled: false, trigger: Trigger(kind: .controlChange, number: 64, value: .between(64, 127), fire: .onEnter),
                    steps: [.shortcut(KeyCode.s, [.command])]),
        ])
    }

    static var sources: [MIDISourceInfo] {
        [MIDISourceInfo(ref: launchpad, isOffline: false), MIDISourceInfo(ref: faders, isOffline: false),
         MIDISourceInfo(ref: SourceRef(uniqueID: 103, name: "IAC Driver Bus 1"), isOffline: false)]
    }

    static func log(for setup: Setup) -> [LogLine] {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        func at(_ seconds: Double, _ kind: LogLine.Kind) -> LogLine { LogLine(date: start + seconds, kind: kind) }
        return [
            at(0.0, .midi(MIDIMessage(kind: .controlChange, channel: 0, number: 21, value: 64, source: faders), fired: [])),
            at(0.4, .midi(MIDIMessage(kind: .controlChange, channel: 0, number: 20, value: 1, source: faders), fired: ["Zoom In"])),
            at(0.41, .run(name: "Zoom In", .finished(milliseconds: 14))),
            at(1.2, .midi(MIDIMessage(kind: .controlChange, channel: 0, number: 20, value: 127, source: faders), fired: ["Zoom Out"])),
            at(1.21, .run(name: "Zoom Out", .finished(milliseconds: 13))),
            at(3.0, .midi(MIDIMessage(kind: .noteOn, channel: 9, number: 36, value: 98, source: launchpad), fired: ["Blade at Playhead"])),
            at(3.01, .run(name: "Blade at Playhead", .skipped("Final Cut Pro isn't in front"))),
            at(3.1, .midi(MIDIMessage(kind: .noteOff, channel: 9, number: 36, value: 0, source: launchpad), fired: [])),
            at(5.0, .midi(MIDIMessage(kind: .controlChange, channel: 0, number: 119, value: 1, source: launchpad), fired: ["Bounce in Place"])),
            at(5.62, .run(name: "Bounce in Place", .finished(milliseconds: 612))),
            at(5.2, .midi(MIDIMessage(kind: .controlChange, channel: 0, number: 119, value: 0, source: launchpad), fired: [])),
        ]
    }

    @MainActor static func load(into model: AppModel) {
        let setup = setup
        model.loadDemo(setup, sources: sources, log: log(for: setup))
    }
}

/// Development aid: `MIDIPRESS_SNAPSHOT=<folder>` loads the demo setup, saves PNGs of the main states, each as
/// `<state>-light.png` and `<state>-dark.png`, and quits. Needs Screen Recording permission for the terminal.
/// `MIDIPRESS_SNAPSHOT_ONLY=<state>,<state>` takes only those states and skips the waits for the others, so a retake
/// takes seconds.
enum Snapshot {
    static func runIfRequested(_ model: AppModel) {
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["MIDIPRESS_SNAPSHOT"].map({ URL(fileURLWithPath: $0, isDirectory: true) })
        else { return }
        let only = environment["MIDIPRESS_SNAPSHOT_ONLY"].map { Set($0.split(separator: ",").map(String.init)) }
        Task { @MainActor in
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            @MainActor func both(_ name: String, window: (@MainActor () -> NSWindow?)? = nil) async {
                guard only?.contains(name) ?? true else { return }
                for (appearance, suffix) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
                    NSApp.appearance = NSAppearance(named: appearance)
                    // The toolbar's and buttons' glass fades to the new appearance; sooner, shots catch it half-way.
                    try? await Task.sleep(for: .milliseconds(2200))
                    if let window = window?() ?? mainWindow { capture(window, folder, "\(name)-\(suffix)") }
                }
            }
            NSApp.activate()
            mainWindow?.makeKeyAndOrderFront(nil)
            resize(1180, 800)
            try? await Task.sleep(for: .seconds(1))
            // The toolbar misses the first change of appearance after launch: get it over with before the first shot.
            for name in [NSAppearance.Name.aqua, .darkAqua] {
                NSApp.appearance = NSAppearance(named: name)
                try? await Task.sleep(for: .milliseconds(700))
            }
            mainWindow?.makeFirstResponder(nil)  // the name field takes the focus when the window opens
            await both("mapping")  // Bounce in Place: its set, When, Where

            if let session = model.setup.mappings.first(where: { $0.name == "Session Note" }) { model.selection = session.id }
            try? await Task.sleep(for: .milliseconds(500))
            scrollEditorToEnd()  // Do: the steps, and adding another
            await both("macro")

            if let track = model.setup.mappings.first(where: { $0.name == "Bounce Track in Place" }) {
                model.selection = track.id
                await both("command")
                if only?.contains("command-picker") ?? true {
                    let regions = MenuCommand(app: Demo.logic, path: ["File", "Bounce", "Regions in Place…"])
                    model.commandPicker = CommandPickerRequest(mappingID: track.id, app: Demo.logic, current: regions)
                    try? await Task.sleep(for: .milliseconds(900))
                    await both("command-picker", window: { mainWindow?.attachedSheet })
                    model.commandPicker = nil
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }

            model.selection = model.setup.mappings[1].id
            model.learning = model.setup.mappings[1].id
            await both("learning")
            model.learning = nil

            model.selection = model.setup.mappings.first?.id
            model.isTrusted = false
            await both("no-permission")
            model.isTrusted = true

            let demo = model.setup
            model.setup = Setup()
            model.selection = nil
            await both("empty")
            model.setup = demo
            model.selection = demo.mappings.first?.id

            if let item = NSApp.mainMenu?.items.first(where: { $0.title == "Mappings" })?.submenu,
               let index = item.items.firstIndex(where: { $0.title == "MIDI Monitor" }) {
                item.performActionForItem(at: index)
                try? await Task.sleep(for: .milliseconds(800))
            }
            if let monitor = NSApp.windows.first(where: { $0.isVisible && $0.title == "MIDI Monitor" }) {
                monitor.setContentSize(NSSize(width: 700, height: 420))
                await both("monitor", window: { monitor })
                monitor.close()
            } else {
                FileHandle.standardError.write(Data("Couldn't open the MIDI Monitor for a screenshot.\n".utf8))
            }

            if only?.contains("help") ?? true {
                if let menu = NSApp.mainMenu?.items.last?.submenu, let index = menu.items.firstIndex(where: { $0.title == "MidiPress Help" }) {
                    menu.performActionForItem(at: index)
                    try? await Task.sleep(for: .milliseconds(800))
                }
                if let help = NSApp.windows.first(where: { $0.isVisible && $0.title == "MidiPress Help" }) {
                    await both("help", window: { help })
                    help.close()
                } else {
                    FileHandle.standardError.write(Data("Couldn't open the help window for a screenshot.\n".utf8))
                }
            }

            if let appMenu = NSApp.mainMenu?.items.first?.submenu,
               let index = appMenu.items.firstIndex(where: { $0.title.hasPrefix("Settings") }) {
                appMenu.performActionForItem(at: index)
            }
            try? await Task.sleep(for: .milliseconds(900))
            if let settings = NSApp.windows.first(where: { $0.isVisible && $0 != mainWindow && $0.title != "MIDI Monitor"
                && ($0.identifier?.rawValue.localizedCaseInsensitiveContains("settings") ?? false) }) {
                await both("settings", window: { settings })
                settings.close()
            } else {
                let windows = NSApp.windows.map { "\($0.title)|\($0.identifier?.rawValue ?? "-")|\($0.isVisible)" }
                FileHandle.standardError.write(Data("Couldn't open Settings for a screenshot: \(windows)\n".utf8))
            }

            mainWindow?.makeKeyAndOrderFront(nil)
            resize(860, 540)
            await both("minimum-size")
            NSApp.terminate(nil)
        }
    }

    @MainActor static func resize(_ width: CGFloat, _ height: CGFloat) {
        guard let window = mainWindow else { return }
        var frame = window.frame
        frame.origin.y += frame.height - height
        frame.size = NSSize(width: width, height: height)
        window.setFrame(frame, display: true)
    }

    @MainActor static func scrollEditorToEnd() {
        func scrollViews(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews) }
        guard let content = mainWindow?.contentView,
              let form = scrollViews(content).max(by: { $0.frame.width < $1.frame.width })?.documentView else { return }
        form.scroll(NSPoint(x: 0, y: form.isFlipped ? form.bounds.height : 0))
    }

    @MainActor static var mainWindow: NSWindow? {
        NSApp.windows.first { $0.isVisible && $0.contentView != nil && $0.title == "MidiPress" }
            ?? NSApp.windows.first { $0.isVisible && $0.contentView != nil }
    }

    @MainActor static func capture(_ window: NSWindow, _ folder: URL, _ name: String) {
        let url = folder.appendingPathComponent(name + ".png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", "\(window.windowNumber)", url.path]
        try? process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 || !FileManager.default.fileExists(atPath: url.path) {
            FileHandle.standardError.write(Data("Couldn't capture \(name): screencapture needs Screen Recording permission.\n".utf8))
        }
    }
}
