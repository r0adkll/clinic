import AppKit
import SwiftUI
import ClinicCore

/// The Run sheets (ADR-122): the editor, the IDE import, ⌃⌘R's picker, and a run's options (ADR-237).
struct RunSheet: View {
    @Environment(TabStore.self) private var tabs
    let request: RunSheetRequest
    @State private var mode: RunSheetRequest.Mode

    init(request: RunSheetRequest) {
        self.request = request
        _mode = State(initialValue: request.mode)
    }

    private var context: RunContext {
        let state = tabs.runs.fileState(checkout: request.checkout, projectPath: request.projectPath)
        return RunContext(tab: request.tabId.flatMap { id in tabs.tabs.first { $0.id == id } }, checkout: request.checkout,
                          projectPath: request.projectPath, file: state?.file, fileError: state?.error)
    }

    var body: some View {
        Group {
            switch mode {
            case .edit: RunEditorSheet(context: context, onImport: { mode = .importIDE })
            case .importIDE: RunImportSheet(context: context)
            case .choose: RunPickerSheet(context: context, onEdit: { mode = .edit }, onOptions: { mode = .options(configId: $0) })
            case .options(let id): RunOptionsSheet(context: context, configId: id, onEdit: { mode = .edit })
            }
        }
        .task { tabs.runs.ensureLoaded(checkout: request.checkout, projectPath: request.projectPath) }
    }
}

/// The accent-tile header every "new"/editor sheet in Clinic opens with (ADR-121's look).
private struct RunSheetHeader: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            AccentTile(symbol: symbol, size: 34, glyph: 17)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.semibold))
                Text(subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer()
        }
    }
}

// MARK: - Editor

/// One configuration while it is being edited. Compound members are held by `uid`, so renaming a new
/// configuration (which renames its id on save) cannot orphan a compound that includes it.
private struct EditableConfig: Identifiable, Equatable {
    struct EnvRow: Identifiable, Equatable { let id = UUID(); var key: String; var value: String }

    private(set) var uid = UUID()
    var id: String
    var isNew: Bool
    var name: String
    var icon: String
    var command: String
    var directory: String
    var env: [EnvRow]
    var rerun: Bool
    var device: RunDevicePlatform?
    var showDevice: Bool
    var members: [UUID]?
    var options: [EditableOption]
    var extra: [String: JSONValue]

    var isCompound: Bool { members != nil }

    init(_ c: RunConfiguration, isNew: Bool = false) {
        id = c.id; self.isNew = isNew; name = c.name; icon = c.symbol; command = c.command ?? ""
        directory = c.directory ?? ""; env = (c.env ?? [:]).sorted { $0.key < $1.key }.map { EnvRow(key: $0.key, value: $0.value) }
        rerun = c.reruns; device = c.device; showDevice = c.showDevice ?? false; members = nil
        options = (c.options ?? []).map(EditableOption.init); extra = c.extra
    }

    /// A copy under a new identity, named "‹name› Copy", that saves with an id of its own. A duplicated
    /// compound keeps its members.
    func duplicate() -> EditableConfig {
        var copy = self
        copy.uid = UUID(); copy.id = ""; copy.isNew = true
        copy.name = (name.isEmpty ? "Untitled" : name) + " Copy"
        copy.env = env.map { EnvRow(key: $0.key, value: $0.value) }
        return copy
    }
}

/// One option while it is being edited (ADR-237). Defaults are held per row for choices, so a choice's
/// default is a radio among its rows and a multi-choice's a set of checkboxes.
private struct EditableOption: Identifiable, Equatable {
    struct ChoiceRow: Identifiable, Equatable { let id = UUID(); var label: String; var value: String; var isDefault: Bool }

    let uid = UUID()
    var id: UUID { uid }
    /// The placeholder's name.
    var key: String
    var label: String
    var kind: RunOption.Kind
    var choices: [ChoiceRow]
    var ifTrue: String
    var ifFalse: String
    var defaultOn: Bool
    var defaultText: String
    var extra: [String: JSONValue]

    init(_ o: RunOption) {
        key = o.id; label = o.label ?? ""; kind = o.kind; ifTrue = o.ifTrue ?? ""; ifFalse = o.ifFalse ?? ""; extra = o.extra
        let d = RunOptions.defaultValue(for: o)
        let explicit = o.defaultValue != nil
        choices = o.choices.map { c in
            let on: Bool = switch d {
            case .text(let v): explicit && o.kind == .choice && v == c.value
            case .list(let vs): vs.contains(c.value)
            case .flag: false
            }
            return ChoiceRow(label: c.label == c.value ? "" : c.label, value: c.value, isDefault: on)
        }
        defaultOn = d == .flag(true)
        defaultText = o.kind == .text ? RunOptions.raw(o, d) : ""
    }

    init(kind: RunOption.Kind, key: String) {
        self.init(RunOption(id: key, kind: kind, choices: kind == .choice || kind == .multi ? [.init(label: "", value: "")] : []))
        if kind == .choice || kind == .multi { choices = [ChoiceRow(label: "", value: "", isDefault: false)] }
    }

    var hasChoices: Bool { kind == .choice || kind == .multi }

