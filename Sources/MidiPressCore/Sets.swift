import Foundation

/// A named group of mappings ("Logic Pro") that is turned on and off as one, and can be saved to a file and loaded back.
/// Mappings name the set they're in (`Mapping.setID`); a mapping in no set only has its own checkbox.
public struct MappingSet: Identifiable, Hashable, Sendable, Codable {
    public var id: UUID
    public var name: String
    /// Off: none of its mappings fire. Each mapping keeps its own checkbox for when the set is on again.
    public var isEnabled: Bool

    public init(id: UUID = UUID(), name: String, isEnabled: Bool = true) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Set"
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }
}

/// One line of the sidebar: a set's heading, or a mapping (in the set headed above it; before the first heading, in none).
public enum SetupRow: Identifiable, Hashable, Sendable {
    case set(MappingSet)
    case mapping(Mapping)

    public var id: UUID {
        switch self {
        case .set(let set): set.id
        case .mapping(let mapping): mapping.id
        }
    }
}

extension Setup {
    public func set(_ id: UUID?) -> MappingSet? {
        guard let id else { return nil }
        return sets.first { $0.id == id }
    }

    public func mappings(in setID: UUID?) -> [Mapping] { mappings.filter { $0.setID == setID } }

    /// Whether the mapping can fire: it's on, and so is its set.
    public func isOn(_ mapping: Mapping) -> Bool {
        mapping.isEnabled && set(mapping.setID)?.isEnabled ?? true
    }

    /// Every mapping, with the ones in a set that's off turned off.
    public var effectiveMappings: [Mapping] {
        mappings.map { mapping in
            var copy = mapping
            copy.isEnabled = isOn(mapping)
            return copy
        }
    }

    // MARK: Order

    /// The sidebar's lines: mappings in no set, then each set with its mappings.
    public var rows: [SetupRow] {
        mappings.filter { set($0.setID) == nil }.map(SetupRow.mapping) + sets.flatMap { set in [.set(set)] + mappings(in: set.id).map(SetupRow.mapping) }
    }

    /// Moves lines of `rows` as a list's drag reports it. A mapping joins the set it lands in; a set's heading takes its
    /// mappings along and never splits another set.
    public mutating func moveRows(from offsets: IndexSet, to destination: Int) {
        let rows = rows
        let offsets = offsets.filter { rows.indices.contains($0) }
        guard let first = offsets.first else { return }
        let destination = min(max(0, destination), rows.count)
        if case .set(let moved) = rows[first] {
            let index = rows[..<destination].filter { if case .set(let set) = $0 { set.id != moved.id } else { false } }.count
            sets.removeAll { $0.id == moved.id }
            sets.insert(moved, at: index)
            return
        }
        let moved = offsets.map { rows[$0] }.filter { if case .mapping = $0 { true } else { false } }
        let movedIDs = Set(moved.map(\.id))
        let order = rows[..<destination].filter { !movedIDs.contains($0.id) } + moved + rows[destination...].filter { !movedIDs.contains($0.id) }
        var setID: UUID?
        mappings = order.compactMap { row in
            switch row {
            case .set(let set):
                setID = set.id
                return nil
            case .mapping(var mapping):
                mapping.setID = setID
                return mapping
            }
        }
    }

    // MARK: Sets

    /// A name no set has yet: "Logic Pro", "Logic Pro 2"…
    public func freeSetName(_ name: String) -> String {
        let taken = Set(sets.map { $0.name.lowercased() })
        guard taken.contains(name.lowercased()) else { return name }
        var number = 2
        while taken.contains("\(name) \(number)".lowercased()) { number += 1 }
        return "\(name) \(number)"
    }

    /// Turns one set on and all the others off. Mappings in no set stay as they are.
    public mutating func turnOnOnly(_ setID: UUID) {
        for index in sets.indices { sets[index].isEnabled = sets[index].id == setID }
    }

    /// Removes a set, with its mappings or leaving them in no set.
    public mutating func removeSet(_ setID: UUID, keepingMappings: Bool) {
        sets.removeAll { $0.id == setID }
        if keepingMappings {
            for index in mappings.indices where mappings[index].setID == setID { mappings[index].setID = nil }
        } else {
            mappings.removeAll { $0.setID == setID }
        }
    }

    /// Adds a file's sets and mappings (which come with new IDs). A set with the name of an existing one takes its place,
    /// on or off as that one was, when `replacing`; otherwise it's added beside it under a free name.
    public mutating func add(_ contents: MappingFile.Contents, replacing: Bool) {
        var added = contents.mappings
        for var set in contents.sets {
            if replacing, let index = sets.firstIndex(where: { $0.name.lowercased() == set.name.lowercased() }) {
                let old = sets[index]
                for index in added.indices where added[index].setID == set.id { added[index].setID = old.id }
                mappings.removeAll { $0.setID == old.id }
            } else {
                set.name = freeSetName(set.name)
                sets.append(set)
            }
        }
        mappings += added
    }
}
