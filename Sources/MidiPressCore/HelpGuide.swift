import Foundation

/// The text of the help window. The other windows carry no explanations, so a new or changed option is explained here.
public enum HelpGuide {
    public struct Topic: Identifiable, Equatable, Sendable {
        public let title: String
        public let text: String
        public var id: String { title }
    }

    public struct Section: Identifiable, Equatable, Sendable {
        public let title: String
        /// SF Symbol for the sidebar.
        public let symbol: String
        public let topics: [Topic]
        public var id: String { title }
    }

    /// The sections with a topic holding every word of `search` in its title, its text or its section's title; only
    /// those topics. Everything for an empty search.
    public static func matching(_ search: String) -> [Section] {
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return sections }
        return sections.compactMap { section in
            let topics = section.topics.filter { topic in
                words.allSatisfy { word in [topic.title, topic.text, section.title].contains { $0.localizedStandardContains(word) } }
            }
            return topics.isEmpty ? nil : Section(title: section.title, symbol: section.symbol, topics: topics)
        }
    }

    private static func section(_ title: String, _ symbol: String, _ topics: KeyValuePairs<String, String>) -> Section {
        Section(title: title, symbol: symbol, topics: topics.map { Topic(title: $0.key, text: $0.value) })
    }

    public static let sections: [Section] = [
        section("Mappings", "pianokeys", [
            "Make a mapping": "Click + and press the pad or move the control that should fire it. Then add what it should do under Do.",
            "Turn mappings on and off": "The checkbox in the sidebar turns one mapping on or off, a set's switch all of its mappings, and the power button in the toolbar everything.",
            "Run Now": "Runs the open mapping's steps (⌘R). When the keys go to the app in front, you get three seconds to switch to it.",
            "Stop a running mapping": "⌘. or Stop Running Mappings in the menu bar stops it at its next step and drops the ones waiting. Mappings run one at a time.",
            "With the window closed": "Mappings keep working from the menu bar for as long as MidiPress is open.",
        ]),
        section("When", "dot.radiowaves.left.and.right", [
            "Learn": "Takes the trigger from the next MIDI message: its kind, number, channel and input, and a controller's exact value (⌘L).",
            "Control Change (CC)": "Buttons, knobs and faders. A pad that sends one value fires once per press. An endless encoder sends 1 (or 65) one way and 127 (or 63) the other: make a mapping for each.",
            "Note On": "Fires when a pad or key is pressed. Notes are named with middle C (60) as C3.",
            "Note Off": "Fires when a pad or key is released. A Note On with velocity 0 counts too.",
            "Program Change": "Fires when the program is selected.",
            "Pitch Bend": "Runs from 0 to 16383, with 8192 in the middle.",
            "Value and velocity": "Any fires on every message, which is fine for a button but busy for a knob. Exactly and Between fire only on those values.",
            "Fires": "“On every matching message” suits pads. “Once each time the value enters the range” suits knobs and faders: it fires again only after the value has left the range and come back.",
            "Input": "Choose one input, so that two controllers sending the same message can each have their own mapping, or any input.",
        ]),
        section("Where", "macwindow", [
            "Whichever app is in front": "The keys go to the app you're using when the mapping fires.",
            "Only when it's in front": "Does nothing while another app is in front. Map the same control for several apps to give it a different job in each.",
            "Bring it to the front first": "Brings the app forward if it's open, so the mapping works from anywhere. It can switch back to the app you were in afterwards.",
            "Send in the background": "The app stays where it is. Many apps ignore keys sent this way; if nothing happens, bring it to the front instead.",
        ]),
        section("Do", "list.number", [
            "Add another step": "Steps run from top to bottom, so several of them make a macro: a shortcut, a wait, another shortcut.",
            "Change the order": "Drag a step by the grip on its left, or use its arrows.",
            "Shortcut": "Click the field and press the keys. The keyboard menu beside it has keys macOS keeps for itself, such as ⌘Tab. It can be pressed up to 99 times.",
            "Menu Command": "A command picked by name from an app's menus. See Menu Commands.",
            "Wait": "A pause of its own, in milliseconds or seconds. The unit applies to all Wait steps.",
            "Type Text": "Typed character by character, whatever the keyboard layout.",
            "Switch to App": "Brings the app to the front, and opens it if needed.",
            "Pause between steps": "Goes after every step and between a shortcut's repeats. A Wait step replaces it with its own time.",
        ]),
        section("Menu Commands", "filemenu.and.selection", [
            "Choose a command": "The list is read from the app's own menu bar while it's open, with its current shortcuts.",
            "How it's chosen": "MidiPress presses the command's shortcut when its app gets the keys, and otherwise clicks it in the menu, also with the app in the background. If you change the shortcut in the app, MidiPress follows.",
            "If a command is missing": "When a command can't be found any more, because its title changed for example, MidiPress presses the shortcut it had when you picked it.",
            "Apps that can't be read": "Some apps draw their own menus. Use a Shortcut step for them.",
        ]),
        section("Sets", "folder", [
            "What a set is": "A group of mappings that's turned on and off with one switch, for one app or one job. Each mapping keeps its own checkbox. Mappings in no set are listed first.",
            "Add a set": "Click the folder button above the list (⇧⌘N), then drag mappings into the set, or choose it in the mapping.",
            "Switch sets": "Use the switches in the sidebar, in the menu bar or under Mappings › Sets. Turn On Only This Set, in the set's … menu, turns the others off.",
            "Save and load a set": "Export Set… in the … menu saves a set with its mappings to a file. File › Import Mappings or Sets… loads it back.",
            "If a set already exists": "Keep Both adds the loaded one under a new name; with both turned on, the same control fires both. Replace swaps the mappings for the ones in the file.",
        ]),
        section("Settings", "gearshape", [
            "Show in Dock": "Without the Dock icon, open the window and the settings from the menu bar.",
            "Hold each key for": "Some apps miss keys pressed very briefly. If a shortcut is ignored, hold keys longer or add a pause between steps.",
            "MIDI Inputs": "MidiPress listens to the inputs that are on.",
            "MidiPress port": "Lets other apps send MIDI straight to MidiPress, such as a DAW's MIDI track or a script.",
        ]),
        section("Troubleshooting", "wrench.and.screwdriver", [
            "No keys arrive": "macOS lets only apps with Accessibility access press keys. Turn MidiPress on in System Settings › Privacy & Security › Accessibility. After an update, it may have to be turned off and on again.",
            "See what happened": "Mappings › MIDI Monitor (⌥⌘M) shows every message, the mappings it fired and why one was skipped.",
            "While MidiPress is in front": "Mappings for whichever app is in front are skipped, so a pad never types into the editor.",
            "Privacy": "MidiPress reads MIDI and presses keys on this Mac. It sends nothing anywhere.",
        ]),
    ]
}