    func option() -> RunOption {
        let trimmed = key.trimmingCharacters(in: .whitespaces)
        var o = RunOption(id: trimmed, label: label.trimmingCharacters(in: .whitespaces).isEmpty ? nil : label.trimmingCharacters(in: .whitespaces),
                          kind: kind)
        if hasChoices {
            o.choices = choices.map { r in
                let l = r.label.trimmingCharacters(in: .whitespaces)
                return .init(label: l.isEmpty ? (r.value.isEmpty ? "None" : r.value) : l, value: r.value)
            }
        }
        switch kind {
        case .choice: o.defaultValue = choices.first(where: \.isDefault).map { .text($0.value) }
        case .multi:
            let on = choices.filter(\.isDefault).map(\.value)
            o.defaultValue = on.isEmpty ? nil : .list(on)
        case .boolean:
            o.ifTrue = ifTrue.isEmpty ? nil : ifTrue
            o.ifFalse = ifFalse.isEmpty ? nil : ifFalse
            o.defaultValue = defaultOn ? .flag(true) : nil
        case .text: o.defaultValue = defaultText.isEmpty ? nil : .text(defaultText)
        }
        o.extra = extra
        return o
    }
}

struct RunEditorSheet: View {
    @Environment(TabStore.self) private var tabs
    @Environment(\.dismiss) private var dismiss
    let context: RunContext
    let onImport: () -> Void

    @State private var configs: [EditableConfig] = []
    @State private var selection: UUID?
    @State private var loaded = false
    @State private var saveError: String?
    @State private var browsingIcon: IconTarget?

    /// The icon browser's target, while it is open (ADR-125).
    private struct IconTarget: Identifiable { let id: UUID }

