import MidiPressCore
import SwiftUI

/// The sidebar: every mapping, with what fires it and what it does, under the sets they're in.
struct MappingList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        // A plain stack, not safeAreaInset: views pinned with safeAreaInset in the sidebar can blank it on macOS 26.
        VStack(spacing: 0) {
            List(selection: $model.selection) {
                Section {
                    // One flat list with the sets' headings as lines of it, so a drag can cross from one set to another.
                    ForEach(model.setup.rows) { row in
                        switch row {
                        case .set(let set):
                            SetRow(set: set)
                                .selectionDisabled()
                                .contextMenu { SetMenu(set: set) }
                        case .mapping(let mapping):
                            MappingRow(mapping: mapping)
                                .tag(mapping.id)
                                .contextMenu { MappingMenu(id: mapping.id) }
                        }
                    }
                    .onMove { model.moveRows(from: $0, to: $1) }
                } header: {
                    HStack {
                        Text("Mappings")
                        Spacer()
                        Button { model.newSet() } label: {
                            Label("New Set", systemImage: "folder.badge.plus")
                                .font(.system(size: 15))
                                .frame(width: 34, height: 24)
                                .contentShape(Rectangle())
                        }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            // A header reaches further right than the rows: line up with the sets' switches.
                            .padding(.trailing, 14)
                            .help("Add a set: mappings you turn on and off together, for one app or one job")
                    }
                }
            }
            InputsFooter()
        }
        .alert(model.namingSet?.title ?? "", isPresented: Binding(get: { model.namingSet != nil }, set: { if !$0 { model.namingSet = nil } }),
               presenting: model.namingSet) { naming in
            TextField("Name", text: Binding(get: { model.namingSet?.name ?? naming.name }, set: { model.namingSet?.name = $0 }))
            Button(naming.isNew ? "Create" : "Rename") { model.finishNaming(model.namingSet ?? naming) }
            Button("Cancel", role: .cancel) { model.namingSet = nil }
        }
        .confirmationDialog(model.deletingSet.map { "Delete the set “\($0.name)”?" } ?? "",
                            isPresented: Binding(get: { model.deletingSet != nil }, set: { if !$0 { model.deletingSet = nil } }),
                            presenting: model.deletingSet) { set in
            let count = model.setup.mappings(in: set.id).count
            if count > 0 {
                Button("Delete Set, Keep Mappings") { model.deleteSet(set, keepingMappings: true) }
                Button(count == 1 ? "Delete Set and Its Mapping" : "Delete Set and Its \(count) Mappings", role: .destructive) {
                    model.deleteSet(set, keepingMappings: false)
                }
            } else {
                Button("Delete Set", role: .destructive) { model.deleteSet(set, keepingMappings: false) }
            }
            Button("Cancel", role: .cancel) { model.deletingSet = nil }
        }
    }
}

extension SetNaming {
    var isNew: Bool { if case .new = purpose { true } else { false } }
    var title: String { isNew ? "New Set" : "Rename Set" }
}

/// A set's heading, with the switch that turns all its mappings on or off.
struct SetRow: View {
    @Environment(AppModel.self) private var model
    let set: MappingSet

    var body: some View {
        let count = model.setup.mappings(in: set.id).count
        HStack(spacing: 6) {
            Image(systemName: "folder")
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(set.name)
                .fontWeight(.semibold)
                .lineLimit(1)
            Text(count == 0 ? "empty" : "\(count)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.tertiary)
            Spacer(minLength: 4)
            Menu { SetMenu(set: set) } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 18)
                    .contentShape(Rectangle())
            }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)  // borderless draws the symbol black in a dark sidebar
                .fixedSize()
                .help("Rename, save to a file or delete this set")
            Toggle("“\(set.name)” is on", isOn: model.isSetOn(set.id))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .help(set.isEnabled ? "On: click to turn off every mapping in this set" : "Off: click to turn this set on")
        }
        .padding(.top, 6)
    }
}

struct SetMenu: View {
    @Environment(AppModel.self) private var model
    let set: MappingSet

