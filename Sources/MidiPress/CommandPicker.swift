import AppKit
import MidiPressCore
import SwiftUI

/// What the command picker is for: a new Menu Command step, or changing one (`stepID`).
struct CommandPickerRequest: Identifiable {
    let id = UUID()
    var mappingID: UUID
    var stepID: UUID?
    /// The app whose menus to show first.
    var app: AppRef?
    var current: MenuCommand?
}

enum MenuReadResult: Equatable {
    case commands([MenuItemInfo])
    case notOpen
    case notTrusted
    case unreadable
}

/// Lists an app's menu commands (read from its menu bar) to pick one for a Menu Command step.
struct CommandPicker: View {
    @Environment(AppModel.self) private var model
    let request: CommandPickerRequest
    let done: (MenuCommand?) -> Void

    @State private var app: AppRef?
    @State private var phase: Phase = .idle
    @State private var query = ""
    @State private var selection: [String]?
    @FocusState private var searchFocused: Bool

    enum Phase: Equatable {
        case idle
        case loading(String)
        case result(MenuReadResult)
    }

    init(request: CommandPickerRequest, done: @escaping (MenuCommand?) -> Void) {
        self.request = request
        self.done = done
        _app = State(initialValue: request.app)
        _selection = State(initialValue: request.current?.path)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .frame(width: 620, height: 560)
        .task(id: app) { await load() }
        .onChange(of: model.isTrusted) { _, trusted in
            if trusted, phase == .result(.notTrusted) { Task { await load() } }
        }
    }

