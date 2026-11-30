import SwiftUI
import ClinicCore
import QuickLookUI
import OSLog
import GhosttyBridge

@main
struct ClinicApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // One window group; the launch window carries no value (primary), others are opened by id (ADR-072).
        WindowGroup("Clinic", id: "main", for: UUID.self) { $value in
            RootView(windowValue: value)
                .environment(appDelegate.tabs)
                .environment(appDelegate.sessions)
                .environment(appDelegate.history)
                .environment(appDelegate.usage)
                .environment(appDelegate.prs)
                .environment(appDelegate.backgroundAgents)
                .environment(appDelegate.reports)
                .environment(appDelegate.bindings)
                .environment(appDelegate.caffeine)
                .environment(appDelegate.marketplace)
                .environment(appDelegate.mcpServers)
                .environment(appDelegate.automations)
                .environment(appDelegate.soundPacks)
                .environment(appDelegate.tasks)
                .environment(appDelegate.activities)
                .environment(appDelegate.tabs.composer)
                .clinicAppearance()
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1180, height: 760)
        .commands { ClinicCommands(tabs: appDelegate.tabs, bindings: appDelegate.bindings, caffeine: appDelegate.caffeine, soundPacks: appDelegate.soundPacks) }
        // A `Window` rather than a `Settings` scene (ADR-108). The settings scene builds a window
        // that cannot be zoomed or miniaturised — reasonable for a fixed panel, wrong for one the
        // reader is meant to size to the pane they are in. `.appSettings` below keeps ⌘, and the
        // app-menu item pointing here.
        Window("Clinic Settings", id: PreferencesView.windowID) {
            PreferencesView(tabs: appDelegate.tabs)
                .environment(appDelegate.usage)
                .environment(appDelegate.bindings)
                .environment(appDelegate.tabs.snapshots)
                .environment(appDelegate.tabs.sounds)
                .clinicAppearance()
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 780, height: 560)
        .defaultPosition(.center)
        .commandsRemoved()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let sessions = SessionStore()
    let hooks = HookService()
    let notifications = NotificationService()
    let history = NotificationStore()
    let usage = UsageService()
    let prs = PRStore()
    let mcp = MCPToolService()
    let backgroundAgents = BackgroundAgentsService()
    let reports = SessionReportService()
    /// What live sessions are doing, for the sidebar's cards (ADR-156).
    let activities = SessionActivityStore()
    let updates = UpdateCheck()
    let bindings = KeyBindings()
    let caffeine = CaffeineController()
    let marketplace = MarketplaceModel()
    let mcpServers = MCPServersModel()
    let automations = AutomationsModel()
    /// OpenPeon sound packs and the lines they play (ADR-199).
    let soundPacks = SoundPackStore()
    var statusItem: StatusItemController?
    lazy var tabs = TabStore(sessions: sessions, hooks: hooks, notifications: notifications, history: history)
    /// Shares the PR store's `GitHubService`, so `gh` stays one actor with one availability cache (ADR-113).
    lazy var tasks = TasksStore(sessions: sessions, provider: GitHubWorkItemProvider(service: prs.service))

    /// ADR-042/ADR-072: open tabs are never restored, the primary window keeps its frame through an autosave name,
    /// and AppKit state restoration is opted out — saved state from a build with another scene shape would otherwise
    /// be "restored" into no window at all.
    func applicationWillFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: "ApplePersistenceIgnoreState")
        // Before anything that can throw: an exception that ends the app leaves its report and the workspace (ADR-225).
        CrashEvidence.install { [unowned self] in self.tabs.workspaceDump() }
        // The layout loop behind those exceptions, and what led up to it (ADR-231).
        LoopWitness.install(subject: { [unowned self] in self.loopSubject(for: $0) }, dump: { [unowned self] in self.tabs.workspaceDump() })
        // A value written back unchanged notifies no observer, so the probe flips the tab's directory by a trailing
        // slash: the toolbar reads it for Open In, so it re-renders on each pass as in the real loop.
        LoopWitness.loopProbeWrite = { [unowned self] in
            guard let tab = self.tabs.selectedTab, let pwd = tab.pwd else { return }
            tab.pwd = pwd.hasSuffix("/") ? String(pwd.dropLast()) : pwd + "/"
        }
        Breadcrumbs.observeWindows()
    }

    /// The development flavor wears a DEV band across its Dock icon while it runs (ADR-176), so the
    /// two apps are told apart at a glance in the Dock and the app switcher. The released app draws nothing.
    private func markDevelopmentBuild() {
        guard ClinicPaths.isDevelopmentBuild, let base = NSApp.applicationIconImage else { return }
        let size = NSSize(width: 512, height: 512)
        NSApp.applicationIconImage = NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect)
            let band = NSRect(x: 56, y: 70, width: rect.width - 112, height: 112)
            NSColor.systemOrange.setFill()
            NSBezierPath(roundedRect: band, xRadius: 30, yRadius: 30).fill()
            let text = NSAttributedString(string: "DEV", attributes: [
                .font: NSFont.systemFont(ofSize: 84, weight: .heavy),
                .foregroundColor: NSColor.white,
                .kern: 6,
            ])
            let textSize = text.size()
            text.draw(at: NSPoint(x: band.midX - textSize.width / 2, y: band.midY - textSize.height / 2))
            return true
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["ClinicShowUsage": true, "ClinicUsageExpanded": true])
        scrubInheritedClaudeEnvironment()
        scrubInheritedDebuggerEnvironment()
        markDevelopmentBuild()
        // The saved theme goes on before any window exists, so nothing is drawn in the wrong one
        // (ADR-152). libghostty hears every change of appearance, so a config with a light and a dark
        // theme follows Clinic's rather than the Mac's.
        Appearance.shared.start { [weak self] dark in self?.tabs.runtime?.setColorScheme(dark: dark) }
        // Resolve the login shell's PATH now, off the main thread, so the first `gh`/`git`/`claude`
        // call does not pay for it (ADR-086).
        ProcessEnvironment.prewarm()
        // `-ClinicSkipNotificationPermission YES` (ADR-159): `make screenshots` runs a re-identified copy of
        // the app, and asking for permission would leave that copy in System Settings ▸ Notifications.
        if !UserDefaults.standard.bool(forKey: "ClinicSkipNotificationPermission") { notifications.requestAuthorization() }
        // Launched during a Focus that keeps Clinic quiet (ADR-207).
        Task { await FocusQuiet.shared.refresh() }
        hooks.start()
        sessions.onArchive = { [weak self] id in self?.history.markRead(sessionId: id) }
        sessions.start()
        tabs.bindings = bindings
        bindings.onChange = { [weak self] in self?.tabs.reloadGhosttyKeybinds() }
        tabs.start()
        // The project menu's *Run ▸* reads each project's run.json, and a context menu cannot load one
        // on open (ADR-122); files only, detection waits until a project is actually looked at.
        Task {
            await sessions.initialScan?.value
            tabs.runs.preload(projectPaths: sessions.projects.map(\.path))
        }
        if UserDefaults.standard.bool(forKey: "ClinicShowUsage") { usage.start() }
        // What the PR store polls and watches, and how hard (ADR-127): every PR pane that exists, the
        // checkout it belongs to, and whether it is the pane actually on screen.
        prs.openPRsProvider = { [weak self] in
            guard let self else { return [] }
            return self.tabs.tabs.flatMap { tab in
                let directory = tab.pwd ?? tab.projectPath
                // A layer opened from a stack map (ADR-163) is a pane like any other, though the session
                // never linked it.
                var refs = self.tabs.pullRequests(for: tab)
                for pane in tab.allPanes {
                    if case .pr(let ref) = pane.kind, !refs.contains(ref) { refs.append(ref) }
                }
                return refs.map { ref in
                    PRStore.OpenPR(ref: ref, directory: directory,
                                   isFront: tab.isFront(.pr(ref)) && self.tabs.isFrontAndSelected(tab),
                                   sessionId: tab.sessionId, project: tab.projectPath.isEmpty ? nil : tab.projectPath)
                }
            }
        }
        prs.sessions = sessions
        // A watched pull request's verdict reaches the reader the way an agent's does (ADR-128):
        // through TabStore, so it obeys the session's mute and the front-tab rule.
        prs.router = { [weak self] sid, project, title, body, kind, ref in
            let witness: SoundWitness? = switch kind {
            case .checks(let passed): passed ? .checksPassed : .checksFailed
            default: nil
            }
            self?.tabs.notify(sid.flatMap { self?.tabs.tab(for: $0) }, sessionId: sid, title: title, body: body,
                              kind: kind, pullRequest: ref, witness: witness, project: project)
        }
        prs.start()
        tabs.prs = prs
        tabs.mcp = mcp
        tabs.backgroundAgents = backgroundAgents
        // A child's report reaches its parent through the same paste path as a Grill answer (ADR-182).
        tabs.reports = reports
        reports.start(tabs: tabs, sessions: sessions, agents: backgroundAgents)
        backgroundAgents.isAttachedProvider = { [weak self] in self?.tabs.tabs.contains(where: \.isAttached) ?? false }
        backgroundAgents.router = { [weak self] sid, title, body, kind in self?.tabs.notify(self?.tabs.tab(for: sid), sessionId: sid, title: title, body: body, kind: kind) }
        backgroundAgents.onRefresh = { [weak self] agents in self?.automations.reconcile(agents: agents) }
        backgroundAgents.start(sessions: sessions, history: history, notifications: notifications)
        // Live = open in a tab or running detached (ADR-156). Replays and shells have no session to follow.
        activities.liveProvider = { [weak self] in
            guard let self else { return [:] }
            var live: [SessionID: String] = [:]
            let ids = self.tabs.tabs.compactMap(\.sessionId) + self.backgroundAgents.background.filter(\.isRunning).compactMap(\.sessionId)
            for id in ids { if let path = self.sessions.sessions[id]?.transcriptPath { live[id] = path } }
            return live
        }
        tabs.activities = activities
        tabs.usage = usage
        activities.start()
        // What caffeine's *while agents work* scope waits on (ADR-119): a session counts once whether
        // its tab, its detached agent, or both say it is working.
        caffeine.start { [weak self] in
            guard let self else { return 0 }
            // `-ClinicCaffeineFakeWorking <n>` stands in for agents a smoke instance cannot start, so
            // the working cup and its pulse can be photographed (ADR-038, ADR-150). Smoke-only: it
            // shares UserDefaults with the live app, which must never hold the assertion on a test key.
            if ClinicPaths.isSmokeInstance {
                let faked = UserDefaults.standard.integer(forKey: "ClinicCaffeineFakeWorking")
                if faked > 0 { return faked }
            }
            let agents = backgroundAgents.background.filter(\.isWorking)
            var ids = Set(agents.compactMap(\.sessionId))
            ids.formUnion(tabs.tabs.filter { $0.state == .working }.compactMap(\.sessionId))
            return ids.count + agents.filter { $0.sessionId == nil }.count
        }
        automations.router = { [weak self] route, title, body, kind, witness in
            let sid = route.session
            self?.tabs.notify(sid.flatMap { self?.tabs.tab(for: $0) }, sessionId: sid, title: title, body: body, kind: kind,
                              witness: witness, project: route.project, pack: route.pack)
        }
        automations.soundPacks = soundPacks
        tabs.automations = automations
        tabs.soundPacks = soundPacks
        soundPacks.sessions = sessions
        soundPacks.liveSessions = { [weak self] in self?.tabs.tabs.compactMap(\.sessionId) ?? [] }
        automations.start(sessions: sessions, settingsFilePath: hooks.settingsFileURL.path,
                          chatsDirectory: SessionStore.chatsDirectory)
        // Starting by hand re-arms the wake agent that an explicit quit switched off.
        AutomationWake.clearQuitSuppression()
        statusItem = StatusItemController(tabs: tabs, history: history, caffeine: caffeine)
        updates.start { [weak self] version, url in
            self?.tabs.notify(nil, sessionId: nil, title: "Clinic \(version) is available", body: "You are on \(UpdateCheck.currentVersion). Click to open the release.", kind: .update, url: url)
        }
        mcp.start(tabs: tabs, sessions: sessions, history: history, notifications: notifications, prs: prs, reports: reports)
        if UserDefaults.standard.bool(forKey: Prefs.reopenLastSession) {
            Task {
                await sessions.initialScan?.value
                if let id = sessions.state.selectedSessionId, let s = sessions.sessions[id] { tabs.open(session: s) }
            }
        }
        // `-ClinicScreenOnLaunch tasks|automations|marketplace|mcpServers|sounds` (ADR-038): land straight on a
        // screen, so a smoke run does not have to synthesise a click into the sidebar.
        if let screen = UserDefaults.standard.string(forKey: "ClinicScreenOnLaunch"), !screen.isEmpty {
            let mapped: WindowState.Screen? = switch screen {
            case "tasks": .tasks
            case "automations": .automations
            case "sounds": .sounds
            case "marketplace": .marketplace
            case "mcpServers": .mcpServers
            default: nil
            }
            if let mapped { tabs.activeWindow.screen = mapped }
        }
        // `-ClinicTasksView assigned|created|mentioned|all [-ClinicTasksSelectAfterLaunch <seconds>]`
        // (ADR-112): pick a view, then select the first task once the lists have loaded, so the
        // detail pane can be screenshotted without a synthesised click.
        if let raw = UserDefaults.standard.string(forKey: "ClinicTasksView"), let view = WorkItemFilter.View(rawValue: raw) {
            tabs.activeWindow.tasks.filter.view = view
        }
        let selectAfter = UserDefaults.standard.double(forKey: "ClinicTasksSelectAfterLaunch")
        if selectAfter > 0 {
            Task {
                try? await Task.sleep(for: .seconds(selectAfter))
                let state = tabs.activeWindow.tasks
                let first = state.filter.apply(tasks.items(includingClosed: state.filter.state.includesClosed), context: tasks.context).first
                state.selectedID = first?.id
                // `-ClinicTasksComposeOnLaunch YES` (ADR-114): then open the pre-filled composer for it — never sends.
                if UserDefaults.standard.bool(forKey: "ClinicTasksComposeOnLaunch"), let first {
                    try? await Task.sleep(for: .seconds(2))
                    TaskActions.startSession(first, immediately: false, preferring: nil, store: tasks, tabs: tabs, sessions: sessions)
                }
            }
        }

        // `-ClinicFloatOnLaunch YES` (ADR-038): keep the window above everything, so a screenshot of a
        // smoke run cannot be spoiled by whatever else on this machine decides to take focus. Costs
        // nothing in the real app, which never sets it.
        if UserDefaults.standard.bool(forKey: "ClinicFloatOnLaunch") {
            // Re-asserted on a loop rather than set once: a fullscreen app taking over its Space
            // pulls the smoke window out of the frame, and window-level capture is unavailable on
            // this machine, so a full-screen screenshot is the only option and Clinic has to still be
            // on top of it. Bounded, and smoke-only.
            Task { @MainActor in
                for _ in 0..<40 {
                    for window in NSApp.windows {
                        window.level = .floating
                        // A deterministic origin as well as a deterministic level: a smoke window
                        // lands wherever the restored frame puts it, so two runs photographed for
                        // comparison do not line up and pixel measurements across them are
                        // meaningless. Sheets centre on their parent, so pinning the parent pins them.
                        if window.styleMask.contains(.titled), window.frame.size.width > 600 {
                            window.setFrameOrigin(NSPoint(x: 80, y: 80))
                        }
                    }
                    NSApp.activate(ignoringOtherApps: true)
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
        }

        // `-ClinicAutomationDraftOnLaunch <template-id|blank>`: open the editor straight away, so its
        // layout can be screenshotted without synthesising clicks into the gallery.
        if let which = UserDefaults.standard.string(forKey: "ClinicAutomationDraftOnLaunch"), !which.isEmpty {
            tabs.activeWindow.screen = .automations
            Task { @MainActor in
                // Wait for the session scan: projects are discovered from transcripts, so reading them
                // synchronously here picks nothing and the draft falls back to Chat.
                await sessions.initialScan?.value
                let target: Automation.Target = sessions.projects.first { !SessionStore.isChats($0.path) }
                    .map { .project(path: $0.path) } ?? .chat
                var draft = AutomationTemplate.bundled.first { $0.id == which }
                    .map { AutomationDraft(template: $0, target: target) }
                    ?? AutomationDraft(target: target)
                // `-ClinicAutomationPromptOnLaunch <text>`: lets a smoke run put an exact string in the
                // editor, so the placeholder and the same text typed can be compared pixel for pixel.
                if let text = UserDefaults.standard.string(forKey: "ClinicAutomationPromptOnLaunch") {
                    draft.prompt = text
                }
                automations.draft = draft
            }
        }

        // `-ClinicPullOnLaunch <path>` (ADR-165): open the Git Pull sheet on a project, so each outcome
        // can be screenshotted without a click into the project menu.
        if let path = UserDefaults.standard.string(forKey: "ClinicPullOnLaunch"), !path.isEmpty {
            Task { try? await Task.sleep(for: .seconds(1.5)); NotificationCenter.default.post(name: .clinicGitPull, object: path) }
        }

        // `-ClinicCloneOnLaunch <url>` (ADR-168) opens the Clone sheet on that URL (`YES` for an empty one),
        // and `-ClinicCloneStartOnLaunch YES` presses Clone, so each outcome can be read without a click.
        // `-ClinicCloneDirectory <dir>` seeds where it clones into.
        if let url = UserDefaults.standard.string(forKey: "ClinicCloneOnLaunch"), !url.isEmpty {
            let start = UserDefaults.standard.bool(forKey: "ClinicCloneStartOnLaunch")
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                CloneRequest.post(CloneRequest(url: url == "YES" ? "" : url, autoStart: start))
            }
        }

        // Hidden smoke-test keys (ADR-166): `-ClinicSessionOnLaunch <dir> -ClinicSessionPrompt <text>` starts
        // a session with a first prompt and `-ClinicSessionModel <alias>` picks its model.
        // `-ClinicInterruptAfter <seconds>` then sends it Ctrl-C: an interrupted turn fires no hook, so this
        // is the way to watch the terminal bring the state to rest with nobody at the keyboard.
        if let dir = UserDefaults.standard.string(forKey: "ClinicSessionOnLaunch"), !dir.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                tabs.launchNewSession(projectPath: dir, model: UserDefaults.standard.string(forKey: "ClinicSessionModel"), worktree: false, worktreeName: nil,
                                      worktreeBaseRef: nil, effort: nil, prompt: UserDefaults.standard.string(forKey: "ClinicSessionPrompt"), workItem: nil)
                // `-ClinicEnterAfter <seconds>` presses Return in it: the way to answer a dialog in the
                // terminal with nobody at the keyboard (ADR-180).
                let enter = UserDefaults.standard.double(forKey: "ClinicEnterAfter")
                if enter > 0 {
                    Task {
                        try? await Task.sleep(for: .seconds(enter))
                        tabs.selectedTab?.surface.sendLine("")
                    }
                }
                // `-ClinicOpenDeviceOnLaunch <avd id>[,<avd id>…]`: those running emulators in the tab's panel.
                if let avds = UserDefaults.standard.string(forKey: "ClinicOpenDeviceOnLaunch"), !avds.isEmpty {
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        for avd in avds.split(separator: ",") { tabs.showPane(.device("avd:" + avd), area: .right) }
                    }
                }
                let interrupt = UserDefaults.standard.double(forKey: "ClinicInterruptAfter")
                guard interrupt > 0 else { return }
                try? await Task.sleep(for: .seconds(interrupt))
                tabs.selectedTab?.surface.sendInterrupt()
            }
        }

        // Hidden smoke-test key (ADR-038): `open Clinic.app --args -ClinicOpenShellOnLaunch YES`
        if UserDefaults.standard.bool(forKey: "ClinicOpenShellOnLaunch") {
            // There are no shell tabs (ADR-221): these act on the tab `-ClinicSessionOnLaunch` opens.
            if UserDefaults.standard.bool(forKey: "ClinicOpenPanelOnLaunch") { tabs.togglePanel() }
            // `-ClinicShowEmptyPanelOnLaunch YES`: the panel shown with nothing in it (ADR-172).
            if UserDefaults.standard.bool(forKey: "ClinicShowEmptyPanelOnLaunch") { tabs.togglePanelVisibility() }
            // `-ClinicCyclePanelAfter <seconds>` hides the panel and shows it again a second later, from a
            // settled window: the path where a newly added panel used to come up blank.
            let cycle = UserDefaults.standard.double(forKey: "ClinicCyclePanelAfter")
            if cycle > 0 {
                Task {
                    try? await Task.sleep(for: .seconds(cycle))
                    let drag = UserDefaults.standard.double(forKey: "ClinicDragPanelTo")
                    if drag > 0 { tabs.selectedTab?.contentView.setPanelWidth(CGFloat(drag)) }
                    try? await Task.sleep(for: .seconds(1)); tabs.togglePanelVisibility()
                    try? await Task.sleep(for: .seconds(1)); tabs.togglePanelVisibility()
                }
            }
            // `-ClinicOpenLinkAfterLaunch <url>` (ADR-192): the launch tab handles a terminal link as if it
            // had been ⌘-clicked, the click a smoke run cannot make on a cell.
            if let link = UserDefaults.standard.string(forKey: "ClinicOpenLinkAfterLaunch"), let url = URL(string: link) {
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    if let tab = tabs.selectedTab, !tabs.openInFiles(url, from: tab) { NSWorkspace.shared.open(url) }
                    // `-ClinicPreviewFindOnLaunch <text>` (ADR-191): then the preview's find bar, searching.
                    if let find = UserDefaults.standard.string(forKey: "ClinicPreviewFindOnLaunch"),
                       let editor = tabs.selectedTab?.pane(.files)?.editor {
                        try? await Task.sleep(for: .seconds(2))
                        editor.previewFindSeed = find
                        editor.previewFindRequest += 1
                    }
                }
            }
            if UserDefaults.standard.bool(forKey: "ClinicOpenEditorOnLaunch") {
                tabs.toggleEditor()
                if let file = UserDefaults.standard.string(forKey: "ClinicOpenFileOnLaunch") { tabs.selectedTab?.pane(.files)?.editor?.open(absolute: file) }
                // `-ClinicHideFileTree YES` (ADR-081): the Files pane with its tree collapsed.
                if UserDefaults.standard.bool(forKey: "ClinicHideFileTree") { EditorPrefs.shared.showTree = false }
                // `-ClinicOpenSecondFileAfterLaunch <path>`: opens another file into a Files pane that is
                // already on screen — the path a tree click takes, and the one that used to leave the
                // code view showing the first file (ADR-081).
                if let second = UserDefaults.standard.string(forKey: "ClinicOpenSecondFileAfterLaunch"), !second.isEmpty {
                    Task {
                        try? await Task.sleep(for: .seconds(5))
                        tabs.selectedTab?.pane(.files)?.editor?.open(absolute: second)
                    }
                }
            }
        }
        // `-ClinicRunOnLaunch <id>[,<id>…]` (ADR-122): once the launch tab exists, run these configurations
        // in its checkout, a second apart. `-ClinicRunSheetOnLaunch edit|import|choose|options` opens a Run sheet
        // instead of (or after) them. Both stand in for clicks a smoke run cannot make.
        let runIds = UserDefaults.standard.string(forKey: "ClinicRunOnLaunch") ?? ""
        let runSheet = UserDefaults.standard.string(forKey: "ClinicRunSheetOnLaunch") ?? ""
        let selectIds = UserDefaults.standard.string(forKey: "ClinicSelectRunAfterLaunch") ?? ""
        if !runIds.isEmpty || !runSheet.isEmpty || !selectIds.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(2))
                guard let first = tabs.runContext() else { return }
                tabs.runs.ensureLoaded(checkout: first.checkout, projectPath: first.projectPath)
                guard let ctx = tabs.runContext() else { return }
                for id in runIds.split(separator: ",") {
                    if let config = ctx.file?.configuration(String(id)) { tabs.run(config, in: ctx) }
                    try? await Task.sleep(for: .seconds(1))
                }
                let selected = tabs.runs.selectedConfiguration(projectPath: ctx.projectPath, in: ctx.file)
                let mode: RunSheetRequest.Mode? = switch runSheet {
                case "edit": .edit; case "import": .importIDE; case "choose": .choose
                case "options": selected.map { .options(configId: $0.id) }
                default: nil
                }
                if let mode { try? await Task.sleep(for: .seconds(1)); tabs.showRunSheet(mode, context: tabs.runContext() ?? ctx) }
                // `-ClinicSelectRunAfterLaunch <id>[,<id>…]` (ADR-124): switch what ⌘R runs every few
                // seconds, so one smoke run can be photographed with and without a device capsule.
                for id in selectIds.split(separator: ",") {
                    try? await Task.sleep(for: .seconds(6))
                    tabs.runs.select(String(id), projectPath: ctx.projectPath)
                }
                // `-ClinicStopRunAfterLaunch <seconds>`: then ⌃⌘. — the stop path, Ctrl-C first.
                let stopAfter = UserDefaults.standard.double(forKey: "ClinicStopRunAfterLaunch")
                if stopAfter > 0 { try? await Task.sleep(for: .seconds(stopAfter)); tabs.stopSelectedRun() }
            }
        }
        // `-ClinicOpenFileWindowOnLaunch <path>` (ADR-081): pop a file straight out into its own window.
        if let file = UserDefaults.standard.string(forKey: "ClinicOpenFileWindowOnLaunch"), !file.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(2))
                let root = tabs.selectedTab.map { $0.pwd ?? $0.projectPath } ?? (file as NSString).deletingLastPathComponent
                FileWindowController.show(path: file, root: root)
            }
        }
        // `-ClinicOpenImagesOnLaunch <path>[,<path>…]` (ADR-106): records the images as attachments on
        // the front session and opens the Images pane, which otherwise needs an agent to call
        // `show_image`. `-ClinicHideImageList YES` opens it with the thumbnail list collapsed.
        if let raw = UserDefaults.standard.string(forKey: "ClinicOpenImagesOnLaunch"), !raw.isEmpty {
            Task {
                // Long enough to land after `-ClinicOpenSessionOnLaunch` has a tab, the way the PR
                // panel's key waits for the session it belongs to.
                try? await Task.sleep(for: .seconds(4))
                guard let tab = tabs.selectedTab, let id = tab.sessionId else { return }
                let paths = raw.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
                sessions.update { state in
                    for path in paths where !path.isEmpty {
                        state.attachments[id, default: []].append(
                            ClinicState.Attachment(path: path, caption: (path as NSString).lastPathComponent))
                    }
                }
                if UserDefaults.standard.bool(forKey: "ClinicHideImageList") { ImagePrefs.shared.showList = false }
                tabs.showPane(.attachments, in: tab)
            }
        }
        // `-ClinicPostGrillRoundOnLaunch <path-to-json>` (ADR-131): posts a round onto the front session
        // and opens the Grill pane, which otherwise needs an agent to call `ask_round`. The JSON is the
        // tool's own arguments, so the key exercises the real decoder rather than a second one.
        if let path = UserDefaults.standard.string(forKey: "ClinicPostGrillRoundOnLaunch"), !path.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(4))   // after `-ClinicOpenSessionOnLaunch` has a tab
                guard let tab = tabs.selectedTab, let id = tab.sessionId,
                      let data = FileManager.default.contents(atPath: path),
                      let args = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let round = try? GrillRound.from(arguments: args) else { return }
                sessions.postGrillRound(round, to: id)
                tabs.showPane(.grill, in: tab)
            }
        }
        // `-ClinicOpenImageWindowOnLaunch <path>` (ADR-106): pop an image straight out into its own window.
        if let path = UserDefaults.standard.string(forKey: "ClinicOpenImageWindowOnLaunch"), !path.isEmpty {
            Task {
                try? await Task.sleep(for: .seconds(2))
                ImageWindowController.show(path: path, caption: (path as NSString).lastPathComponent)
            }
        }
        // `-ClinicOpenDiffPanelOnLaunch YES [-ClinicDiffScope turn|session|workingTree|branch]`
        // (ADR-080). Deferred so it lands on whichever tab the other launch keys opened, and because
        // the scope picker is a menu no smoke test can open.
        if UserDefaults.standard.bool(forKey: "ClinicOpenDiffPanelOnLaunch") {
            Task {
                try? await Task.sleep(for: .seconds(2))
                tabs.toggleDiffPanel()
                if let raw = UserDefaults.standard.string(forKey: "ClinicDiffScope"),
                   let scope = DiffPanelModel.Scope(rawValue: raw) {
                    tabs.selectedTab?.pane(.diff)?.diff?.scope = scope
                }
                // `-ClinicDiffSelectFile <path>`: pick a file out of the tree, which is what a
                // reader's click does now that the panel shows one file at a time (ADR-101).
                if let path = UserDefaults.standard.string(forKey: "ClinicDiffSelectFile"), !path.isEmpty {
                    try? await Task.sleep(for: .seconds(6))
                    tabs.selectedTab?.pane(.diff)?.diff?.smokeSelect(path: path)
                }
            }
        }
        // `-ClinicOpenPRPanelOnLaunch YES` opens the newest linked pull request's pane, which is
        // otherwise reachable only by clicking the footer chip. Deferred like the diff panel's key,
        // so it lands after the session it belongs to is open.
        if UserDefaults.standard.bool(forKey: "ClinicOpenPRPanelOnLaunch") {
            Task {
                try? await Task.sleep(for: .seconds(4))
                tabs.togglePRPage()
            }
        }
        // `-ClinicOpenSessionOnLaunch <session-id>[,<session-id>…]` imports and opens existing sessions (PR page
        // smoke test), in order, so the last one is selected. `make screenshots` opens several (ADR-159).
        if let raw = UserDefaults.standard.string(forKey: "ClinicOpenSessionOnLaunch"), !raw.isEmpty {
            Task {
                await sessions.initialScan?.value
                for id in raw.split(separator: ",").map({ SessionID(String($0).trimmingCharacters(in: .whitespaces)) }) {
                    guard let s = sessions.sessions[id] else { continue }
                    if UserDefaults.standard.bool(forKey: "ClinicReplayOnLaunch") { tabs.openReplay(s); return }
                    if UserDefaults.standard.bool(forKey: "ClinicDetailsOnLaunch") {
                        try? await Task.sleep(for: .seconds(1))
                        NotificationCenter.default.post(name: .clinicSessionDetails, object: s.id.rawValue); return
                    }
                    tabs.open(session: s)
                    if UserDefaults.standard.bool(forKey: "ClinicOpenPRPageOnLaunch") { tabs.togglePRPage() }
                }
                // `-ClinicShowPaneOnLaunch diff|files|terminal` (ADR-159): that pane, in the selected tab.
                let pane: PanelPane.Kind? = switch UserDefaults.standard.string(forKey: "ClinicShowPaneOnLaunch") {
                case "diff": .diff
                case "files": .files
                case "terminal": .terminal
                default: nil
                }
                if let pane { try? await Task.sleep(for: .seconds(1)); tabs.showPane(pane, in: tabs.selectedTab) }
            }
        }
        // `-ClinicSeveralTerminalsOnLaunch YES` (ADR-198): a shell tab, then ⌘J, ⌘⇧J twice, picks and closes,
        // logging which shell each lands on and which are drawn, so several shells are checkable without a screen.
        if UserDefaults.standard.bool(forKey: "ClinicSeveralTerminalsOnLaunch") {
            Task {
                try? await Task.sleep(for: .seconds(2))
                guard let tab = tabs.selectedTab else { return }
                let log = Logger(subsystem: "com.r0adkll.clinic", category: "smoke")
                @MainActor func report(_ step: String) {
                    let shells = tab.panes(.terminal).map { pane in
                        "\(tabs.paneTitle(pane, in: tab))\(tab.frontPanes.contains { $0.id == pane.id } ? "*" : "")\(pane.terminal?.isOccluded == true ? " (occluded)" : "")"
                    }
                    log.info("smoke terminals \(step, privacy: .public): \(shells.joined(separator: ", "), privacy: .public)")
                }
                tabs.togglePanel(tab); report("⌘J")
                tabs.newTerminal(tab); report("⌘⇧J")
                tabs.newTerminal(tab); report("⌘⇧J")
                if let first = tab.panes(.terminal).first { tabs.selectPane(first, in: tab); report("select first") }
                tabs.showPane(.diff, in: tab); report("⌘⇧G")
                tabs.togglePanel(tab); report("⌘J")
                if let second = tab.panes(.terminal).dropFirst().first { tabs.closePane(second, in: tab); report("close second") }
                tabs.newTerminal(tab); report("⌘⇧J")
                try? await Task.sleep(for: .seconds(3))
                report("after titles")
                // `run_in_terminal`'s choice: the front shell while it idles, another once it is busy.
                if let pane = tabs.idleShell(in: tab) { pane.terminal?.sendLine("sleep 20"); report("run sleep in \(tabs.paneTitle(pane, in: tab))") }
                try? await Task.sleep(for: .seconds(2))
                if let pane = tabs.idleShell(in: tab) { report("next command goes to \(tabs.paneTitle(pane, in: tab))") }
                for pane in tab.panes(.terminal).dropLast() { tabs.closePane(pane, in: tab) }
                try? await Task.sleep(for: .seconds(1))
                if let pane = tabs.idleShell(in: tab) { pane.terminal?.sendLine("sleep 20"); report("busy last: \(tabs.paneTitle(pane, in: tab))") }
                try? await Task.sleep(for: .seconds(2))
                if let pane = tabs.idleShell(in: tab) { report("every shell busy → \(tabs.paneTitle(pane, in: tab))") }
            }
        }
        // `-ClinicWindowContentSize <w>x<h>` (ADR-159): the primary window's content size in points, centred,
        // so a screenshot comes out the same size on every Mac and every run.
        if let raw = UserDefaults.standard.string(forKey: "ClinicWindowContentSize"),
           case let parts = raw.split(separator: "x").compactMap({ Double($0) }), parts.count == 2 {
            Task {
                try? await Task.sleep(for: .seconds(1))
                guard let window = tabs.activeWindow.nsWindow else { return }
                window.setContentSize(NSSize(width: parts[0], height: parts[1]))
                window.center()
            }
        }
        if UserDefaults.standard.bool(forKey: "ClinicMCPServersOnLaunch") {
            Task { try? await Task.sleep(for: .seconds(1)); NotificationCenter.default.post(name: .clinicMCPServers, object: nil) }
        }
        // `-ClinicNewSessionOnLaunch /path/to/project` starts a Claude session there (smoke test for the hook binding).
        if let path = UserDefaults.standard.string(forKey: "ClinicNewSessionOnLaunch"), !path.isEmpty {
            // `-ClinicPromptOnLaunch <text>`: send a first prompt, so a smoke run produces a real
            // turn to look at in the diff panel (ADR-080).
            // `-ClinicNewSessionWorktreeOnLaunch <name>`: start it in a worktree, so a stop meets the CLI's
            // exit dialog (ADR-190).
            let worktreeName = UserDefaults.standard.string(forKey: "ClinicNewSessionWorktreeOnLaunch")
            tabs.newSession(projectPath: path, model: "haiku", worktree: !(worktreeName ?? "").isEmpty, worktreeName: worktreeName,
                            prompt: UserDefaults.standard.string(forKey: "ClinicPromptOnLaunch"))
            // `-ClinicStopAfterLaunch <seconds>`: exercise the graceful Stop path (ADR-063).
            // `-ClinicSwitchModelAfterLaunch <alias>`: exercise /model via the footer path (ADR-064).
            if let alias = UserDefaults.standard.string(forKey: "ClinicSwitchModelAfterLaunch"), !alias.isEmpty {
                Task { try? await Task.sleep(for: .seconds(9)); if let t = tabs.selectedTab { tabs.switchModel(t, to: alias) } }
            }
            let stopAfter = UserDefaults.standard.double(forKey: "ClinicStopAfterLaunch")
            if stopAfter > 0 { Task { try? await Task.sleep(for: .seconds(stopAfter)); if let t = tabs.selectedTab { tabs.stop(t) } } }
        }
        // `-ClinicGenerateIconOnLaunch /path/to/project`: open the icon sheet for a project (ADR-076 smoke test).
        if let path = UserDefaults.standard.string(forKey: "ClinicGenerateIconOnLaunch"), !path.isEmpty {
            Task { try? await Task.sleep(for: .seconds(2)); NotificationCenter.default.post(name: .clinicGenerateIcon, object: path) }
        }
        if UserDefaults.standard.bool(forKey: "ClinicNewChatOnLaunch") { tabs.newChat() }
        // `-ClinicNewSessionSheetOnLaunch YES`: the project picker (ADR-121), once the roster has landed.
        if UserDefaults.standard.bool(forKey: "ClinicNewSessionSheetOnLaunch") {
            Task { await sessions.initialScan?.value; NotificationCenter.default.post(name: .clinicNewSession, object: nil) }
        }
        if let path = UserDefaults.standard.string(forKey: "ClinicNewSessionScreenOnLaunch"), !path.isEmpty {
            tabs.startNewSession(projectPath: path)
            // `-ClinicDraftPromptOnLaunch <text>`: fill the editor, so a screenshot shows typed text where the
            // placeholder would otherwise be — the only way to check the two line up (ADR-082).
            if let text = UserDefaults.standard.string(forKey: "ClinicDraftPromptOnLaunch"), !text.isEmpty {
                tabs.editingDraft?.prompt = text
            }
            // `-ClinicDraftEffortOnLaunch <level>`: the effort gauge only has something to show once a level is set.
            if let effort = UserDefaults.standard.string(forKey: "ClinicDraftEffortOnLaunch"), !effort.isEmpty {
                tabs.editingDraft?.effort = effort
            }
            // `-ClinicDraftWorktreeOnLaunch YES [-ClinicDraftBranchOnLaunch <name>]` (ADR-083): the worktree row
            // is only on screen once the toggle is on.
            if UserDefaults.standard.bool(forKey: "ClinicDraftWorktreeOnLaunch") {
                tabs.editingDraft?.worktree = true
                if let name = UserDefaults.standard.string(forKey: "ClinicDraftBranchOnLaunch") { tabs.editingDraft?.worktreeName = name }
                // `-ClinicDraftWorktreeBaseOnLaunch default|current|branch:<ref>` (ADR-118).
                if let raw = UserDefaults.standard.string(forKey: "ClinicDraftWorktreeBaseOnLaunch"), let base = WorktreeBase(rawValue: raw) {
                    tabs.editingDraft?.worktreeBase = base
                }
            }
        }
        // `-ClinicSelectTabAfterLaunch <index>`: select a tab once launch tabs exist (attention smoke tests).
        if UserDefaults.standard.object(forKey: "ClinicSelectTabAfterLaunch") != nil {
            let i = UserDefaults.standard.integer(forKey: "ClinicSelectTabAfterLaunch")
            Task { try? await Task.sleep(for: .seconds(4)); tabs.selectIndex(i) }
        }
        // `-ClinicMoveToNewWindowAfterLaunch <seconds>`: move the selected tab to a new window (ADR-072 smoke test).
        let moveAfter = UserDefaults.standard.double(forKey: "ClinicMoveToNewWindowAfterLaunch")
        if moveAfter > 0 { Task { try? await Task.sleep(for: .seconds(moveAfter)); if let t = tabs.selectedTab { tabs.moveToNewWindow(t) } } }
        // `-ClinicMarketplaceOnLaunch YES [-ClinicMarketplaceSection discover|installed|marketplaces]`
        // [-ClinicMarketplaceSelect <plugin@marketplace>] [-ClinicMarketplaceQuery <text>] (ADR-084 smoke test):
        // the screen has states — a selected plugin's detail, a filtered list — no click-free run could reach.
        if UserDefaults.standard.bool(forKey: "ClinicMarketplaceOnLaunch") {
            if let raw = UserDefaults.standard.string(forKey: "ClinicMarketplaceSection"),
               let section = MarketplaceModel.Section(rawValue: raw) { marketplace.section = section }
            if let q = UserDefaults.standard.string(forKey: "ClinicMarketplaceQuery") { marketplace.query = q }
            Task {
                try? await Task.sleep(for: .seconds(1))
                tabs.activeWindow.screen = .marketplace
                if let id = UserDefaults.standard.string(forKey: "ClinicMarketplaceSelect") {
                    // Wait for the catalogue the screen loads on appear before pointing at a row in it.
                    for _ in 0..<40 where self.marketplace.selectedId == nil {
                        if self.marketplace.hasLoaded { self.marketplace.selectedId = id; break }
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                }
            }
        }
        // `-ClinicPreferencesOnLaunch <tab>`: open Preferences (ADR-073 smoke test).
        if UserDefaults.standard.bool(forKey: "ClinicPreferencesOnLaunch") {
            Task { try? await Task.sleep(for: .seconds(2)); NotificationCenter.default.post(name: .clinicOpenSettings, object: nil) }
        }
        // `-ClinicCaffeineOnLaunch YES`: hold the sleep assertion (ADR-075 smoke test; check with `pmset -g assertions`).
        if UserDefaults.standard.bool(forKey: "ClinicCaffeineOnLaunch") { caffeine.isOn = true }
        // `-ClinicCloseSecondaryAfterLaunch <seconds>`: close the newest secondary window so its tabs re-home (ADR-072 smoke test).
        let closeAfter = UserDefaults.standard.double(forKey: "ClinicCloseSecondaryAfterLaunch")
        if closeAfter > 0 { Task { try? await Task.sleep(for: .seconds(closeAfter)); tabs.windows.last(where: { !$0.isPrimary })?.nsWindow?.performClose(nil) } }
        // `-ClinicSelectModeOnLaunch YES`: sidebar select mode (ADR-074 smoke test).
        if UserDefaults.standard.bool(forKey: "ClinicSelectModeOnLaunch") { Task { try? await Task.sleep(for: .seconds(2)); tabs.activeWindow.selectMode = true } }
        // `-ClinicForkOnLaunch <session-id>`: fork an existing session (ADR-063).
        if let raw = UserDefaults.standard.string(forKey: "ClinicForkOnLaunch"), !raw.isEmpty {
            Task { await sessions.initialScan?.value; if let s = sessions.sessions[SessionID(raw)] { tabs.fork(s) } }
        }
    }

    /// If Clinic was launched from inside a Claude Code session (e.g. `open` from a terminal), the CLI's
    /// marker variables would make every session Clinic starts look like a nested child session and
    /// disable transcript saving. Shells spawned by libghostty inherit Clinic's environment, so unset them here.
    private func scrubInheritedClaudeEnvironment() {
        let keep: Set<String> = ["CLAUDE_CONFIG_DIR"]
        let exact: Set<String> = ["CLAUDECODE", "CLAUDE_PID", "CLAUDE_EFFORT"]
        for key in ProcessInfo.processInfo.environment.keys where (exact.contains(key) || key.hasPrefix("CLAUDE_CODE_")) && !keep.contains(key) {
            unsetenv(key)
        }
    }

    /// When Xcode runs Clinic it injects its diagnostics into our environment — `DYLD_INSERT_LIBRARIES`
    /// for the main-thread checker and the view debugger, `DYLD_*_PATH` pointing into DerivedData, and
    /// `METAL_DEVICE_WRAPPER_TYPE=1` for Metal API validation. Every shell libghostty spawns inherits
    /// them, and so does anything that shell launches, which is not what those switches were turned on
    /// for: a `studio`, `code` or `xed` run from a Clinic terminal comes up under the validation layer
    /// and loads dylibs out of Clinic's build directory. Android Studio dies outright — Skia's Metal
    /// backend trips a validation assertion that aborts the JVM seconds after launch (ADR-145).
    ///
    /// dyld has read these by now, so unsetting them changes nothing for us and everything for our
    /// children. A Clinic launched any other way has none of them.
    private func scrubInheritedDebuggerEnvironment() {
        let prefixes = ["DYLD_", "METAL_", "MTL_", "__XCODE", "__XPC_DYLD"]
        let exact: Set<String> = [
            "MallocNanoZone", "MallocStackLogging", "MallocStackLoggingNoCompact", "MallocScribble",
            "MallocGuardEdges", "MallocErrorAbort", "NSZombieEnabled", "NSUnbufferedIO",
            "OS_ACTIVITY_TOOLS_PRIVACY", "OS_ACTIVITY_TOOLS_OVERSIZE", "OS_ACTIVITY_DT_MODE",
        ]
        for key in ProcessInfo.processInfo.environment.keys where exact.contains(key) || prefixes.contains(where: key.hasPrefix) {
            unsetenv(key)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        tabs.runtime?.setFocus(true)
        tabs.selectedTab?.unread = false
        tabs.updateBadge()
    }
    func applicationDidResignActive(_ notification: Notification) { tabs.runtime?.setFocus(false) }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Quick Look (ADR-107)

    // The system's preview panel finds its controller by walking the responder chain from the first
    // responder up to here. The app delegate is the last link, and therefore the only one that is in
    // the chain whichever half of the Images pane has focus — a thumbnail row is SwiftUI's, the
    // viewer is an `NSView`, and neither is a reliable place to answer for the panel.
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { ImageQuickLook.shared.take(panel) }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { ImageQuickLook.shared.release(panel) }

    func applicationWillTerminate(_ notification: Notification) {
        // An explicit quit switches the wake agent off until the next login (ADR-095).
        AutomationWake.suppressUntilNextLogin()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let running = tabs.runningCount
        if running == 0, tabs.runs.runningCount > 0, !WindowLifecycle.confirmQuit(runningRuns: tabs.runs.runningCount) {
            return .terminateCancel
        }
        if running > 0 {
            switch WindowLifecycle.quitChoice(runningCount: running, runningRuns: tabs.runs.runningCount) {
            case .cancel: return .terminateCancel
            case .hide: NSApp.windows.forEach { if $0.canBecomeMain { $0.orderOut(nil) } }; return .terminateCancel
            case .backgroundAll:
                for tab in tabs.tabs where tab.sessionId != nil && tab.isAtPrompt { tabs.background(tab) }
                Task { try? await Task.sleep(for: .seconds(3)); self.finishTermination() }
                return .terminateLater
            case .quit:
                for tab in tabs.tabs where tab.isRunningClaude && !tab.isAttached { tabs.stop(tab) }
                Task {
                    // Bounded wait for clean exits, then tear down.
                    for _ in 0..<25 { if self.tabs.tabs.allSatisfy({ $0.state == .exited || $0.state == nil || $0.childExited }) { break }; try? await Task.sleep(for: .milliseconds(200)) }
                    self.finishTermination()
                }
                return .terminateLater
            }
        }
        finishTermination()
        return .terminateLater
    }

    private func finishTermination() {
        FileWindowController.closeAll()
        ImageWindowController.closeAll()
        for tab in tabs.tabs { tab.surface.free(); tab.panelSurfaces.forEach { $0.free() } }
        tabs.runs.tearDown()
        hooks.stop()
        mcp.stop()
        Task { await sessions.flush(); await tabs.composer.flush(); NSApp.reply(toApplicationShouldTerminate: true) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { WindowLifecycle.showMainWindow() }
        return true
    }
}

struct ClinicCommands: Commands {
    let tabs: TabStore
    let bindings: KeyBindings
    let caffeine: CaffeineController
    let soundPacks: SoundPackStore
    var sessions: SessionStore { tabs.sessions }
    private var selectedSession: SessionSummary? { tabs.selectedTab?.sessionId.flatMap { sessions.sessions[$0] } }
    private func key(_ a: ShortcutAction) -> KeyboardShortcut? { bindings.shortcut(for: a) }

    var body: some Commands {
        // ADR-108 moved the settings out of the `Settings` scene, which is what normally provides
        // this item; it is rebuilt here so the app menu and ⌘, are unchanged for the reader.
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { NotificationCenter.default.post(name: .clinicOpenSettings, object: nil) }
                .keyboardShortcut(",", modifiers: .command)
        }
        CommandGroup(replacing: .newItem) {
            Button("New Session") { tabs.startNewSession() }.keyboardShortcut(key(.newSession))
            Button("New Session in Folder…") { NotificationCenter.default.post(name: .clinicNewSession, object: nil) }.keyboardShortcut(key(.newSessionInFolder))
            Button("New Chat") { tabs.newChat() }.keyboardShortcut(key(.newChat))
            Button("New Terminal Tab") { tabs.newTerminalTab() }.keyboardShortcut(key(.newShell)).disabled(tabs.selectedTab?.sessionId == nil)
            Button("New Window") { tabs.openNewWindow() }.keyboardShortcut(key(.newWindow))
            Divider()
            Button("Add Project Folder…") { if let path = ProjectFolderPicker.choose() { sessions.addProject(path) } }
            Button("Clone Repository…") { CloneRequest.post() }
            Divider()
            Button("Close Tab") { tabs.closeFront() }.keyboardShortcut(key(.closeTab)).disabled(tabs.selectedTab == nil && tabs.editingDraft == nil)
        }
        CommandMenu("Session") {
            Button("Rename…") { if let s = selectedSession { SessionActions.rename(s, sessions: sessions) } }
                .keyboardShortcut(key(.renameSession)).disabled(selectedSession == nil)
            Button(selectedSession.map { sessions.isFavorite($0.id) } == true ? "Remove from Favorites" : "Add to Favorites") {
                if let s = selectedSession { sessions.toggleFavorite(s.id) }
            }.keyboardShortcut(key(.toggleFavorite)).disabled(selectedSession == nil)
            Button("Archive") { if let s = selectedSession { SessionActions.archive(s, sessions: sessions, tabs: tabs) } }
                .keyboardShortcut(key(.archiveSession)).disabled(selectedSession == nil)
            Button("Undo Archive") { sessions.undoArchive() }
                .keyboardShortcut(key(.undoArchive)).disabled(!sessions.canUndoArchive)
            Button("Stop Session") { if let t = tabs.selectedTab { tabs.stopSession(t) } }
                .keyboardShortcut(key(.stopSession)).disabled(!tabs.canStopSelected)
            Button("Fork Session") { if let s = selectedSession { tabs.fork(s) } }.keyboardShortcut(key(.forkSession)).disabled(selectedSession == nil)
            Button("New Child Session…") { if let s = selectedSession { tabs.startChildSession(of: s) } }.disabled(selectedSession == nil)
            Button("Background This Session") { if let t = tabs.selectedTab { tabs.background(t) } }
                .keyboardShortcut(key(.backgroundSession)).disabled(!tabs.canBackgroundSelected)
            Button("Details…") { NotificationCenter.default.post(name: .clinicSessionDetails, object: nil) }
                .keyboardShortcut(key(.sessionDetails)).disabled(selectedSession == nil)
            Button("Replay…") { if let s = selectedSession { tabs.openReplay(s) } }
                .keyboardShortcut(key(.replaySession)).disabled(selectedSession == nil)
            Divider()
            Button("Jump to Session…") { NotificationCenter.default.post(name: .clinicQuickSwitch, object: nil) }
                .keyboardShortcut(key(.jumpToSession))
        }
        CommandMenu("Run") {
            RunCommandItems(tabs: tabs, key: key)
        }
        CommandGroup(after: .sidebar) {
            Button("Tasks") { NotificationCenter.default.post(name: .clinicTasks, object: nil) }.keyboardShortcut(key(.tasks))
            Button("MCP Servers") { NotificationCenter.default.post(name: .clinicMCPServers, object: nil) }.keyboardShortcut(key(.mcpServers))
            Button("Marketplace") { NotificationCenter.default.post(name: .clinicMarketplace, object: nil) }.keyboardShortcut(key(.marketplace))
            Button("Automations") { NotificationCenter.default.post(name: .clinicAutomations, object: nil) }.keyboardShortcut(key(.automations))
            Button("Sounds") { NotificationCenter.default.post(name: .clinicSounds, object: nil) }.keyboardShortcut(key(.sounds))
            Toggle("Select Sessions", isOn: Binding(get: { tabs.activeWindow.selectMode }, set: { tabs.activeWindow.selectMode = $0 })).keyboardShortcut(key(.selectSessions))
            Menu("Caffeine") {
                CaffeineModeItems(caffeine: caffeine)
                Divider()
                Button(caffeine.toggleTitle) { caffeine.toggle() }.keyboardShortcut(key(.caffeine))
            }
            Menu("Sound Packs") { SoundPackPauseItems(store: soundPacks, shortcut: key(.toggleSoundPacks)) }
                .disabled(soundPacks.installed.isEmpty)
            Toggle("Show Archived Sessions", isOn: Binding(get: { sessions.showArchived }, set: { sessions.showArchived = $0 }))
            Toggle("Show Folder Paths", isOn: Binding(get: { UserDefaults.standard.bool(forKey: "ClinicShowFolderPaths") }, set: { UserDefaults.standard.set($0, forKey: "ClinicShowFolderPaths") }))
            Picker("Session Rows", selection: Binding(get: { UserDefaults.standard.string(forKey: SessionRowStyle.defaultsKey) ?? SessionRowStyle.default.rawValue }, set: { UserDefaults.standard.set($0, forKey: SessionRowStyle.defaultsKey) })) {
                ForEach(SessionRowStyle.allCases) { Text($0.title).tag($0.rawValue) }
            }
            Picker("Sort Sessions By", selection: Binding(get: { UserDefaults.standard.string(forKey: "ClinicSessionSort") ?? "activity" }, set: { UserDefaults.standard.set($0, forKey: "ClinicSessionSort"); sessions.update { _ in } })) {
                Text("Last Activity").tag("activity"); Text("Creation Time").tag("created")
            }
            Divider()
            Button("Collapse All Projects") { sessions.collapseAll() }
            Button("Expand All Projects") { sessions.expandAll() }
            Menu("Project Group") { ProjectGroupScopeItems(sessions: sessions, window: tabs.activeWindow, key: key) }
        }
        CommandMenu("Panel") {
            Button(tabs.selectedTab?.panel.isVisible == true ? "Hide Panel" : "Show Panel") { tabs.togglePanelVisibility() }
                .keyboardShortcut(key(.togglePanelVisibility)).disabled(tabs.selectedTab == nil)
            Toggle(tabs.isImagesPaneFront ? "Show Media List" : "Show File Tree",
                   isOn: Binding(get: { tabs.browserListShown }, set: { _ in tabs.toggleBrowserList() }))
                .keyboardShortcut(key(.toggleFileTree)).disabled(!tabs.canToggleBrowserList)
            // ADR-191: one item that cycles, so the chord is one chord; the header shows all three.
            Button("Cycle Markdown View (\(EditorPrefs.shared.markdownMode.title))") { EditorPrefs.shared.cycleMarkdownMode() }
                .keyboardShortcut(key(.cycleMarkdownView)).disabled(!tabs.isMarkdownFront)
            Button("Quick Look") { tabs.quickLookFrontImage() }
                .keyboardShortcut(key(.quickLookImage)).disabled(!tabs.isImagesPaneFront)
            Button("Copy Grill Round as Markdown") { tabs.copyFrontGrillRound() }
                .keyboardShortcut(key(.copyGrillRound)).disabled(!tabs.isGrillPaneFront)
            // ADR-133: the only way to look at the pane without an agent, and the way to test it.
            Button("Post a Sample Round") { tabs.postSampleGrillRound() }
                .disabled(!tabs.canPostSampleGrillRound)
            Divider()
            // ADR-188: reading a diff without the mouse, in the Diff panel or a pull request's files.
            Button("Next Change") { tabs.frontDiffBrowser?.goToChange(1) }
                .keyboardShortcut(key(.nextDiffChange)).disabled(tabs.frontDiffBrowser == nil)
            Button("Previous Change") { tabs.frontDiffBrowser?.goToChange(-1) }
                .keyboardShortcut(key(.previousDiffChange)).disabled(tabs.frontDiffBrowser == nil)
            Button("Next Changed File") { tabs.frontDiffBrowser?.selectAdjacentFile(1) }
                .keyboardShortcut(key(.nextDiffFile)).disabled(tabs.frontDiffBrowser == nil)
            Button("Previous Changed File") { tabs.frontDiffBrowser?.selectAdjacentFile(-1) }
                .keyboardShortcut(key(.previousDiffFile)).disabled(tabs.frontDiffBrowser == nil)
            Button("Mark File Viewed") { tabs.frontDiffBrowser?.toggleViewed() }
                .keyboardShortcut(key(.markDiffFileViewed)).disabled(tabs.frontDiffBrowser == nil)
            Divider()
            Button("Terminal") { tabs.togglePanel() }.keyboardShortcut(key(.togglePanel)).disabled(tabs.selectedTab == nil)
            Button("New Terminal") { tabs.newTerminal() }.keyboardShortcut(key(.newTerminal)).disabled(tabs.selectedTab == nil)
            Button("Diff") { tabs.toggleDiffPanel() }.keyboardShortcut(key(.toggleDiffPage)).disabled(tabs.selectedTab == nil)
            Button("Files") { tabs.toggleEditor() }.keyboardShortcut(key(.toggleEditor)).disabled(tabs.selectedTab == nil)
            Button("Media") { tabs.toggleAttachments() }.keyboardShortcut(key(.toggleAttachments)).disabled(tabs.selectedTab?.sessionId == nil)
            Button("Grill") { tabs.toggleGrill() }.keyboardShortcut(key(.toggleGrill)).disabled(tabs.selectedTab?.sessionId == nil)
            Button("Pull Request") { tabs.togglePRPage() }.keyboardShortcut(key(.togglePRPage)).disabled(tabs.selectedTab.map { tabs.pullRequests(for: $0).isEmpty } ?? true)
            // ADR-220: the same views beside Claude, each on its opener's chord with ⌥.
            Menu("Beside Claude") {
                Button("Terminal") { tabs.showPane(.terminal, area: .main, bringHere: true) }.keyboardShortcut(key(.terminalBeside))
                Button("New Terminal") { tabs.newTerminal(area: .main) }.keyboardShortcut(key(.newTerminalBeside))
                Button("Diff") { tabs.showPane(.diff, area: .main, bringHere: true) }.keyboardShortcut(key(.diffBeside))
                Button("Files") { tabs.showPane(.files, area: .main, bringHere: true) }.keyboardShortcut(key(.filesBeside))
                Button("Media") { tabs.showPane(.attachments, area: .main, bringHere: true) }.keyboardShortcut(key(.mediaBeside)).disabled(tabs.selectedTab?.sessionId == nil)
                Button("Grill") { tabs.toggleGrill(area: .main) }.keyboardShortcut(key(.grillBeside)).disabled(tabs.selectedTab?.sessionId == nil)
                Button("Pull Request") { tabs.togglePRPage(area: .main) }.keyboardShortcut(key(.prBeside)).disabled(tabs.selectedTab.map { tabs.pullRequests(for: $0).isEmpty } ?? true)
            }
            .disabled(tabs.selectedTab == nil)
            Divider()
            Button("Next Panel Tab") { tabs.cyclePanelTab(1) }.keyboardShortcut(key(.nextPanelTab)).disabled((tabs.selectedTab?.panel.panes.count ?? 0) < 2)
            Button("Previous Panel Tab") { tabs.cyclePanelTab(-1) }.keyboardShortcut(key(.previousPanelTab)).disabled((tabs.selectedTab?.panel.panes.count ?? 0) < 2)
            Button("Close Panel Tab") { tabs.closeFrontPane() }.keyboardShortcut(key(.closePanelTab)).disabled(tabs.selectedTab?.panel.selected == nil)
        }
        CommandMenu("Tabs") {
            // Tabs are the selected session's (ADR-212), in the area the keyboard is in (ADR-220).
            Button("Next Tab") { tabs.cycleTab(1) }.keyboardShortcut(key(.nextTab)).disabled(tabs.selectedTab == nil)
            Button("Previous Tab") { tabs.cycleTab(-1) }.keyboardShortcut(key(.previousTab)).disabled(tabs.selectedTab == nil)
            ForEach(0..<9, id: \.self) { i in
                Button("Tab \(i + 1)") { tabs.selectTab(number: i + 1) }.keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: .command)
                    .disabled(tabs.selectedTab == nil)
            }
            Divider()
            Button("Next Session") { tabs.cycleSessions(1) }.keyboardShortcut(key(.nextSession))
            Button("Previous Session") { tabs.cycleSessions(-1) }.keyboardShortcut(key(.previousSession))
            Button("Next Open Session in Sidebar") { tabs.walkOpenSessions(1) }.keyboardShortcut(key(.nextOpenSession))
            Button("Previous Open Session in Sidebar") { tabs.walkOpenSessions(-1) }.keyboardShortcut(key(.previousOpenSession))
            Divider()
            Button("Move Session to New Window") { if let t = tabs.selectedTab { tabs.moveToNewWindow(t) } }.keyboardShortcut(key(.moveTabToNewWindow)).disabled(tabs.selectedTab == nil)
        }
    }
}

