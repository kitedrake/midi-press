import XCTest
@testable import MidiPressCore

final class SetTests: XCTestCase {
    private let logic = MappingSet(name: "Logic Pro")
    private let video = MappingSet(name: "Video", isEnabled: false)

    /// No set: Save. Logic Pro: Bounce, Zoom (its own checkbox off). Video: Cut.
    private lazy var setup: Setup = {
        func mapping(_ name: String, _ note: Int, on: Bool = true, in set: MappingSet? = nil) -> Mapping {
            Mapping(name: name, isEnabled: on, setID: set?.id, trigger: Trigger(kind: .noteOn, number: note), steps: [.shortcut(KeyCode.s)])
        }
        return Setup(sets: [logic, video], mappings: [
            mapping("Bounce", 1, in: logic), mapping("Save", 2), mapping("Cut", 3, in: video), mapping("Zoom", 4, on: false, in: logic),
        ])
    }()

    private func outline(_ setup: Setup) -> [String] {
        setup.rows.map { row in
            switch row {
            case .set(let set): "[\(set.name)]"
            case .mapping(let mapping): mapping.name
            }
        }
    }

    // MARK: On and off

    func testAMappingFiresOnlyWhenItAndItsSetAreOn() {
        XCTAssertEqual(setup.effectiveMappings.filter(\.isEnabled).map(\.name), ["Bounce", "Save"])
        var only = setup
        only.turnOnOnly(video.id)
        XCTAssertEqual(only.effectiveMappings.filter(\.isEnabled).map(\.name), ["Save", "Cut"])
        XCTAssertEqual(only.mappings, setup.mappings, "the mappings' own checkboxes stay as they were")
    }

    func testTheEngineFollowsTheSetSwitch() {
        let engine = Engine(output: FakeOutput())
        var fired: [String] = []
        engine.onMessage = { _, mappings in fired += mappings.map(\.name) }
        func press() { engine.receive([1, 2, 3, 4].map { MIDIMessage(kind: .noteOn, channel: 0, number: $0, value: 100) }) }
        var setup = setup
        engine.apply(setup)
        press()
        XCTAssertEqual(fired, ["Bounce", "Save"])
        fired = []
        setup.turnOnOnly(video.id)
        engine.apply(setup)
        press()
        XCTAssertEqual(fired, ["Save", "Cut"])
        engine.runner.waitUntilIdle()
    }

    // MARK: Order

    func testRowsListTheLooseMappingsThenEachSet() {
        XCTAssertEqual(outline(setup), ["Save", "[Logic Pro]", "Bounce", "Zoom", "[Video]", "Cut"])
    }

    func testDraggingAMappingMovesItIntoTheSetItLandsIn() {
        var moved = setup
        moved.moveRows(from: [0], to: 3)  // Save, between Bounce and Zoom
        XCTAssertEqual(outline(moved), ["[Logic Pro]", "Bounce", "Save", "Zoom", "[Video]", "Cut"])
        XCTAssertEqual(moved.mappings.first { $0.name == "Save" }?.setID, logic.id)
        moved.moveRows(from: [5], to: 0)  // Cut, above the first set: in none
        XCTAssertEqual(outline(moved), ["Cut", "[Logic Pro]", "Bounce", "Save", "Zoom", "[Video]"])
        XCTAssertNil(moved.mappings.first { $0.name == "Cut" }?.setID)
        moved.moveRows(from: [2], to: 6)  // Bounce, to the end: into the empty set
        XCTAssertEqual(outline(moved), ["Cut", "[Logic Pro]", "Save", "Zoom", "[Video]", "Bounce"])
        XCTAssertEqual(moved.mappings.count, setup.mappings.count)
    }

