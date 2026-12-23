import Carbon.HIToolbox
import XCTest
@testable import MidiPressCore

final class MenuShortcutTests: XCTestCase {
    func shortcut(_ character: String?, glyph: Int? = nil, virtualKey: Int? = nil, _ modifiers: Int? = 0) -> Shortcut? {
        MenuShortcut.shortcut(character: character, virtualKey: virtualKey, glyph: glyph, modifiers: modifiers)
    }

    func testReadsKeyEquivalentsAsAccessibilityReportsThem() {
        // Modifier bits: none means ⌘ alone; 1 shift, 2 option, 4 control, 8 "no ⌘".
        XCTAssertEqual(shortcut("B"), Shortcut(keyCode: KeyCode.b, modifiers: [.command]))
        XCTAssertEqual(shortcut("b", 1 | 4), Shortcut(keyCode: KeyCode.b, modifiers: [.control, .shift, .command]))
        XCTAssertEqual(shortcut("B", 8), Shortcut(keyCode: KeyCode.b))
        XCTAssertEqual(shortcut("\u{F703}", 2), Shortcut(keyCode: KeyCode.rightArrow, modifiers: [.option, .command]))
        XCTAssertEqual(shortcut("\r", 8), Shortcut(keyCode: KeyCode.returnKey))
        // Keys without a character come as Carbon menu glyphs, or as a key code.
        XCTAssertEqual(shortcut("", glyph: 0x64, 8), Shortcut(keyCode: KeyCode.leftArrow))
        XCTAssertEqual(shortcut(nil, glyph: 0x17), Shortcut(keyCode: UInt16(kVK_Delete), modifiers: [.command]))
        XCTAssertEqual(shortcut(nil, glyph: 0x6F, 8), Shortcut(keyCode: UInt16(kVK_F1)))
        XCTAssertEqual(shortcut(nil, glyph: 0x87, 8), Shortcut(keyCode: UInt16(kVK_F13)))
        XCTAssertEqual(shortcut(nil, glyph: 0x92, 8), Shortcut(keyCode: UInt16(kVK_F19)))
        XCTAssertEqual(shortcut("", virtualKey: kVK_F5, 8), Shortcut(keyCode: UInt16(kVK_F5)))
        XCTAssertEqual(shortcut("\u{F708}", 8), Shortcut(keyCode: UInt16(kVK_F5)))
        // No key equivalent at all: no shortcut.
        XCTAssertNil(shortcut(""))
        XCTAssertNil(shortcut(nil, glyph: 0, virtualKey: nil, nil))
    }

    func testTitlesMatchLoosely() {
        XCTAssertTrue(MenuTitle.matches("Regions in Place…", "regions in place..."))
        XCTAssertTrue(MenuTitle.matches(" Open Mixer ", "Open Mixer"))
        XCTAssertFalse(MenuTitle.matches("Bounce", "Bounce in Place"))
        XCTAssertTrue(MenuTitle.matches(["File", "Bounce…"], ["file", "Bounce"]))
        XCTAssertFalse(MenuTitle.matches(["File", "Bounce"], ["File"]))
    }
}

final class MenuCommandRunTests: XCTestCase {
    let regions = ["File", "Bounce", "Regions in Place…"]
    let trackInPlace = ["File", "Bounce", "Track in Place…"]

    func output(front: RunningApp? = FakeOutput.logic) -> FakeOutput {
        let output = FakeOutput(front: front)
        output.menus["com.apple.logic10"] = [
            MenuItemInfo(path: regions, shortcut: Shortcut(keyCode: KeyCode.b, modifiers: [.control, .command])),
            MenuItemInfo(path: trackInPlace),
        ]
        return output
    }

    func run(_ path: [String], saved: Shortcut? = nil, target: Target = Target(), on output: FakeOutput,
             protectedApp: (String, String)? = nil) -> RunEvent.Outcome {
        let runner = MacroRunner(output: output)
        runner.protectedApp = protectedApp
        let command = MenuCommand(app: .logic, path: path, shortcut: saved)
        return runner.run(Mapping(name: "Command", target: target, steps: [Step(.menuCommand(command))]), keyHoldMS: 5)
    }

    func testPressesTheShortcutTheMenuShowsNowWhenItsAppIsInFront() {
        let output = output()
        // Picked when it was ⌘X; the menu now says ⌃⌘B, and that is what gets pressed.
        guard case .finished = run(regions, saved: Shortcut(keyCode: 0x07, modifiers: [.command]), on: output) else { return XCTFail() }
        XCTAssertTrue(output.keys.contains(.down(KeyCode.b, flags: KeyCatalog.cgFlags([.control, .command]).rawValue, pid: nil)))
        XCTAssertFalse(output.records.contains { if case .click = $0 { true } else { false } })
    }

