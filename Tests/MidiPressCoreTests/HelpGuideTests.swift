import XCTest
@testable import MidiPressCore

final class HelpGuideTests: XCTestCase {
    func testTitlesAreUniqueAndNothingIsEmpty() {
        XCTAssertEqual(Set(HelpGuide.sections.map(\.id)).count, HelpGuide.sections.count)
        for section in HelpGuide.sections {
            XCTAssertFalse(section.topics.isEmpty, section.title)
            XCTAssertEqual(Set(section.topics.map(\.id)).count, section.topics.count, section.title)
            XCTAssertTrue(section.topics.allSatisfy { !$0.text.isEmpty }, section.title)
        }
    }

    func testSearchFindsTopicsByEveryWord() {
        XCTAssertEqual(HelpGuide.matching("  "), HelpGuide.sections)
        XCTAssertEqual(HelpGuide.matching("ENDLESS encoder").flatMap(\.topics).map(\.title), ["Control Change (CC)"])
        // Words may come from the section's title and the text together.
        XCTAssertEqual(HelpGuide.matching("settings briefly").flatMap(\.topics).map(\.title), ["Hold each key for"])
        XCTAssertTrue(HelpGuide.matching("encoder zebra").isEmpty)
    }

    /// Every message kind, target and step has its explanation under the name the window shows.
    func testEveryChoiceIsExplained() {
        func titles(_ section: String) -> Set<String> { Set(HelpGuide.sections.first { $0.title == section }?.topics.map(\.title) ?? []) }
        for kind in MessageKind.allCases { XCTAssertTrue(titles("When").contains(kind.title), kind.title) }
        for mode in TargetMode.allCases { XCTAssertTrue(titles("Where").contains(mode.title), mode.title) }
        let steps: [Action] = [.shortcut(Shortcut(keyCode: KeyCode.a), times: 1), .delay(milliseconds: 1), .text(""), .activate(.logic),
                               .menuCommand(MenuCommand(app: .logic, path: []))]
        for step in steps { XCTAssertTrue(titles("Do").contains(step.kindTitle), step.kindTitle) }
    }
}
