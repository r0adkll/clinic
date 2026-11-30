import AppKit
import SwiftUI
import ClinicCore

/// Every rebindable command (ADR-073). Defaults are the chords ADR-036 and later ADRs assigned.
enum ShortcutAction: String, CaseIterable, Identifiable {
    case newSession, newSessionInFolder, newChat, newShell, newWindow, closeTab
    case renameSession, toggleFavorite, archiveSession, undoArchive, stopSession, forkSession, backgroundSession, sessionDetails, replaySession, jumpToSession, moveTabToNewWindow
    case tasks, mcpServers, marketplace, automations, sounds, selectSessions, notifications, caffeine, toggleSoundPacks, nextProjectGroup, previousProjectGroup
    case togglePanel, newTerminal, toggleDiffPage = "toggleGitPage", toggleEditor, toggleAttachments, toggleGrill, togglePRPage
    /// A view opened beside Claude rather than in the right panel: each opener's chord with ⌥ (ADR-220).
    case terminalBeside, newTerminalBeside, diffBeside, filesBeside, mediaBeside, grillBeside, prBeside
    /// Moving between sessions without the sidebar (ADR-220): most recently used, and in sidebar order.
    case nextSession, previousSession, nextOpenSession, previousOpenSession
    case togglePanelVisibility, toggleFileTree, cycleMarkdownView, quickLookImage, copyGrillRound, nextPanelTab, previousPanelTab, closePanelTab, nextTab, previousTab
    /// Reading a diff (ADR-188): in the Diff panel and a pull request's Files tab.
    case nextDiffChange, previousDiffChange, nextDiffFile, previousDiffFile, markDiffFileViewed
    case run, stopRun, chooseRunConfiguration, runWithLastOptions

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newSession: "New Session"
        case .newSessionInFolder: "New Session in Folder…"
        case .newChat: "New Chat"
        case .newShell: "New Terminal Tab"
        case .newWindow: "New Window"
        case .closeTab: "Close Tab"
        case .renameSession: "Rename Session…"
        case .toggleFavorite: "Add to / Remove from Favorites"
        case .archiveSession: "Archive Session"
        case .undoArchive: "Undo Archive"
        case .stopSession: "Stop Session"
        case .forkSession: "Fork Session"
        case .backgroundSession: "Background This Session"
        case .sessionDetails: "Session Details…"
        case .replaySession: "Replay Session…"
        case .jumpToSession: "Jump to Session…"
        case .moveTabToNewWindow: "Move Session to New Window"
        case .tasks: "Tasks"
        case .mcpServers: "MCP Servers"
        case .marketplace: "Marketplace"
        case .automations: "Automations"
        case .sounds: "Sounds"
        case .selectSessions: "Select Sessions"
        case .notifications: "Notifications"
        case .caffeine: "Turn Caffeine On or Off"
        case .toggleSoundPacks: "Turn Sound Packs On or Off"
        case .nextProjectGroup: "Next Project Group"
        case .previousProjectGroup: "Previous Project Group"
        case .togglePanel: "Terminal Panel Tab"
        case .newTerminal: "New Terminal Panel Tab"
        case .toggleDiffPage: "Diff Panel Tab"
        case .toggleEditor: "Files Panel Tab"
        case .toggleAttachments: "Media Panel Tab"
        case .toggleGrill: "Grill Panel Tab"
        case .togglePRPage: "Pull Request Panel Tab"
        case .togglePanelVisibility: "Show / Hide Panel"
        case .toggleFileTree: "Show / Hide Browser List"
        case .cycleMarkdownView: "Cycle Markdown View"
        case .quickLookImage: "Quick Look Media"
        case .copyGrillRound: "Copy Grill Round as Markdown"
        case .nextDiffChange: "Next Change in Diff"
        case .previousDiffChange: "Previous Change in Diff"
        case .nextDiffFile: "Next File in Diff"
        case .previousDiffFile: "Previous File in Diff"
        case .markDiffFileViewed: "Mark Diff File Viewed"
        case .nextPanelTab: "Next Panel Tab"
        case .previousPanelTab: "Previous Panel Tab"
        case .closePanelTab: "Close Panel Tab"
        case .nextTab: "Next Tab"
        case .previousTab: "Previous Tab"
        case .terminalBeside: "Terminal Beside Claude"
        case .newTerminalBeside: "New Terminal Beside Claude"
        case .diffBeside: "Diff Beside Claude"
        case .filesBeside: "Files Beside Claude"
        case .mediaBeside: "Media Beside Claude"
        case .grillBeside: "Grill Beside Claude"
        case .prBeside: "Pull Request Beside Claude"
        case .nextSession: "Next Session (Most Recent)"
        case .previousSession: "Previous Session (Most Recent)"
        case .nextOpenSession: "Next Open Session"
        case .previousOpenSession: "Previous Open Session"
        case .run: "Run"
        case .stopRun: "Stop Run"
        case .chooseRunConfiguration: "Choose Run Configuration…"
        case .runWithLastOptions: "Run with Last Options"
        }
    }

    var section: String {
        switch self {
        case .newSession, .newSessionInFolder, .newChat, .newShell, .newWindow, .closeTab: "File"
        case .renameSession, .toggleFavorite, .archiveSession, .undoArchive, .stopSession, .forkSession, .backgroundSession, .sessionDetails, .replaySession, .jumpToSession, .moveTabToNewWindow: "Session"
        case .tasks, .mcpServers, .marketplace, .automations, .sounds, .selectSessions, .notifications, .caffeine, .toggleSoundPacks, .nextProjectGroup, .previousProjectGroup: "View"
        case .togglePanel, .newTerminal, .toggleDiffPage, .toggleEditor, .toggleAttachments, .toggleGrill, .togglePRPage,
             .togglePanelVisibility, .toggleFileTree, .cycleMarkdownView, .quickLookImage, .copyGrillRound,
             .nextPanelTab, .previousPanelTab, .closePanelTab,
             .terminalBeside, .newTerminalBeside, .diffBeside, .filesBeside, .mediaBeside, .grillBeside, .prBeside,
             .nextDiffChange, .previousDiffChange, .nextDiffFile, .previousDiffFile, .markDiffFileViewed: "Panel"
        case .nextTab, .previousTab, .nextSession, .previousSession, .nextOpenSession, .previousOpenSession: "Tabs"
        case .run, .stopRun, .chooseRunConfiguration, .runWithLastOptions: "Run"
        }
    }

    static let sections = ["File", "Session", "View", "Panel", "Run", "Tabs"]

    var defaultChord: KeyChord? {
        let s: String? = switch self {
        case .newSession: "cmd+n"
        case .newSessionInFolder: "cmd+shift+n"
        case .newChat: "cmd+opt+n"
        case .newShell: "cmd+t"
        case .newWindow: "cmd+ctrl+n"
        case .closeTab: "cmd+w"
        case .renameSession: "cmd+shift+r"
        case .toggleFavorite: "cmd+shift+d"
        case .archiveSession: "cmd+shift+a"
        case .undoArchive: "cmd+shift+z"
        case .stopSession: "cmd+."
        case .forkSession: nil
        case .backgroundSession: "cmd+opt+b"
        case .sessionDetails: "cmd+i"
        case .replaySession: "cmd+opt+r"
        case .jumpToSession: "cmd+k"
        case .moveTabToNewWindow: nil
        case .tasks: "cmd+opt+t"   // ADR-112
        case .mcpServers: "cmd+shift+m"
        case .marketplace: "cmd+opt+m"
        case .automations: "cmd+opt+a"
        case .sounds: "cmd+opt+s"   // ADR-199
        case .selectSessions: "cmd+shift+s"
        case .notifications: "cmd+shift+b"
        case .caffeine: nil
        case .toggleSoundPacks: nil   // ADR-208
        case .nextProjectGroup, .previousProjectGroup: nil   // ADR-210
        case .togglePanel: "cmd+j"
        // ADR-198. ⌘J fronts the shell used last; ⇧ adds another beside it.
        case .newTerminal: "cmd+shift+j"
        case .toggleDiffPage: "cmd+shift+g"
        case .toggleEditor: "cmd+shift+e"
        case .toggleAttachments: "cmd+shift+i"
        // ADR-131. ⌘⇧G/E/I/P are the other pane openers; K was the only free letter beside them.
        case .toggleGrill: "cmd+shift+k"
        case .togglePRPage: "cmd+shift+p"
        case .togglePanelVisibility: "cmd+opt+j"
        case .toggleFileTree: "cmd+ctrl+e"
        // ADR-191. P for preview, with ⌃ like the tree toggle beside it; ⌘⇧V, the usual chord, is
        // Ghostty's paste-from-selection.
        case .cycleMarkdownView: "cmd+ctrl+p"
        // Finder's own equivalent for the panel space opens, and the one path to it that works
        // without clicking into the pane first (ADR-107).
        case .quickLookImage: "cmd+y"
        // Not ⌘C: that is Edit ▸ Copy, and a Panel item claiming it would shadow copying in the
        // terminal window-wide. ⌃ keeps it out of the way (ADR-131).
        case .copyGrillRound: "cmd+ctrl+c"
        // ADR-188. The arrows say direction; ⌃ steps a change and ⌥ a file, the way ⌥ is the larger
        // step everywhere else on the Mac. Neither pair is a text-movement chord in a terminal.
        case .nextDiffChange: "cmd+ctrl+down"
        case .previousDiffChange: "cmd+ctrl+up"
        case .nextDiffFile: "cmd+opt+down"
        case .previousDiffFile: "cmd+opt+up"
        case .markDiffFileViewed: "cmd+ctrl+v"
        case .nextPanelTab: "cmd+ctrl+]"
        case .previousPanelTab: "cmd+ctrl+["
        case .closePanelTab: "cmd+ctrl+w"
        case .nextTab: "cmd+shift+]"
        case .previousTab: "cmd+shift+["
        // ADR-220: each opener's chord with ⌥. Terminal's would be ⌥⌘J, which shows and hides the panel.
        case .terminalBeside: nil
        case .newTerminalBeside: "cmd+opt+shift+j"
        case .diffBeside: "cmd+opt+shift+g"
        case .filesBeside: "cmd+opt+shift+e"
        case .mediaBeside: "cmd+opt+shift+i"
        case .grillBeside: "cmd+opt+shift+k"
        case .prBeside: "cmd+opt+shift+p"
        // ADR-220. ⌃⇥ as in every tabbed app, but over sessions; ⌃⌥⌘↑/↓ walk the sidebar, since ⌥⌘↑/↓ is
        // the diff's next file (ADR-188).
        case .nextSession: "ctrl+tab"
        case .previousSession: "ctrl+shift+tab"
        case .nextOpenSession: "cmd+opt+ctrl+down"
        case .previousOpenSession: "cmd+opt+ctrl+up"
        // ADR-122. ⌘. is Stop Session, so stopping a run takes ⌃ as well.
        case .run: "cmd+r"
        case .stopRun: "cmd+ctrl+."
        case .chooseRunConfiguration: "cmd+ctrl+r"
        // ADR-237. ⌥⌘R is Replay Session, so skipping the options sheet takes ⌃ as well.
        case .runWithLastOptions: "cmd+opt+ctrl+r"
        }
        return s.flatMap(KeyChord.init(parsing:))
    }
}