    var body: some View {
        VStack(spacing: 0) {
            RunSheetHeader(symbol: "play.fill", title: "Run Configurations",
                           subtitle: context.projectName + " · " + RunConfigurationFile.relativePath)
                .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 16)
            Divider()
            if let error = context.fileError {
                ContentUnavailableView {
                    Label("run.json can’t be read", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error + "\nFix the file, or ask Claude to; Clinic won’t overwrite it.")
                } actions: {
                    Button("Reveal run.json") { tabs.revealRunFile(context) }
                }
                .frame(maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    list.frame(width: 236)
                    Divider()
                    detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            Divider()
            footer.padding(.horizontal, 20).padding(.vertical, 14)
        }
        .frame(width: 800, height: 600)
        .onAppear(perform: load)
        // `-ClinicBrowseIconOnLaunch YES` (ADR-038): open the symbol browser on the first configuration,
        // which is a sheet inside a sheet and so beyond a smoke run's reach otherwise.
        .task {
            guard UserDefaults.standard.bool(forKey: "ClinicBrowseIconOnLaunch"), let first = configs.first else { return }
            try? await Task.sleep(for: .seconds(2))
            browsingIcon = IconTarget(id: first.uid)
        }
        .sheet(item: $browsingIcon) { target in
            SymbolBrowser(initial: configs.first { $0.uid == target.id }?.icon ?? "play.fill") { name in
                if let j = configs.firstIndex(where: { $0.uid == target.id }) { configs[j].icon = name }
            }
        }
    }

    // MARK: List

    private var list: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(configs) { c in
                    HStack(spacing: 9) {
                        AccentTile(symbol: SFSymbolCatalog.resolved(c.icon), size: 26, glyph: 14)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.name.isEmpty ? "Untitled" : c.name).lineLimit(1)
                            Text(subtitle(c)).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)
                    .tag(c.uid)
                    .contextMenu {
                        Button("Duplicate") { duplicate(c.uid) }
                        Button("Delete") { selection = c.uid; remove() }
                    }
                }
                .onMove { configs.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.sidebar)
            Divider()
            HStack(spacing: 2) {
                Menu {
                    Button("New Configuration") { add(RunConfiguration(id: "", name: "New Configuration", command: "")) }
                    Button("New Compound") { addCompound() }
                    let suggestions = tabs.runs.suggestions(checkout: context.checkout, projectPath: context.projectPath)
                        .filter { s in !configs.contains { $0.command == s.command } }
                    if !suggestions.isEmpty {
                        Section("Detected") {
                            ForEach(suggestions) { s in
                                Button { add(s) } label: { Text(s.name); Text(s.command ?? "") }
                            }
                        }
                    }
                } label: { Image(systemName: "plus") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(.horizontal, 6)
                Button { remove() } label: { Image(systemName: "minus") }
                    .buttonStyle(.borderless).disabled(selection == nil).padding(.horizontal, 6)
                Button { if let uid = selection { duplicate(uid) } } label: { Image(systemName: "plus.square.on.square") }
                    .buttonStyle(.borderless).disabled(selection == nil).padding(.horizontal, 6)
                    .keyboardShortcut("d", modifiers: .command).help("Duplicate (⌘D)")
                Spacer()
                if (tabs.runs.importCounts[context.projectPath] ?? 0) > 0 {
                    Button("Import…", action: onImport).buttonStyle(.borderless).font(.callout).padding(.trailing, 8)
                }
            }
            .frame(height: 30)
        }
        .background(Color.primary.opacity(0.03))
    }

    private func subtitle(_ c: EditableConfig) -> String {
        if let members = c.members {
            let names = members.compactMap { uid in configs.first { $0.uid == uid }?.name }
            return names.isEmpty ? "No members" : names.joined(separator: " + ")
        }
        return c.command.isEmpty ? "No command" : c.command
    }

    // MARK: Detail

    @ViewBuilder private var detail: some View {
        if let i = configs.firstIndex(where: { $0.uid == selection }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    row("Name") { TextField("Name", text: $configs[i].name).textFieldStyle(.roundedBorder) }
                    row("Icon") { iconPicker(for: i) }
                    if configs[i].isCompound { membersEditor(for: i) } else { commandEditor(for: i) }
                }
                .padding(.horizontal, 24).padding(.vertical, 20)
            }
        } else {
            ContentUnavailableView {
                Label(configs.isEmpty ? "No configurations yet" : "Nothing selected", systemImage: "play.rectangle")
            } description: {
                Text(configs.isEmpty ? "Add one with +, pick a detected one, or let Claude write them." : "Choose a configuration on the left.")
            } actions: {
                if configs.isEmpty {
                    Button { dismiss(); tabs.setUpRunsWithClaude(projectPath: context.projectPath) } label: {
                        Label("Set Up with Claude…", systemImage: "sparkles")
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                }
            }
        }
    }

    private func row<C: View>(_ label: String, top: Bool = false, @ViewBuilder content: () -> C) -> some View {
        HStack(alignment: top ? .firstTextBaseline : .center, spacing: 12) {
            Text(label).foregroundStyle(.secondary).frame(width: 96, alignment: .trailing)
            VStack(alignment: .leading, spacing: 6) { content() }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func iconPicker(for i: Int) -> some View {
        let current = configs[i].icon
        let known = SFSymbolCatalog.exists(current)
        // The configuration's own icon leads, whether or not it is one of the quick picks: an agent
        // writes `run.json`, and it reaches well beyond any row that fits here (ADR-125).
        let quick = SFSymbolCatalog.suggested.contains(current) ? SFSymbolCatalog.suggested : [current] + SFSymbolCatalog.suggested
        return VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 6), count: 12), alignment: .leading, spacing: 6) {
                ForEach(Array(quick.prefix(24)), id: \.self) { symbol in
                    let on = current == symbol
                    Button { configs[i].icon = symbol } label: {
                        Image(systemName: SFSymbolCatalog.resolved(symbol))
                            .font(.system(size: 13))
                            .frame(width: 28, height: 28)
                            .foregroundStyle(on ? Color.accent : Color.secondary)
                            .background(on ? Color.accent.opacity(0.16) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(on ? Color.accent.opacity(0.5) : .clear))
                    }
                    .buttonStyle(.plain)
                    .help(symbol)
                }
            }
            HStack(spacing: 8) {
                Button("Browse Symbols…") { browsingIcon = IconTarget(id: configs[i].uid) }
                    .controlSize(.small)
                SymbolVariantControl(symbol: $configs[i].icon)
                if known {
                    Text(current).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            if !known {
                Label("“\(current)” isn’t a symbol on this Mac, so the play glyph stands in. Browse for one, or type its exact name.",
                      systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func commandEditor(for i: Int) -> some View {
        row("Command", top: true) {
            TextEditor(text: $configs[i].command)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(5)
                .frame(height: 64)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)))
            Label("Saving lets Claude run this from a session in \(context.projectName).", systemImage: "checkmark.shield")
                .font(.caption).foregroundStyle(.secondary)
        }
        row("Device") {
            Picker("", selection: $configs[i].device) {
                Text("None").tag(RunDevicePlatform?.none)
                ForEach(RunDevicePlatform.allCases) { p in Text(p.title).tag(RunDevicePlatform?.some(p)) }
            }
            .labelsHidden()
            .fixedSize()
            if let platform = configs[i].device {
                Text("Clinic gets the device chosen in the toolbar ready, booting it if needed, and runs the command with \(platform.environmentKey) set.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if configs[i].device == .android {
                Toggle("Show the emulator in the panel on each run", isOn: $configs[i].showDevice)
                    .toggleStyle(.checkbox).controlSize(.small)
                Text("Opens its screen in the right panel, or brings it to the front when it is already open.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        row("Directory") {
            HStack(spacing: 6) {
                TextField(".", text: $configs[i].directory).textFieldStyle(.roundedBorder).font(.system(size: 12, design: .monospaced))
                Button("Choose…") { chooseDirectory(for: i) }
            }
        }
        row("Environment", top: true) { envEditor(for: i) }
        row("Options", top: true) { optionsEditor(for: i) }
        row("") {
            Toggle("Re-run after each turn that changes files", isOn: $configs[i].rerun).toggleStyle(.switch).controlSize(.small)
            Text("Only when it has already run in that checkout.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func envEditor(for i: Int) -> some View {
        VStack(spacing: 0) {
            HStack { Text("Name").frame(maxWidth: .infinity, alignment: .leading); Text("Value").frame(maxWidth: .infinity, alignment: .leading) }
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.vertical, 4)
            ForEach($configs[i].env) { $row in
                Divider()
                HStack(spacing: 8) {
                    TextField("NAME", text: $row.key)
                    TextField("value", text: $row.value)
                }
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, design: .monospaced))
                .padding(.horizontal, 8).padding(.vertical, 5)
            }
            Divider()
            HStack(spacing: 2) {
                Button { configs[i].env.append(.init(key: "", value: "")) } label: { Image(systemName: "plus") }
                Button { if !configs[i].env.isEmpty { configs[i].env.removeLast() } } label: { Image(systemName: "minus") }
                    .disabled(configs[i].env.isEmpty)
                Spacer()
            }
            .buttonStyle(.borderless).padding(.horizontal, 6).frame(height: 24)
        }
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)))
    }

    // MARK: Options (ADR-237)

    private func optionsEditor(for i: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(configs[i].options) { option in
                optionCard(config: i, uid: option.uid)
            }
            Menu {
                ForEach(RunOption.Kind.allCases) { kind in
                    Button(kind.title) { addOption(kind, to: i) }
                }
            } label: { Label("Add Option", systemImage: "plus") }
            .menuStyle(.borderlessButton).fixedSize().controlSize(.small)
            Text("Write {{name}} in the command where each value goes. Clinic asks for the values before each run, remembers them, and also sets CLINIC_OPTION_NAME.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(optionWarnings(configs[i]), id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func optionBinding(config i: Int, uid: UUID) -> Binding<EditableOption> {
        Binding(get: { configs[i].options.first { $0.uid == uid } ?? EditableOption(kind: .text, key: "") },
                set: { new in if let j = configs[i].options.firstIndex(where: { $0.uid == uid }) { configs[i].options[j] = new } })
    }

    private func optionCard(config i: Int, uid: UUID) -> some View {
        let option = optionBinding(config: i, uid: uid)
        let key = option.wrappedValue.key.trimmingCharacters(in: .whitespaces)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField("name", text: option.key)
                    .textFieldStyle(.roundedBorder).font(.system(size: 11.5, design: .monospaced)).frame(width: 110)
                    .help("The placeholder: {{name}} in the command")
                TextField("Label", text: option.label).textFieldStyle(.roundedBorder)
                Picker("", selection: option.kind) {
                    ForEach(RunOption.Kind.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden().fixedSize()
                .onChange(of: option.wrappedValue.kind) { _, kind in
                    if kind == .choice || kind == .multi, option.wrappedValue.choices.isEmpty {
                        option.wrappedValue.choices = [.init(label: "", value: "", isDefault: false)]
                    }
                }
                Button { insertPlaceholder(key, into: i) } label: { Image(systemName: "curlybraces") }
                    .buttonStyle(.borderless).disabled(!RunOption.isValidId(key))
                    .help("Add {{\(key)}} to the end of the command")
                Button { configs[i].options.removeAll { $0.uid == uid } } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).help("Remove this option")
            }
            switch option.wrappedValue.kind {
            case .choice, .multi: choicesTable(option)
            case .boolean:
                HStack(spacing: 6) {
                    TextField("When on, e.g. --verbose", text: option.ifTrue)
                    TextField("When off (usually empty)", text: option.ifFalse)
                }
                .textFieldStyle(.roundedBorder).font(.system(size: 11.5, design: .monospaced))
                Toggle("On by default", isOn: option.defaultOn).toggleStyle(.checkbox).controlSize(.small)
            case .text:
                TextField("Default value", text: option.defaultText)
                    .textFieldStyle(.roundedBorder).font(.system(size: 11.5, design: .monospaced))
                Text("Inserted quoted, as one argument.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
    }

    private func choicesTable(_ option: Binding<EditableOption>) -> some View {
        let single = option.wrappedValue.kind == .choice
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Label").frame(maxWidth: .infinity, alignment: .leading)
                Text("Inserts").frame(maxWidth: .infinity, alignment: .leading)
                Text("Default").frame(width: 48)
            }
            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.vertical, 4)
            ForEach(option.choices) { $row in
                Divider()
                HStack(spacing: 8) {
                    TextField(row.value.isEmpty ? "None" : row.value, text: $row.label)
                    TextField("nothing", text: $row.value).font(.system(size: 11.5, design: .monospaced))
                    Toggle("", isOn: Binding(get: { row.isDefault }, set: { on in
                        // A choice has one default: turning a row on turns the others off.
                        if single, on { for j in option.wrappedValue.choices.indices { option.wrappedValue.choices[j].isDefault = false } }
                        if let j = option.wrappedValue.choices.firstIndex(where: { $0.id == row.id }) { option.wrappedValue.choices[j].isDefault = on }
                    }))
                    .toggleStyle(.checkbox).labelsHidden().frame(width: 48)
                }
                .textFieldStyle(.plain)
                .padding(.horizontal, 8).padding(.vertical, 5)
            }
            Divider()
            HStack(spacing: 2) {
                Button { option.wrappedValue.choices.append(.init(label: "", value: "", isDefault: false)) } label: { Image(systemName: "plus") }
                Button { if !option.wrappedValue.choices.isEmpty { option.wrappedValue.choices.removeLast() } } label: { Image(systemName: "minus") }
                    .disabled(option.wrappedValue.choices.count <= 1)
                Spacer()
                Text(single ? "Without a default, the first is picked." : "Picked values are joined by spaces.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless).padding(.horizontal, 6).frame(height: 24)
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.08)))
    }

    private func addOption(_ kind: RunOption.Kind, to i: Int) {
        let taken = Set(configs[i].options.map(\.key))
        var n = 1
        var key = kind == .boolean ? "flag" : "option"
        while taken.contains(key) { n += 1; key = (kind == .boolean ? "flag" : "option") + "\(n)" }
        configs[i].options.append(EditableOption(kind: kind, key: key))
    }

    private func insertPlaceholder(_ key: String, into i: Int) {
        let placeholder = "{{\(key)}}"
        let command = configs[i].command
        guard !command.contains(placeholder) else { return }
        configs[i].command = command.isEmpty || command.hasSuffix(" ") ? command + placeholder : command + " " + placeholder
    }

    /// What is legal but probably a mistake: a placeholder no option fills, an option the command never uses.
    private func optionWarnings(_ c: EditableConfig) -> [String] {
        let keys = c.options.map { $0.key.trimmingCharacters(in: .whitespaces) }
        let used = RunOptions.placeholders(in: c.command)
        var out: [String] = []
        for p in used where !keys.contains(p) { out.append("{{\(p)}} has no option, so it runs as written.") }
        for k in keys where RunOption.isValidId(k) && !used.contains(k) { out.append("The command doesn’t use {{\(k)}}, so it changes nothing but CLINIC_OPTION_\(k.uppercased()).") }
        return out
    }

    private func membersEditor(for i: Int) -> some View {
        row("Starts", top: true) {
            let candidates = configs.filter { !$0.isCompound && $0.uid != configs[i].uid }
            if candidates.isEmpty {
                Text("Add the configurations it should start first.").foregroundStyle(.secondary)
            }
            ForEach(candidates) { c in
                Toggle(c.name.isEmpty ? "Untitled" : c.name, isOn: Binding(
                    get: { configs[i].members?.contains(c.uid) ?? false },
                    set: { on in
                        var m = configs[i].members ?? []
                        if on { m.append(c.uid) } else { m.removeAll { $0 == c.uid } }
                        configs[i].members = m
                    }))
                .toggleStyle(.checkbox)
            }
            Text("All of them start at once, each in its own Run pane.").font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Button { tabs.revealRunFile(context) } label: { Label("Reveal run.json", systemImage: "doc") }
                .buttonStyle(.borderless).font(.callout)
            if let problem = validation ?? saveError {
                Text(problem).font(.caption).foregroundStyle(.orange).lineLimit(2)
            }
            Spacer()
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).controlSize(.large)
            Button("Save") { save() }.keyboardShortcut(.defaultAction).controlSize(.large)
                .disabled(context.fileError != nil || validation != nil)
        }
    }

    private var validation: String? {
        for c in configs {
            if c.name.trimmingCharacters(in: .whitespaces).isEmpty { return "Every configuration needs a name." }
            if c.isCompound, (c.members ?? []).isEmpty { return "“\(c.name)” starts nothing." }
            if !c.isCompound, c.command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "“\(c.name)” has no command." }
            guard !c.isCompound else { continue }
            var keys: Set<String> = []
            for o in c.options {
                let key = o.key.trimmingCharacters(in: .whitespaces)
                if !RunOption.isValidId(key) { return "“\(c.name)”: an option’s name may use only letters, digits, - and _." }
                if !keys.insert(key).inserted { return "“\(c.name)” has two options named \(key)." }
                if o.hasChoices, o.choices.isEmpty { return "“\(c.name)”: \(key) has no choices." }
                if o.hasChoices, Set(o.choices.map(\.value)).count != o.choices.count { return "“\(c.name)”: two of \(key)’s choices insert the same text." }
            }
        }
        return nil
    }

    // MARK: Model

    private func load() {
        guard !loaded else { return }
        loaded = true
        let file = context.file ?? RunConfigurationFile()
        var editable = file.configurations.map { EditableConfig($0) }
        for (i, c) in file.configurations.enumerated() where c.isCompound {
            editable[i].members = (c.compound ?? []).compactMap { id in editable.first { $0.id == id }?.uid }
        }
        configs = editable
        selection = configs.first?.uid
    }

    private func add(_ c: RunConfiguration) {
        var e = EditableConfig(c, isNew: true)
        if e.icon.isEmpty { e.icon = "play.fill" }
        configs.append(e)
        selection = e.uid
    }

    private func addCompound() {
        var e = EditableConfig(RunConfiguration(id: "", name: "New Compound", icon: "square.stack"), isNew: true)
        e.members = []
        configs.append(e)
        selection = e.uid
    }

    /// Inserts a copy right after the original and selects it.
    private func duplicate(_ uid: UUID) {
        guard let i = configs.firstIndex(where: { $0.uid == uid }) else { return }
        let copy = configs[i].duplicate()
        configs.insert(copy, at: i + 1)
        selection = copy.uid
    }

    private func remove() {
        guard let uid = selection, let i = configs.firstIndex(where: { $0.uid == uid }) else { return }
        configs.remove(at: i)
        for j in configs.indices { configs[j].members?.removeAll { $0 == uid } }
        selection = configs[safeIndex: min(i, configs.count - 1)]?.uid
    }

    private func chooseDirectory(for i: Int) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = URL(fileURLWithPath: context.checkout)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let root = context.checkout.hasSuffix("/") ? context.checkout : context.checkout + "/"
        configs[i].directory = url.path == context.checkout ? "" : url.path.hasPrefix(root) ? String(url.path.dropFirst(root.count)) : url.path
    }

    private func save() {
        var file = context.file ?? RunConfigurationFile()
        var taken = Set(configs.filter { !$0.isNew }.map(\.id))
        var ids: [UUID: String] = [:]
        for c in configs {
            if c.isNew || c.id.isEmpty {
                let id = RunConfiguration.makeId(from: c.name, avoiding: taken)
                taken.insert(id)
                ids[c.uid] = id
            } else {
                ids[c.uid] = c.id
            }
        }
        file.configurations = configs.map { c in
            var out = RunConfiguration(id: ids[c.uid] ?? c.id, name: c.name.trimmingCharacters(in: .whitespaces),
                                       icon: c.icon == "play.fill" ? nil : c.icon)
            if let members = c.members {
                out.compound = members.compactMap { ids[$0] }
            } else {
                out.command = c.command.trimmingCharacters(in: .whitespacesAndNewlines)
                let dir = c.directory.trimmingCharacters(in: .whitespaces)
                out.directory = dir.isEmpty || dir == "." ? nil : dir
                let env = Dictionary(c.env.filter { !$0.key.isEmpty }.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })
                out.env = env.isEmpty ? nil : env
                out.rerunAfterTurn = c.rerun ? true : nil
                out.device = c.device
                out.showDevice = c.showDevice ? true : nil
                out.options = c.options.isEmpty ? nil : c.options.map { $0.option() }
            }
            out.extra = c.extra
            return out
        }
        if let d = file.defaultId, file.configuration(d) == nil { file.defaultId = nil }
        do {
            try tabs.runs.save(file, checkout: context.checkout, projectPath: context.projectPath)
            dismiss()
        } catch {
            saveError = "Couldn’t save: \(error.localizedDescription)"
        }
    }
}