    var body: some View {
        Button(set.isEnabled ? "Turn Off" : "Turn On") { model.updateSet(set.id) { $0.isEnabled.toggle() } }
        Button("Turn On Only This Set") { model.setup.turnOnOnly(set.id) }
            .disabled(model.setup.sets.count < 2)
        Divider()
        Button("New Mapping in This Set") { model.addMapping(in: set.id) }
        Button("Rename…") { model.renameSet(set) }
        Button("Export Set…") { model.exportSet(set) }
        Divider()
        Button("Delete Set…", role: .destructive) { model.deletingSet = set }
    }
}

/// Which set a mapping is in, as menu items.
struct MoveToSetMenu: View {
    @Environment(AppModel.self) private var model
    let id: UUID

    var body: some View {
        let current = model.mapping(id)?.setID
        Menu("Move to Set") {
            ForEach(model.setup.sets) { set in
                Button(set.name) { model.update(id) { $0.setID = set.id } }
                    .disabled(set.id == current)
            }
            if !model.setup.sets.isEmpty { Divider() }
            Button("New Set…") { model.newSet(with: id) }
            if current != nil {
                Button("Remove from Set") { model.update(id) { $0.setID = nil } }
            }
        }
    }
}

/// A switch for each set, for the Mappings menu and the menu bar.
struct SetToggles: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ForEach(model.setup.sets) { set in
            Toggle(set.name, isOn: model.isSetOn(set.id))
        }
    }
}

struct MappingMenu: View {
    @Environment(AppModel.self) private var model
    let id: UUID

    var body: some View {
        Button("Run Now") { model.runNow(id) }
        Button("Learn Trigger") {
            model.selection = id
            model.startLearning(id)
        }
        Divider()
        MoveToSetMenu(id: id)
        Button("Duplicate") { model.duplicate(id) }
        Button("Export…") { model.exportMappings([id]) }
        Divider()
        Button("Delete", role: .destructive) { model.delete(id) }
    }
}

struct MappingRow: View {
    @Environment(AppModel.self) private var model
    @AppStorage(WaitUnit.storageKey) private var waitUnit = WaitUnit.milliseconds
    let mapping: Mapping

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Enabled", isOn: Binding(get: { mapping.isEnabled }, set: { value in model.update(mapping.id) { $0.isEnabled = value } }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help(mapping.isEnabled ? "On: click to turn this mapping off" : "Off: click to turn this mapping on")
            VStack(alignment: .leading, spacing: 2) {
                Text(mapping.name.isEmpty ? "Untitled" : mapping.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(model.learning == mapping.id ? "Listening…" : mapping.trigger.summary)
                        .foregroundStyle(model.learning == mapping.id ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    Text("→").foregroundStyle(.tertiary)
                    Text(mapping.stepsSummary(waitsIn: waitUnit))
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                .lineLimit(1)
            }
            .opacity(model.setup.isOn(mapping) ? 1 : 0.5)
            Spacer(minLength: 4)
            if let app = mapping.target.app {
                Image(nsImage: model.icon(for: app))
                    .help(mapping.target.summary)
            }
            Circle()
                .fill(model.flashing.contains(mapping.id) ? Color.green : Color.clear)
                .frame(width: 7, height: 7)
                .animation(.easeOut(duration: 0.25), value: model.flashing.contains(mapping.id))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 3)
    }
}

/// Which MIDI inputs MidiPress hears, at the foot of the sidebar.
struct InputsFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider()
            if let error = model.midiError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else if model.listenedSourceCount == 0 {
                Label("No MIDI inputs connected", systemImage: "cable.connector.slash")
                    .foregroundStyle(.secondary)
            } else {
                Label {
                    Text(model.sources.filter { !$0.isOffline && !model.setup.ignoredInputs.contains($0.name) }
                        .map(\.name).joined(separator: ", "))
                        .lineLimit(2)
                } icon: {
                    Image(systemName: "cable.connector")
                }
                .foregroundStyle(.secondary)
                .help("The MIDI inputs MidiPress listens to. Choose them in Settings.")
            }
            if model.offersVirtualPort {
                Label("MIDI port “MidiPress” open to other apps", systemImage: "arrow.down.to.line")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }
}