/// Resolved chords for the menu; overrides persisted in UserDefaults `ClinicShortcuts` (ADR-073).
@MainActor
@Observable
final class KeyBindings {
    static let defaultsKey = "ClinicShortcuts"
    private(set) var overrides: ShortcutOverrides

    init() {
        overrides = ShortcutOverrides(raw: UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: String] ?? [:])
    }

    func chord(for action: ShortcutAction) -> KeyChord? { overrides.chord(for: action.rawValue, default: action.defaultChord) }
    func shortcut(for action: ShortcutAction) -> KeyboardShortcut? { chord(for: action).flatMap(Self.keyboardShortcut) }
    func isOverridden(_ action: ShortcutAction) -> Bool { overrides.raw[action.rawValue] != nil }
    /// Whether *Reset All* has anything to reset (ADR-108: a button that can do nothing is disabled).
    var hasOverrides: Bool { !overrides.raw.isEmpty }
    /// Display string for help texts, e.g. "(⇧⌘G)"; empty when unbound.
    func hint(_ action: ShortcutAction) -> String { chord(for: action).map { " (\($0.display))" } ?? "" }

    func owner(of chord: KeyChord, except action: ShortcutAction) -> ShortcutAction? {
        let defaults = ShortcutAction.allCases.map { (action: $0.rawValue, chord: $0.defaultChord) }
        return overrides.owner(of: chord, defaults: defaults, except: action.rawValue).flatMap(ShortcutAction.init(rawValue:))
    }

    /// Assigns a chord (nil = unbound). Returns a message when refused.
    @discardableResult
    func set(_ chord: KeyChord?, for action: ShortcutAction) -> String? {
        if let chord {
            guard chord.isUsable else { return "Add a modifier key." }
            guard !chord.isReserved else { return "\(chord.display) is reserved by macOS." }
            if let owner = owner(of: chord, except: action) { return "\(chord.display) is used by “\(owner.title)”." }
        }
        overrides.set(chord, for: action.rawValue, default: action.defaultChord)
        save()
        return nil
    }

    func reset(_ action: ShortcutAction) { overrides.raw[action.rawValue] = nil; save() }
    func resetAll() { overrides.raw = [:]; save() }

    private func save() {
        UserDefaults.standard.set(overrides.raw, forKey: Self.defaultsKey)
        onChange?()
    }

    /// Called after any rebinding, so the terminals can give the new chord up (ADR-173).
    var onChange: (() -> Void)?

    /// Every bound chord as a Ghostty trigger. A terminal with the keyboard offers a key to its
    /// keybinds before the menu sees it, so a Clinic chord that is also one of Ghostty's defaults —
    /// ⌥⇧⌘J writes the screen to a file and opens it — never reached its menu item (ADR-173).
    var ghosttyTriggers: [String] {
        ShortcutAction.allCases.compactMap { chord(for: $0)?.ghosttyTrigger }
    }

    static func keyboardShortcut(_ c: KeyChord) -> KeyboardShortcut? {
        var mods: EventModifiers = []
        if c.modifiers.contains(.command) { mods.insert(.command) }
        if c.modifiers.contains(.shift) { mods.insert(.shift) }
        if c.modifiers.contains(.option) { mods.insert(.option) }
        if c.modifiers.contains(.control) { mods.insert(.control) }
        guard let key = keyEquivalent(c.key) else { return nil }
        return KeyboardShortcut(key, modifiers: mods)
    }

    static func keyEquivalent(_ key: String) -> KeyEquivalent? {
        switch key {
        case "return": return .return
        case "escape": return .escape
        case "tab": return .tab
        case "space": return .space
        case "delete": return .delete
        case "up": return .upArrow
        case "down": return .downArrow
        case "left": return .leftArrow
        case "right": return .rightArrow
        case "home": return .home
        case "end": return .end
        case "pageup": return .pageUp
        case "pagedown": return .pageDown
        default:
            if key.hasPrefix("f"), let n = Int(key.dropFirst()), (1...12).contains(n), let scalar = UnicodeScalar(NSF1FunctionKey + n - 1) {
                return KeyEquivalent(Character(scalar))
            }
            guard key.count == 1, let ch = key.first else { return nil }
            return KeyEquivalent(ch)
        }
    }

    private static let namedByKeyCode: [UInt16: String] = [
        36: "return", 76: "return", 53: "escape", 48: "tab", 49: "space", 51: "delete", 117: "delete",
        126: "up", 125: "down", 123: "left", 124: "right", 115: "home", 119: "end", 116: "pageup", 121: "pagedown",
        122: "f1", 120: "f2", 99: "f3", 118: "f4", 96: "f5", 97: "f6", 98: "f7", 100: "f8", 101: "f9", 109: "f10", 103: "f11", 111: "f12",
    ]

    /// The chord a key event represents, or nil for modifier-only / unmappable keys.
    static func chord(from event: NSEvent) -> KeyChord? {
        var mods: KeyChord.Modifiers = []
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { mods.insert(.command) }
        if flags.contains(.shift) { mods.insert(.shift) }
        if flags.contains(.option) { mods.insert(.option) }
        if flags.contains(.control) { mods.insert(.control) }
        if let named = namedByKeyCode[event.keyCode] { return KeyChord(key: named, modifiers: mods) }
        guard let base = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers, let ch = base.first,
              ch.isLetter || ch.isNumber || ch.isPunctuation || ch.isSymbol else { return nil }
        return KeyChord(key: String(ch), modifiers: mods)
    }
}