private extension Array {
    subscript(safeIndex index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

// MARK: - Import

/// A one-time copy of the project's IDE run configurations into `run.json`, with a reason for everything
/// that cannot come across (ADR-122).
struct RunImportSheet: View {
    @Environment(TabStore.self) private var tabs
    @Environment(\.dismiss) private var dismiss
    let context: RunContext
    @State private var candidates: [RunImportCandidate] = []
    @State private var chosen: Set<String> = []
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            RunSheetHeader(symbol: "square.and.arrow.down", title: "Import Run Configurations",
                           subtitle: "Found \(candidates.count) in \(context.projectName) · copied once into \(RunConfigurationFile.relativePath)")
                .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 16)
            Divider()
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(candidates) { c in row(c) }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
            }
            .frame(maxHeight: .infinity)
            Divider()
            HStack(spacing: 8) {
                Button { dismiss(); tabs.setUpRunsWithClaude(projectPath: context.projectPath) } label: {
                    Label("Set Up with Claude…", systemImage: "sparkles")
                }
                .buttonStyle(.borderless).foregroundStyle(Color.accent)
                if let error { Text(error).font(.caption).foregroundStyle(.orange) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).controlSize(.large)
                Button("Import \(chosen.count)") { importChosen() }.keyboardShortcut(.defaultAction).controlSize(.large)
                    .disabled(chosen.isEmpty || context.fileError != nil)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
        .frame(width: 620, height: 500)
        .task {
            let root = URL(fileURLWithPath: context.projectPath)
            let found = await Task.detached { RunImporter.candidates(in: root) }.value
            candidates = found
            chosen = Set(found.filter { $0.configuration != nil && $0.defaultSelected }.map(\.id))
        }
    }