extension Notification.Name {
    static let clinicNewSession = Notification.Name("com.r0adkll.clinic.newSession")
    static let clinicQuickSwitch = Notification.Name("com.r0adkll.clinic.quickSwitch")
    static let clinicSessionDetails = Notification.Name("com.r0adkll.clinic.sessionDetails")
    static let clinicMCPServers = Notification.Name("com.r0adkll.clinic.mcpServers")
    static let clinicMarketplace = Notification.Name("com.r0adkll.clinic.marketplace")
    static let clinicAutomations = Notification.Name("com.r0adkll.clinic.automations")
    static let clinicSounds = Notification.Name("com.r0adkll.clinic.sounds")
    static let clinicTasks = Notification.Name("com.r0adkll.clinic.tasks")
    /// Object: the `WorkItemRef` to reveal (ADR-114).
    static let clinicShowTask = Notification.Name("com.r0adkll.clinic.showTask")
    /// Object: the project path whose task source to edit (ADR-113).
    static let clinicTaskSource = Notification.Name("com.r0adkll.clinic.taskSource")
    static let clinicGenerateIcon = Notification.Name("com.r0adkll.clinic.generateIcon")
    static let clinicGitPull = Notification.Name("com.r0adkll.clinic.gitPull")
    /// Object: a `CloneRequest`, or nil for an empty sheet (ADR-168).
    static let clinicCloneProject = Notification.Name("com.r0adkll.clinic.cloneProject")
    static let clinicOpenWindow = Notification.Name("com.r0adkll.clinic.openWindow")
    static let clinicOpenSettings = Notification.Name("com.r0adkll.clinic.openSettings")
}