/// Click, press a chord. ⌫ clears, ⎋ cancels. Captures key equivalents before the menu sees them.
struct ShortcutRecorder: NSViewRepresentable {
    @Environment(KeyBindings.self) private var bindings
    let action: ShortcutAction
    @Binding var message: String?

    func makeNSView(context: Context) -> RecorderView {
        let v = RecorderView()
        v.onChord = { chord in
            if let chord { message = bindings.set(chord, for: action).map { "\(action.title): \($0)" } }
            else { bindings.set(nil, for: action); message = nil }
        }
        return v
    }

    func updateNSView(_ v: RecorderView, context: Context) {
        v.label = bindings.chord(for: action)?.display ?? "None"
        v.needsDisplay = true
    }

    /// Without this the recorder answers a proposed height, so every shortcut row was twice as tall
    /// as it needed to be and the label sat *above* its chord instead of beside it (ADR-108).
    /// `intrinsicContentSize` alone does not settle it: SwiftUI asks the representable, not the view.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: RecorderView, context: Context) -> CGSize? {
        RecorderView.size
    }

    @MainActor
    final class RecorderView: NSView {
        var onChord: ((KeyChord?) -> Void)?
        var label = "None"
        private var recording = false { didSet { needsDisplay = true } }
        /// Focus only after a click, so opening Preferences never starts recording on its own.
        private var clicked = false

        static let size = CGSize(width: 116, height: 22)

        override var acceptsFirstResponder: Bool { clicked }
        override var intrinsicContentSize: NSSize { Self.size }
        override func mouseDown(with event: NSEvent) { clicked = true; window?.makeFirstResponder(self) }
        override func becomeFirstResponder() -> Bool { recording = true; return true }
        override func resignFirstResponder() -> Bool { recording = false; clicked = false; return true }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard recording else { return false }
            handle(event); return true
        }
        override func keyDown(with event: NSEvent) {
            guard recording else { super.keyDown(with: event); return }
            handle(event)
        }

        private func handle(_ event: NSEvent) {
            let plain = event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty
            if event.keyCode == 53 && plain { window?.makeFirstResponder(nil); return }
            if event.keyCode == 51 && plain { onChord?(nil); window?.makeFirstResponder(nil); return }
            guard let chord = KeyBindings.chord(from: event), chord.isUsable else { NSSound.beep(); return }
            onChord?(chord)
            window?.makeFirstResponder(nil)
        }

        override func draw(_ dirtyRect: NSRect) {
            let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
            let accent = Appearance.shared.nsAccentColor
            (recording ? accent.withAlphaComponent(0.15) : NSColor.controlBackgroundColor).setFill(); path.fill()
            (recording ? accent : NSColor.separatorColor).setStroke(); path.stroke()
            let text = recording ? "Type shortcut…" : label
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: recording ? accent : (label == "None" ? NSColor.secondaryLabelColor : NSColor.labelColor)]
            let size = text.size(withAttributes: attrs)
            text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attrs)
        }
    }
}