    private func row(_ c: RunImportCandidate) -> some View {
        let importable = c.configuration != nil
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Toggle("", isOn: Binding(get: { chosen.contains(c.id) }, set: { on in
                // A compound brings its members with it; they are what it starts.
                if on { chosen.insert(c.id); chosen.formUnion(c.memberIds) } else { chosen.remove(c.id) }
            }))
            .toggleStyle(.checkbox).labelsHidden().disabled(!importable)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(c.name)
                    Text(c.kindLabel).font(.caption).foregroundStyle(.secondary)
                }
                if let problem = c.problem {
                    Text(problem).font(.caption).foregroundStyle(importable ? Color.orange : Color.secondary)
                } else if let command = c.configuration?.command {
                    Text(command).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                } else if let members = c.configuration?.compound {
                    Text(members.joined(separator: " + ") + ", at once").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(chosen.contains(c.id) ? Color.primary.opacity(0.04) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .opacity(importable ? 1 : 0.55)
    }

    private func importChosen() {
        let selected = candidates.filter { chosen.contains($0.id) }
        let merged = RunImporter.importing(selected, into: context.file ?? RunConfigurationFile())
        do {
            try tabs.runs.save(merged, checkout: context.checkout, projectPath: context.projectPath)
            dismiss()
        } catch {
            self.error = "Couldn’t save: \(error.localizedDescription)"
        }
    }
}

// MARK: - Picker (⌃⌘R)

/// Chooses what ⌘R runs. ↩ chooses, ⌘↩ chooses and runs; a detected entry can only be run. With nothing
/// configured it is also where ⌘R lands, so it offers the ways to set configurations up.
struct RunPickerSheet: View {
    @Environment(TabStore.self) private var tabs
    @Environment(\.dismiss) private var dismiss
    let context: RunContext
    let onEdit: () -> Void
    /// A configuration that takes options asks for them in this same sheet, rather than closing it and
    /// opening another (ADR-237).
    let onOptions: (String) -> Void
    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private struct Item: Identifiable {
        let config: RunConfiguration
        let detected: Bool
        var id: String { (detected ? "d:" : "c:") + config.id + (config.command ?? "") }
    }

