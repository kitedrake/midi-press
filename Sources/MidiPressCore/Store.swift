import Foundation

/// Saves and loads `setup.json` in `~/Library/Application Support/MidiPress`.
public final class Store {
    public enum LoadResult {
        case missing
        case loaded(Setup)
        /// Saved by a newer MidiPress: used as far as it can be read, but never overwritten.
        case newer(Setup?, schema: Int)
        /// Couldn't be read; the file was moved aside (to `movedTo`) so nothing is lost.
        case unreadable(movedTo: URL?, error: String)
        /// The file is there but can't be opened (permissions, a disk error). It's left as it is.
        case unavailable(error: String)

        /// Whether saving can't destroy anything: not over a newer file, nor over one that's still there unread.
        public var allowsSaving: Bool {
            switch self {
            case .missing, .loaded: true
            case .unreadable(let aside, _): aside != nil
            case .newer, .unavailable: false
            }
        }
    }

    public let folder: URL
    public var fileURL: URL { folder.appendingPathComponent("setup.json") }

    public static var defaultFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MidiPress", isDirectory: true)
    }

    public init(folder: URL = Store.defaultFolder) {
        self.folder = folder
    }

    public func load() -> LoadResult {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch CocoaError.fileReadNoSuchFile {
            return .missing
        } catch {
            return .unavailable(error: error.localizedDescription)
        }
        let schema = (try? JSONDecoder().decode(SchemaOnly.self, from: data))?.schema ?? 1
        do {
            var setup = try Self.decoder.decode(Setup.self, from: data)
            if schema > Setup.currentSchema { return .newer(setup, schema: schema) }
            // Older files need no conversion (each version only added things); they're saved as the current one.
            setup.schema = Setup.currentSchema
            return .loaded(setup)
        } catch {
            if schema > Setup.currentSchema { return .newer(nil, schema: schema) }
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let aside = folder.appendingPathComponent("setup.unreadable-\(stamp).json")
            let moved = (try? FileManager.default.moveItem(at: fileURL, to: aside)) != nil
            return .unreadable(movedTo: moved ? aside : nil, error: String(describing: error))
        }
    }

    public func save(_ setup: Setup) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Self.encoder.encode(setup).write(to: fileURL, options: .atomic)
    }

    private struct SchemaOnly: Decodable { var schema: Int? }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let decoder = JSONDecoder()
}

/// Mappings and sets exported to share, back up or load again later (File › Export).
public struct MappingFile: Codable {
    public struct Contents {
        public var sets: [MappingSet]
        public var mappings: [Mapping]
    }

    public var schema: Int
    public var app: String
    public var sets: [MappingSet]
    public var mappings: [Mapping]

    /// Mappings whose set isn't exported with them are written as in no set.
    public init(sets: [MappingSet] = [], mappings: [Mapping]) {
        schema = Setup.currentSchema
        app = "MidiPress"
        self.sets = sets
        let known = Set(sets.map(\.id))
        self.mappings = mappings.map { mapping in
            var copy = mapping
            if let setID = copy.setID, !known.contains(setID) { copy.setID = nil }
            return copy
        }
    }

    public func encoded() throws -> Data { try Store.encoder.encode(self) }

    /// Reads an export or a whole `setup.json`. Sets and mappings get new IDs so they never clash with existing ones.
    public static func contents(from data: Data) throws -> Contents {
        struct AnyFile: Decodable {
            var sets: [MappingSet]?
            var mappings: [Mapping]
        }
        let file = try Store.decoder.decode(AnyFile.self, from: data)
        var newIDs: [UUID: UUID] = [:]
        let sets = (file.sets ?? []).map { set in
            var copy = set
            copy.id = UUID()
            newIDs[set.id] = copy.id
            return copy
        }
        let mappings = file.mappings.map { mapping in
            var copy = mapping
            copy.id = UUID()
            copy.setID = mapping.setID.flatMap { newIDs[$0] }
            copy.steps = copy.steps.map { Step($0.action) }
            return copy
        }
        return Contents(sets: sets, mappings: mappings)
    }
}