    func testDraggingASetTakesItsMappingsAndSplitsNoOther() {
        var moved = setup
        moved.moveRows(from: [4], to: 0)
        XCTAssertEqual(outline(moved), ["Save", "[Video]", "Cut", "[Logic Pro]", "Bounce", "Zoom"])
        moved = setup
        moved.moveRows(from: [4], to: 3)  // into the middle of Logic Pro: stays after it
        XCTAssertEqual(outline(moved), outline(setup))
        moved.moveRows(from: [1], to: 6)
        XCTAssertEqual(outline(moved), ["Save", "[Video]", "Cut", "[Logic Pro]", "Bounce", "Zoom"])
        moved.moveRows(from: [99], to: 0)
        XCTAssertEqual(outline(moved), ["Save", "[Video]", "Cut", "[Logic Pro]", "Bounce", "Zoom"])
    }

    func testRemovingASetKeepsOrDropsItsMappings() {
        var kept = setup
        kept.removeSet(logic.id, keepingMappings: true)
        XCTAssertEqual(outline(kept), ["Bounce", "Save", "Zoom", "[Video]", "Cut"])
        var dropped = setup
        dropped.removeSet(logic.id, keepingMappings: false)
        XCTAssertEqual(outline(dropped), ["Save", "[Video]", "Cut"])
    }

    // MARK: Files

    private func export(_ set: MappingSet) throws -> MappingFile.Contents {
        try MappingFile.contents(from: MappingFile(sets: [set], mappings: setup.mappings(in: set.id)).encoded())
    }

    func testASetSavedToAFileComesBackAsASet() throws {
        let contents = try export(logic)
        XCTAssertNotEqual(contents.sets.first?.id, logic.id)
        XCTAssertEqual(contents.mappings.map(\.setID), [contents.sets.first?.id, contents.sets.first?.id])
        var empty = Setup()
        empty.add(contents, replacing: false)
        XCTAssertEqual(outline(empty), ["[Logic Pro]", "Bounce", "Zoom"])
        XCTAssertEqual(empty.mappings.map(\.isEnabled), [true, false])
    }

    func testLoadingASetThatExistsKeepsBothOrReplacesIt() throws {
        let contents = try export(video)
        var both = setup
        both.add(contents, replacing: false)
        XCTAssertEqual(outline(both), ["Save", "[Logic Pro]", "Bounce", "Zoom", "[Video]", "Cut", "[Video 2]", "Cut"])
        var replaced = setup
        replaced.mappings[2].name = "Changed"
        replaced.sets[1].isEnabled = true
        replaced.add(contents, replacing: true)
        XCTAssertEqual(outline(replaced), outline(setup))
        XCTAssertEqual(replaced.sets.map(\.isEnabled), [true, true], "replacing doesn't flip the set's switch")
    }

    func testAMappingExportedWithoutItsSetIsInNone() throws {
        let contents = try MappingFile.contents(from: MappingFile(mappings: [setup.mappings[0]]).encoded())
        XCTAssertTrue(contents.sets.isEmpty)
        XCTAssertEqual(contents.mappings.map(\.setID), [nil])
    }

    func testSetsAreSavedAndOlderFilesLoadWithoutThem() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("midipress-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder)
        try store.save(setup)
        guard case .loaded(let loaded) = store.load() else { return XCTFail("should load") }
        XCTAssertEqual(loaded, setup)

        let old = #"{"schema":2,"mappings":[{"name":"Old","trigger":{"kind":"noteOn","number":36,"value":{"mode":"any","low":0,"high":127},"fire":"everyMessage"}}]}"#
        try Data(old.utf8).write(to: store.fileURL)
        guard case .loaded(let converted) = store.load() else { return XCTFail("should load") }
        XCTAssertEqual(converted.schema, 3)
        XCTAssertEqual(outline(converted), ["Old"])
        XCTAssertTrue(converted.isOn(converted.mappings[0]))
    }

    func testAMappingNamingAMissingSetIsStillListed() throws {
        var broken = setup
        broken.sets.removeAll { $0.id == video.id }
        XCTAssertEqual(outline(broken), ["Save", "Cut", "[Logic Pro]", "Bounce", "Zoom"])
        let loaded = try JSONDecoder().decode(Setup.self, from: JSONEncoder().encode(broken))
        XCTAssertEqual(outline(loaded), ["Save", "Cut", "[Logic Pro]", "Bounce", "Zoom"])
    }
}