    private var items: [Item] {
        let saved = (context.file?.configurations ?? []).map { Item(config: $0, detected: false) }
        let detected = tabs.runs.suggestions(checkout: context.checkout, projectPath: context.projectPath).map { Item(config: $0, detected: true) }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = saved + detected
        guard !q.isEmpty else { return all }
        return all.filter { $0.config.name.lowercased().contains(q) || ($0.config.command ?? "").lowercased().contains(q) }
    }

    var body: some View {
        let selectedId = tabs.runs.selectedConfiguration(projectPath: context.projectPath, in: context.file)?.id
        VStack(spacing: 0) {
            TextField("Choose what ⌘R runs in \(context.projectName)", text: $query)
                .textFieldStyle(.plain).font(.title3).padding(12)
                .focused($focused)
                .onSubmit { choose(run: NSEvent.modifierFlags.contains(.command)) }
                .onChange(of: query) { highlighted = 0 }
                .onKeyPress(.downArrow) { highlighted = min(highlighted + 1, max(items.count - 1, 0)); return .handled }
                .onKeyPress(.upArrow) { highlighted = max(highlighted - 1, 0); return .handled }
                .onKeyPress(.escape) { dismiss(); return .handled }
            Divider()
            if items.isEmpty {
                ContentUnavailableView {
                    Label(query.isEmpty ? "Nothing to run yet" : "No matches", systemImage: "play.rectangle")
                } description: {
                    Text(query.isEmpty ? "Claude can read the build and write this project’s run configurations." : "")
                }
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                        HStack(spacing: 9) {
                            AccentTile(symbol: item.config.uiSymbol, size: 24, glyph: 12)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.config.name).lineLimit(1)
                                Text(item.config.command ?? (item.config.compound ?? []).joined(separator: " + "))
                                    .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if item.detected {
                                Text("detected").font(.caption2).foregroundStyle(.secondary)
                                    .padding(.horizontal, 5).padding(.vertical, 1).background(.quaternary, in: Capsule())
                            } else if item.config.id == selectedId {
                                Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(Color.accent)
                            }
                            RunStatusGlyph(run: tabs.runs.run(of: item.config, checkout: context.checkout), idleSymbol: "", size: 11)
                        }
                        .padding(.vertical, 2)
                        .listRowBackground(i == highlighted ? Color.accent.opacity(0.2) : Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { highlighted = i; choose(run: false) }
                    }
                }
                .listStyle(.plain)
            }
            Divider()
            HStack(spacing: 14) {
                Button { dismiss(); tabs.setUpRunsWithClaude(projectPath: context.projectPath) } label: { Label("Set Up with Claude…", systemImage: "sparkles") }
                Button("Edit Configurations…", action: onEdit).disabled(context.fileError != nil)
                Spacer()
                Text("↩ Choose   ⌘↩ Run").font(.caption).foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless).font(.callout)
            .padding(.horizontal, 12).frame(height: 36)
        }
        .frame(width: 560, height: 420)
        .onAppear { focused = true }
    }

    private func choose(run: Bool) {
        guard items.indices.contains(highlighted) else { return }
        let item = items[highlighted]
        if item.detected {
            tabs.run(item.config, in: context)
        } else {
            tabs.runs.select(item.config.id, projectPath: context.projectPath)
            if run, !tabs.optionMembers(of: item.config, in: context).isEmpty, !NSEvent.modifierFlags.contains(.option) {
                onOptions(item.config.id); return
            }
            if run { tabs.run(item.config, in: context, ask: false) }
        }
        dismiss()
    }
}