    func testClicksTheMenuWhenItsAppIsInTheBackgroundOrItHasNoShortcut() {
        let background = output(front: FakeOutput.finder)
        guard case .finished = run(regions, on: background) else { return XCTFail() }
        XCTAssertEqual(background.records, [.click("Logic Pro: File › Bounce › Regions in Place…")])
        XCTAssertTrue(background.keys.isEmpty, "no keys go to Finder")

        let front = output()
        guard case .finished = run(trackInPlace, on: front) else { return XCTFail() }
        XCTAssertEqual(front.records, [.click("Logic Pro: File › Bounce › Track in Place…")])
    }

    func testFallsBackToTheSavedShortcutOrSaysWhatIsMissing() {
        let renamed = ["Window", "Show Mixer"]
        let front = output()
        guard case .finished = run(renamed, saved: Shortcut(keyCode: 0x13, modifiers: [.command]), on: front) else { return XCTFail() }
        XCTAssertTrue(front.keys.contains(.down(0x13, flags: KeyCatalog.cgFlags([.command]).rawValue, pid: nil)))

        XCTAssertEqual(run(renamed, saved: Shortcut(keyCode: 0x13, modifiers: [.command]), on: output(front: FakeOutput.finder)),
                       .failed("Window › Show Mixer isn't in Logic Pro's menus"))
        XCTAssertEqual(run(regions, on: FakeOutput(apps: [FakeOutput.finder], front: FakeOutput.finder)), .failed("Logic Pro isn't open"))
    }

    func testABackgroundTargetGetsTheShortcutAtItsProcess() {
        let output = output(front: FakeOutput.finder)
        guard case .finished = run(regions, target: Target(app: .logic, mode: .background), on: output) else { return XCTFail() }
        XCTAssertTrue(output.keys.contains(.down(KeyCode.b, flags: KeyCatalog.cgFlags([.control, .command]).rawValue, pid: 200)))
    }

    func testMenuCommandsForOtherAppsRunWhileMidiPressIsInFront() {
        let midiPress = RunningApp(pid: 300, bundleID: "com.kitedrake.midipress", name: "MidiPress")
        let output = output(front: midiPress)
        output.apps.append(midiPress)
        let outcome = run(regions, on: output, protectedApp: ("com.kitedrake.midipress", "MidiPress"))
        guard case .finished = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(output.records, [.click("Logic Pro: File › Bounce › Regions in Place…")])
    }
}

final class MenuCommandFileTests: XCTestCase {
    func testMenuCommandStepsRoundTripInTheirOwnShape() throws {
        let command = MenuCommand(app: .logic, path: ["File", "Bounce", "Track in Place…"],
                                  shortcut: Shortcut(keyCode: KeyCode.b, modifiers: [.control, .command]))
        let setup = Setup(mappings: [Mapping(name: "Track", steps: [Step(.menuCommand(command)), Step(.menuCommand(MenuCommand(app: .logic, path: ["Window", "Open Mixer"])))])])
        let data = try JSONEncoder().encode(setup)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["schema"] as? Int, Setup.currentSchema)
        let steps = try XCTUnwrap(((json["mappings"] as? [[String: Any]])?.first?["steps"]) as? [[String: Any]])
        XCTAssertEqual(steps[0]["type"] as? String, "menuCommand")
        let saved = try XCTUnwrap(steps[0]["command"] as? [String: Any])
        XCTAssertEqual(saved["path"] as? [String], ["File", "Bounce", "Track in Place…"])
        XCTAssertEqual((saved["app"] as? [String: Any])?["bundleID"] as? String, "com.apple.logic10")
        XCTAssertNotNil(saved["shortcut"])
        XCTAssertEqual(try JSONDecoder().decode(Setup.self, from: data), setup)
    }

    func testAVersion1FileLoadsAndIsSavedAsTheCurrentVersion() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("midipress-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = Store(folder: folder)
        let version1 = #"{"schema":1,"isActive":true,"keyHoldMS":12,"ignoredInputs":[],"mappings":[{"name":"Save","trigger":{"kind":"controlChange","number":64,"value":{"mode":"exactly","low":127,"high":127},"fire":"everyMessage"},"steps":[{"type":"shortcut","shortcut":{"key":1,"modifiers":["command"]},"times":1}]}]}"#
        try Data(version1.utf8).write(to: store.fileURL)
        guard case .loaded(let setup) = store.load() else { return XCTFail("a version 1 file loads") }
        XCTAssertEqual(setup.schema, Setup.currentSchema)
        XCTAssertEqual(setup.mappings.first?.steps.first?.action, .shortcut(Shortcut(keyCode: KeyCode.s, modifiers: [.command]), times: 1))
        try store.save(setup)
        XCTAssertTrue(try String(contentsOf: store.fileURL, encoding: .utf8).contains("\"schema\" : \(Setup.currentSchema)"))
    }
}