    // MARK: Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "filemenu.and.selection")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Choose a Menu Command")
                        .font(.title3.weight(.semibold))
                    Text("From the app's own menu bar, with its current shortcuts.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                appMenu
            }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search", text: $query, prompt: Text(app.map { "Search \($0.name)'s menus" } ?? "Search"))
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("Clear the search")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9).fill(.quaternary.opacity(0.6)))
            .disabled(commands == nil)
        }
        .padding(16)
    }

    private var appMenu: some View {
        Menu {
            ForEach(model.runningAppChoices) { choice in
                Button { app = choice } label: { Label { Text(choice.name) } icon: { Image(nsImage: model.icon(for: choice)) } }
            }
            Divider()
            Button("Choose App…") { if let chosen = model.chooseApp() { app = chosen } }
        } label: {
            if let app {
                Label { Text(app.name) } icon: { Image(nsImage: model.icon(for: app)) }
            } else {
                Text("Choose App")
            }
        }
        .fixedSize()
        .help("The app whose menus to list")
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .idle:
            ContentUnavailableView {
                Label("Choose an app", systemImage: "menubar.rectangle")
            } description: {
                Text("MidiPress reads the app's menu bar and lists every command in it, with its shortcut.")
            } actions: {
                appMenu
            }
        case .loading(let text):
            ProgressView(text)
        case .result(.notOpen):
            ContentUnavailableView {
                Label("\(appName) isn't open", systemImage: "app.dashed")
            } description: {
                Text("Its menus can only be read while it's running.")
            } actions: {
                Button("Open \(appName)") { Task { await openApp() } }
                    .buttonStyle(.glassProminent)
            }
        case .result(.notTrusted):
            ContentUnavailableView {
                Label("MidiPress needs Accessibility access", systemImage: "hand.raised.fill")
            } description: {
                Text("The permission that lets it press keys also lets it read other apps' menus.")
            } actions: {
                Button("Allow…") { model.requestTrust() }
                    .buttonStyle(.glassProminent)
            }
        case .result(.unreadable):
            ContentUnavailableView {
                Label("Couldn't read \(appName)'s menus", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Some apps draw their own menus, which can't be read. Use a Shortcut step for them instead.")
            } actions: {
                Button("Try Again") { Task { await load() } }
            }
        case .result(.commands):
            list
        }
    }

    @ViewBuilder private var list: some View {
        let groups = filteredGroups
        if groups.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            List(selection: $selection) {
                ForEach(groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.items, id: \.path) { item in
                            CommandRow(item: item).tag(item.path)
                        }
                    }
                }
            }
            .contextMenu(forSelectionType: [String].self) { _ in } primaryAction: { paths in
                if let path = paths.first { choose(path) }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(footerText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Cancel") { done(nil) }
                .keyboardShortcut(.cancelAction)
            Button(request.stepID == nil ? "Add Command" : "Use Command") { if let selection { choose(selection) } }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.glassProminent)
                .disabled(selectedItem == nil)
        }
        .padding(16)
    }

    // MARK: Data

    private var appName: String { app?.name ?? "The app" }

    private var commands: [MenuItemInfo]? {
        if case .result(.commands(let items)) = phase { return items }
        return nil
    }

    private var selectedItem: MenuItemInfo? {
        guard let selection else { return nil }
        return commands?.first { $0.path == selection }
    }

    private var footerText: String {
        guard let item = selectedItem, let app else {
            return "A command with a shortcut is pressed with it; one without is clicked in the menu."
        }
        if let shortcut = item.shortcut {
            return "Presses \(shortcut.display) while \(app.name) is in front, otherwise clicks it in the menu."
        }
        return "No shortcut: MidiPress clicks it in \(app.name)'s menu, even with the app in the background."
    }

    private struct Group {
        var title: String
        var items: [MenuItemInfo]
    }

    /// Commands under their menu bar title, in menu order; the search matches every word anywhere in the path.
    private var filteredGroups: [Group] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        var groups: [Group] = []
        for item in commands ?? [] {
            if !words.isEmpty {
                let haystack = (item.path.joined(separator: " ") + " " + (item.shortcut?.display ?? "")).lowercased()
                guard words.allSatisfy(haystack.contains) else { continue }
            }
            let title = item.path.first ?? ""
            if groups.last?.title == title {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append(Group(title: title, items: [item]))
            }
        }
        return groups
    }

    // MARK: Actions

    private func load() async {
        guard let app else {
            phase = .idle
            return
        }
        phase = .loading("Reading \(app.name)'s menus…")
        let result = await model.readMenus(of: app)
        guard app == self.app else { return }  // another app was picked meanwhile
        phase = .result(result)
        if case .commands(let items) = result {
            model.lastMenuApp = app
            if let selection, !items.contains(where: { $0.path == selection }) {
                // The saved command, found again under a slightly different title.
                self.selection = items.first { MenuTitle.matches($0.path, selection) }?.path
            }
            searchFocused = true
        }
    }

    private func openApp() async {
        guard let app else { return }
        phase = .loading("Opening \(app.name)…")
        _ = await model.openInBackground(app)
        await load()
    }

    private func choose(_ path: [String]) {
        guard let app, let item = commands?.first(where: { $0.path == path }) else { return }
        done(MenuCommand(app: app, path: item.path, shortcut: item.shortcut))
    }
}

private struct CommandRow: View {
    let item: MenuItemInfo

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.path.last ?? "")
                if item.path.count > 2 {
                    Text(item.path.dropFirst().dropLast().joined(separator: " › "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let shortcut = item.shortcut {
                Text(shortcut.display)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 1)
        .accessibilityElement(children: .combine)
    }
}

/// A Menu Command step in the steps list: the command, where it is, and how it will be chosen.
struct MenuCommandStepContent: View {
    @Environment(AppModel.self) private var model
    let command: MenuCommand
    let change: () -> Void

    var body: some View {
        Image(nsImage: model.icon(for: command.app))
        VStack(alignment: .leading, spacing: 1) {
            Text(command.title)
                .fontWeight(.semibold)
                .lineLimit(1)
            Text(([command.app.name] + command.path.dropLast()).joined(separator: " › "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .help("\(command.app.name) › \(command.pathText)")
        Spacer(minLength: 4)
        Text(command.shortcut?.display ?? "Menu click")
            .font(.system(.callout, design: .rounded))
            .foregroundStyle(.secondary)
            .help(command.shortcut == nil
                  ? "It has no shortcut: MidiPress clicks it in the menu"
                  : "Pressed while \(command.app.name) is in front; otherwise MidiPress clicks it in the menu")
        Button("Change…", action: change)
            .buttonStyle(.bordered)
            .controlSize(.small)
    }
}