// MARK: - Options (ADR-237)

/// Asked before a configuration with options runs from the UI: one control per option, filled in from
/// the last run, and the command as it will run. ↩ runs; the values are remembered for next time.
struct RunOptionsSheet: View {
    @Environment(TabStore.self) private var tabs
    @Environment(\.dismiss) private var dismiss
    let context: RunContext
    let configId: String
    let onEdit: () -> Void

    /// Each member's values by configuration id: one entry, or one per member of a compound.
    @State private var values: [String: [String: RunOptionValue]] = [:]
    @State private var loaded = false

    private var config: RunConfiguration? { context.file?.configuration(configId) }
    private var members: [RunConfiguration] { config.map { tabs.optionMembers(of: $0, in: context) } ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            RunSheetHeader(symbol: config?.uiSymbol ?? "play.fill", title: "Run " + (config?.name ?? configId),
                           subtitle: context.projectName + (RunCheckout.worktreeName(checkout: context.checkout, projectPath: context.projectPath).map { " · " + $0 } ?? ""))
                .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 16)
            Divider()
            if let config, !members.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(members) { member in
                            VStack(alignment: .leading, spacing: 12) {
                                if config.isCompound {
                                    Label(member.name, systemImage: member.uiSymbol).font(.headline)
                                }
                                ForEach(member.options ?? []) { option in
                                    optionRow(option, of: member)
                                }
                                preview(member)
                            }
                        }
                    }
                    .padding(.horizontal, 24).padding(.vertical, 18)
                }
                .frame(maxHeight: .infinity)
            } else {
                ContentUnavailableView("Nothing to ask", systemImage: "slider.horizontal.3",
                                       description: Text("This configuration no longer has options."))
                    .frame(maxHeight: .infinity)
            }
            Divider()
            HStack(spacing: 10) {
                Button("Reset to Defaults") {
                    for member in members { values[member.id] = RunOptions.values(for: member) }
                }
                .buttonStyle(.borderless).font(.callout).disabled(members.isEmpty)
                Button("Edit Configuration…", action: onEdit).buttonStyle(.borderless).font(.callout)
                    .disabled(context.fileError != nil)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).controlSize(.large)
                Button("Run") { run() }.keyboardShortcut(.defaultAction).controlSize(.large).disabled(config == nil)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
        .frame(width: 560, height: height)
        .onAppear(perform: load)
        // `-ClinicRunOptionsOnLaunch 'screen=Perk;autoplay=true;extras=--fps|--god'` (ADR-038): sets these
        // values two seconds after the sheet opens and presses Run, the click a smoke run cannot make. Not
        // JSON: the argument domain reads a value starting with `{` as a property list and drops it.
        .task {
            guard let spec = UserDefaults.standard.string(forKey: "ClinicRunOptionsOnLaunch"), !spec.isEmpty else { return }
            try? await Task.sleep(for: .seconds(2))
            var given: [String: RunOptionValue] = [:]
            for pair in spec.split(separator: ";") {
                guard let eq = pair.firstIndex(of: "=") else { continue }
                let value = String(pair[pair.index(after: eq)...])
                given[String(pair[..<eq])] = value.contains("|") ? .list(value.split(separator: "|").map(String.init)) : .text(value)
            }
            for member in members {
                for option in member.options ?? [] {
                    if let v = given[option.id].flatMap({ RunOptions.validated($0, for: option) }) { values[member.id, default: [:]][option.id] = v }
                }
            }
            try? await Task.sleep(for: .seconds(1))
            run()
        }
    }

    /// Tall enough for every row without scrolling, up to a cap.
    private var height: CGFloat {
        let rows = members.reduce(0) { total, m in
            total + (m.options ?? []).reduce(0) { $0 + ($1.kind == .multi ? max(1, $1.choices.count) * 22 + 6 : 34) }
        }
        return min(640, max(280, 190 + CGFloat(rows) + CGFloat(members.count) * 60))
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        for member in members { values[member.id] = tabs.runs.rememberedOptions(member, projectPath: context.projectPath) }
    }

    private func run() {
        guard let config else { return }
        dismiss()
        tabs.run(config, in: context, options: values)
    }

    // MARK: Rows

    private func binding(_ option: RunOption, of member: RunConfiguration) -> Binding<RunOptionValue> {
        Binding(get: { values[member.id]?[option.id] ?? RunOptions.defaultValue(for: option) },
                set: { values[member.id, default: [:]][option.id] = $0 })
    }

    @ViewBuilder private func optionRow(_ option: RunOption, of member: RunConfiguration) -> some View {
        let value = binding(option, of: member)
        HStack(alignment: option.kind == .multi ? .firstTextBaseline : .center, spacing: 12) {
            Text(option.kind == .boolean ? "" : option.title)
                .foregroundStyle(.secondary).frame(width: 110, alignment: .trailing)
            Group {
                switch option.kind {
                case .choice: choiceControl(option, value: value)
                case .boolean:
                    Toggle(option.title, isOn: Binding(get: { value.wrappedValue == .flag(true) },
                                                       set: { value.wrappedValue = .flag($0) }))
                        .toggleStyle(.checkbox)
                case .text:
                    TextField(option.title, text: Binding(get: { if case .text(let s) = value.wrappedValue { s } else { "" } },
                                                          set: { value.wrappedValue = .text($0) }))
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .onSubmit(run)
                case .multi: multiControl(option, value: value)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Segments when a few short labels fit across the sheet, else a pop-up.
    @ViewBuilder private func choiceControl(_ option: RunOption, value: Binding<RunOptionValue>) -> some View {
        let selection = Binding<String>(get: { if case .text(let s) = value.wrappedValue { s } else { "" } },
                                        set: { value.wrappedValue = .text($0) })
        let fits = option.choices.count <= 4 && option.choices.reduce(0) { $0 + $1.label.count } <= 40
        let picker = Picker(option.title, selection: selection) {
            ForEach(option.choices, id: \.value) { Text($0.label).tag($0.value) }
        }
        .labelsHidden()
        if fits { picker.pickerStyle(.segmented).fixedSize() } else { picker.pickerStyle(.menu).fixedSize() }
    }

    private func multiControl(_ option: RunOption, value: Binding<RunOptionValue>) -> some View {
        let picked: [String] = if case .list(let a) = value.wrappedValue { a } else { [] }
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(option.choices, id: \.value) { choice in
                Toggle(choice.label, isOn: Binding(get: { picked.contains(choice.value) }, set: { on in
                    let set = on ? Set(picked).union([choice.value]) : Set(picked).subtracting([choice.value])
                    value.wrappedValue = .list(option.choices.map(\.value).filter(set.contains))
                }))
                .toggleStyle(.checkbox)
            }
        }
    }

    /// The command as it will run, so a flag's effect is visible before ↩.
    private func preview(_ member: RunConfiguration) -> some View {
        let command = RunOptions.resolve(member, values: values[member.id] ?? [:], shell: RunLaunch.userShell)
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("Runs").foregroundStyle(.secondary).frame(width: 110, alignment: .trailing)
            Text(command)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
        }
        .padding(.top, 4)
    }
}