/// Preferences → Shortcuts ([[ADR-073]]), re-laid-out by ADR-108.
///
/// Thirty-eight actions is more than any settings pane can show at once, so the two things a reader
/// needs are a way to *find* one and a way to see many at a time. The filter is the finding, and the
/// row is one line high because the recorder now answers a fixed size. The help text and Reset All
/// are pinned to the foot rather than sitting at the end of the scroll, where they were unreachable
/// without reading past every binding in the app.
struct ShortcutsPreferences: View {
    @Environment(KeyBindings.self) private var bindings
    @State private var message: String?
    @State private var query = ""

    /// Matches an action's title or the chord it is bound to, so "⌘N" and "session" both find rows.
    private func matches(_ action: ShortcutAction) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        if action.title.localizedCaseInsensitiveContains(q) { return true }
        if action.section.localizedCaseInsensitiveContains(q) { return true }
        guard let chord = bindings.chord(for: action) else { return false }
        return chord.display.localizedCaseInsensitiveContains(q) || chord.stringValue.localizedCaseInsensitiveContains(q)
    }

    private var shown: [ShortcutAction] { ShortcutAction.allCases.filter(matches) }

    var body: some View {
        VStack(spacing: 0) {
            if shown.isEmpty {
                ContentUnavailableView.search(text: query)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                paneForm.settingsColumn()
            }

            Divider()
            HStack(spacing: 12) {
                Text(message ?? "Click a shortcut, then type the new one. ⌫ clears it, ⎋ cancels. A chord your Ghostty config binds still wins inside the terminal.")
                    .font(.caption)
                    .foregroundStyle(message == nil ? Color.secondary : Color.red)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                // `TreeFilterField` showed this inside itself; the system search field has nowhere
                // to put it, and "how many of them am I looking at" is the one thing a filtered list
                // cannot answer on its own.
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("\(shown.count) of \(ShortcutAction.allCases.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                Button("Reset All") { bindings.resetAll(); message = nil }
                    .disabled(!bindings.hasOverrides)
            }
            .padding(.horizontal, SettingsMetrics.inset)
            .padding(.vertical, 9)
            .background(.bar)
        }
        // The filter lives in the window's toolbar, beside the pane's name: no other pane needs a
        // header band, and one here would be a second bar under the title bar saying nothing.
        //
        // It is `.searchable` rather than the `TreeFilterField` the file browsers use (ADR-103).
        // macOS 26 wraps a custom `ToolbarItem` in a Liquid Glass container of its own, so a field
        // that draws its own capsule lands inside a second one — two offset search bars in the
        // corner of the window. The system field *is* the glass one, so it gets the treatment right
        // by not fighting it.
        .searchable(text: $query, placement: .toolbar, prompt: "Filter")
    }

    private var paneForm: some View {
        Form {
            ForEach(ShortcutAction.sections, id: \.self) { section in
                let actions = shown.filter { $0.section == section }
                if !actions.isEmpty {
                    Section(section) {
                        ForEach(actions) { action in
                            ShortcutRow(action: action, message: $message)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// One binding. The reset arrow sits *left* of the recorder so every chord box in the pane lines up
/// on the same edge, and it appears only for a binding that is not the default — which is the only
/// place a reader can see that they changed something.
private struct ShortcutRow: View {
    let action: ShortcutAction
    @Binding var message: String?
    @Environment(KeyBindings.self) private var bindings

    var body: some View {
        let overridden = bindings.isOverridden(action)
        LabeledContent {
            HStack(spacing: 6) {
                Button { bindings.reset(action); message = nil } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .buttonStyle(.borderless)
                .help("Reset to default")
                .opacity(overridden ? 1 : 0)
                .disabled(!overridden)
                .accessibilityHidden(!overridden)

                ShortcutRecorder(action: action, message: $message)
                    .frame(width: ShortcutRecorder.RecorderView.size.width,
                           height: ShortcutRecorder.RecorderView.size.height)
                    // `LabeledContent` aligns its label and content on the first text baseline, and
                    // an `NSViewRepresentable` has none — so SwiftUI used the recorder's *bottom*
                    // edge as the baseline, dropped it below the label and doubled the row height.
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 6 }
            }
        } label: {
            Text(action.title)
        }
    }
}

extension KeyChord {
    /// This chord in Ghostty's trigger grammar (`super+alt+shift+j`), or nil for a key that grammar
    /// cannot spell unambiguously.
    var ghosttyTrigger: String? {
        let name: String
        switch key {
        case "return": name = "enter"
        case "delete": name = "backspace"
        case "up", "down", "left", "right": name = "arrow_" + key
        case "pageup": name = "page_up"
        case "pagedown": name = "page_down"
        case "+": name = "plus"
        // `=` separates the trigger from its action and `>` chains triggers into a sequence.
        case "=", ">": return nil
        default: name = key
        }
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("ctrl") }
        if modifiers.contains(.option) { parts.append("alt") }
        if modifiers.contains(.shift) { parts.append("shift") }
        if modifiers.contains(.command) { parts.append("super") }
        return (parts + [name]).joined(separator: "+")
    }
}
