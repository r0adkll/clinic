import AppKit
import os
import ClinicCore

/// Answers the MCP shim's tools/list and tools/call for a session (ADR-056). All handlers run on the main actor.
@MainActor
final class MCPToolService {
    private static let log = Logger(subsystem: "com.r0adkll.clinic", category: "mcp")
    let server: MCPServer
    let configDirectory: URL
    private weak var tabs: TabStore?
    private weak var sessions: SessionStore?
    private weak var history: NotificationStore?
    private weak var notifications: NotificationService?
    private weak var prs: PRStore?
    private weak var reports: SessionReportService?

    init(appSupport: URL = ClinicPaths.appSupport) {
        server = MCPServer(socketPath: MCPServer.defaultSocketPath(appSupport: appSupport, suffix: HookService.instanceSuffix))
        configDirectory = appSupport.appendingPathComponent(ClinicPaths.directoryName, isDirectory: true).appendingPathComponent("mcp", isDirectory: true)
    }

    func start(tabs: TabStore, sessions: SessionStore, history: NotificationStore, notifications: NotificationService, prs: PRStore,
               reports: SessionReportService? = nil) {
        self.tabs = tabs; self.sessions = sessions; self.history = history; self.notifications = notifications; self.prs = prs
        self.reports = reports
        server.handler = { [weak self] req in
            guard let self else { return MCPServer.Response(["error": ["code": -32603, "message": "Clinic is shutting down"]]) }
            return await self.respond(req)
        }
        // A start_session that waits holds its call until the child reports (ADR-182); nothing else may.
        server.timeout = { req in
            req.method == "tools/call" && req.toolName == "start_session" && (req.arguments["wait"] as? Bool ?? false) ? nil : MCPServer.defaultTimeout
        }
        do { try server.start(); Self.log.info("mcp server listening at \(self.server.socketPath, privacy: .public)") }
        catch { Self.log.error("mcp server failed: \(error, privacy: .public)") }
    }

    func stop() { server.stop() }

    static func isEnabled(_ spec: MCPToolSpec) -> Bool {
        UserDefaults.standard.object(forKey: "ClinicTool_" + spec.name) as? Bool ?? spec.defaultEnabled
    }

    var enabledTools: [MCPToolSpec] { MCPToolSpec.all.filter(Self.isEnabled) }

    /// The tools one session sees: everything switched on, less `report_to_parent` for a session that
    /// has no parent to report to (ADR-182). A fork's shim asks with its placeholder id before the
    /// real one is known, so the tab's pending flag counts too.
    func enabledTools(for sessionId: SessionID) -> [MCPToolSpec] {
        let tab = tabs?.tab(routing: sessionId)
        let reporting = tab?.pendingReporting == true || (reports?.isReporting(tab?.sessionId ?? sessionId) ?? false)
        return enabledTools.filter { $0.name != "report_to_parent" || reporting }
    }

    /// Writes the per-session config file and returns its path (ADR-056).
    func configPath(for id: SessionID) -> String? {
        do {
            try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
            let url = configDirectory.appendingPathComponent("\(id.rawValue).json")
            try MCPConfig.json(helperPath: HookService.helperPath, socketPath: server.socketPath, sessionId: id).write(to: url, options: .atomic)
            return url.path
        } catch {
            Self.log.error("mcp config: \(error, privacy: .public)")
            return nil
        }
    }

    // MARK: Dispatch

    /// The wrapped response crosses back to the server's thread; the dictionary alone could not.
    private func respond(_ req: MCPServer.Request) async -> MCPServer.Response { MCPServer.Response(await handle(req)) }

    private func handle(_ req: MCPServer.Request) async -> [String: Any] {
        switch req.method {
        case "tools/list":
            Self.log.info("tools/list from session \(req.sessionId.rawValue, privacy: .public)")
            return ["result": ["tools": enabledTools(for: req.sessionId).map(\.listEntry)]]
        case "instructions":
            // The shim asks at `initialize` rather than answering from a constant, so a tool the user
            // has switched off is never advertised (ADR-131).
            return ["result": ["instructions": MCPToolSpec.instructions(for: enabledTools(for: req.sessionId))]]
        case "tools/call":
            guard let name = req.toolName, let spec = MCPToolSpec.all.first(where: { $0.name == name }) else {
                return MCPToolSpec.textResult("Unknown tool", isError: true)
            }
            guard Self.isEnabled(spec) else { return MCPToolSpec.textResult("The user has disabled \(name) in Clinic.", isError: true) }
            guard let tab = tabs?.tab(routing: req.sessionId) else { return MCPToolSpec.textResult("Session is not open in Clinic.", isError: true) }
            Self.log.info("tool \(name, privacy: .public) for \(req.sessionId.rawValue, privacy: .public)")
            // The shim was launched with the tab's first id; after `/clear` the tab has another (ADR-166).
            let sessionId = tab.sessionId ?? req.sessionId
            // The one call that may suspend: a start_session that waits for its child's report (ADR-182).
            if name == "start_session" { return await startSession(args: req.arguments, tab: tab, sessionId: sessionId) }
            return call(name, args: req.arguments, tab: tab, sessionId: sessionId)
        default:
            return ["error": ["code": -32601, "message": "Unsupported method \(req.method)"]]
        }
    }

    private func call(_ name: String, args: [String: Any], tab: Tab, sessionId: SessionID) -> [String: Any] {
        switch name {
        case "set_session_title":
            let title = (args["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return MCPToolSpec.textResult("title is required", isError: true) }
            sessions?.rename(sessionId, to: title)   // the tab bar reads the store, so this reaches both (ADR-031)
            return MCPToolSpec.textResult("Title set to “\(title)”.")

        case "notify_user":
            let message = args["message"] as? String ?? ""
            let title = args["title"] as? String ?? tab.title
            let lookingAtIt = tabs?.isFrontAndSelected(tab) ?? false
            tabs?.notify(tab, sessionId: sessionId, title: title, body: message, kind: .needsInput, witness: .agentAsked)
            return MCPToolSpec.textResult(lookingAtIt ? "The user is looking at this session; the message was added to their history without a notification." : "Notification delivered.")

        case "show_image":
            let path = (args["path"] as? String ?? "")
            // A video is taken on its type: whether AVFoundation can play it is an asynchronous
            // question, and the player says so in the pane if it cannot (ADR-174).
            guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path),
                  VideoFile.isVideo(path) || NSImage(contentsOfFile: path) != nil else {
                return MCPToolSpec.textResult("Not a readable image or video file: \(path)", isError: true)
            }
            let caption = args["caption"] as? String
            sessions?.update { s in s.attachments[sessionId, default: []].append(ClinicState.Attachment(path: path, caption: caption)) }
            tabs?.showPane(.attachments, in: tab)
            return MCPToolSpec.textResult("Shown in Clinic's Media panel.")

        case "ask_round":
            // ADR-131: post and return. The reader's answers come back as their next message, so this
            // must never block — a round takes minutes and `tools/call` has a 15 s budget (ADR-056).
            let round: GrillRound
            do { round = try GrillRound.from(arguments: args) }
            catch let error as GrillArgumentError { return MCPToolSpec.textResult(error.message, isError: true) }
            catch { return MCPToolSpec.textResult("Could not read the round: \(error)", isError: true) }

            sessions?.postGrillRound(round, to: sessionId)
            // Opens the pane **and takes the keyboard**, by the same path the reader's own ⌘⇧K takes
            // (ADR-139, over ADR-131). A round is the agent stopping and waiting, not showing something
            // in passing, so there is one way the pane opens and one thing that happens when it does.
            // In a tab the reader is not looking at, the keyboard waits until they go there (ADR-197).
            tabs?.toggleGrill(tab)
            let count = round.questions.count
            let noun = count == 1 ? "question" : "questions"
            // Same attention path as `notify_user`: an unanswered round is the canonical "needs you".
            tabs?.notify(tab, sessionId: sessionId, title: round.topic ?? tab.title,
                         body: "\(count) \(noun) waiting in the Grill pane", kind: .needsInput, witness: .agentAsked)
            return MCPToolSpec.textResult("""
                Posted \(count) \(noun) to the Grill pane. End your turn now — the user's answers \
                will arrive as their next message. Write the round out in the conversation as well if \
                you have not already, so it stays in the transcript.
                """)

        case "read_terminal":
            let lines = max(1, min(500, args["lines"] as? Int ?? 60))
            guard let text = tab.surface.visibleText else { return MCPToolSpec.textResult("Terminal text unavailable.", isError: true) }
            let tail = text.split(separator: "\n", omittingEmptySubsequences: false).suffix(lines).joined(separator: "\n")
            return MCPToolSpec.textResult(tail)

        case "run_in_terminal":
            let command = (args["command"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !command.isEmpty else { return MCPToolSpec.textResult("command is required", isError: true) }
            guard let tabs, let pane = tabs.idleShell(in: tab), let shell = pane.terminal else {
                return MCPToolSpec.textResult("Could not open a shell pane.", isError: true)
            }
            shell.sendLine(command)
            return MCPToolSpec.textResult("Command typed into the user's shell pane \"\(tabs.paneTitle(pane, in: tab))\": \(command)")

        case "attach_pr":
            guard let urlString = args["url"] as? String, let url = URL(string: urlString), let ref = PullRequestRef(url: url) else {
                return MCPToolSpec.textResult("url must be a GitHub pull request URL", isError: true)
            }
            sessions?.attachPullRequest(ref, to: sessionId)
            prs?.ensureLoaded([ref])
            return MCPToolSpec.textResult("Attached PR #\(ref.number).")

        case "report_to_parent":
            // ADR-182: the child says its result is ready; Clinic carries it.
            let message = (args["message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !message.isEmpty else { return MCPToolSpec.textResult("message is required", isError: true) }
            guard let reports else { return MCPToolSpec.textResult("Reporting is unavailable.", isError: true) }
            return MCPToolSpec.textResult(reports.report(from: sessionId, message: message))

        case "list_run_configurations", "run", "read_run_output", "stop_run":
            return runTool(name, args: args, tab: tab)

        default:
            return MCPToolSpec.textResult("Unknown tool \(name)", isError: true)
        }
    }

    // MARK: Children (ADR-182)

    /// `start_session`: a child under the caller, fresh or a fork of it, briefed to report back. With
    /// `wait` the call holds until the first report and returns it; the user stopping or closing the
    /// child, or Clinic quitting, ends the wait with an error the parent can act on.
    private func startSession(args: [String: Any], tab: Tab, sessionId: SessionID) async -> [String: Any] {
        let prompt = (args["prompt"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return MCPToolSpec.textResult("prompt is required", isError: true) }
        guard let tabs, let sessions, let reports else { return MCPToolSpec.textResult("Clinic cannot start sessions right now.", isError: true) }
        let fork = args["fork"] as? Bool ?? false
        let report = args["report"] as? Bool ?? true
        let wait = args["wait"] as? Bool ?? false
        let directory = fork ? (tab.pwd ?? tab.projectPath)
            : ((args["directory"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? tab.pwd ?? tab.projectPath)
        // The parent's own model and effort unless told otherwise; the permission mode is never inherited.
        let model = (args["model"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? tab.model
        let effort = (args["effort"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? tab.effort
        guard !wait || report else { return MCPToolSpec.textResult("wait needs report: a child that does not report has nothing to wait for.", isError: true) }
        let brief = reports.brief(parent: sessionId, parentTitle: tab.title, directory: directory, reporting: report)
        let keep = tabs.selectedTabId
        let childId: SessionID?
        if fork {
            guard let summary = sessions.sessions[sessionId] else { return MCPToolSpec.textResult("This session cannot be forked yet.", isError: true) }
            tabs.fork(summary, prompt: prompt, model: model, effort: effort, appendSystemPrompt: brief, reporting: report)
            childId = nil
        } else {
            childId = tabs.newSession(projectPath: directory, model: model, worktree: false, effort: effort, prompt: prompt,
                                      parent: SessionParent(id: sessionId, kind: .spawn), appendSystemPrompt: brief, reporting: report)
            guard childId != nil else { return MCPToolSpec.textResult("Clinic could not start the session.", isError: true) }
        }
        if let keep { tabs.selectedTabId = keep }
        let what = fork ? "a fork of this session" : "child session \(childId?.rawValue ?? "")"
        let where_ = fork ? "" : " in \(directory)"
        guard wait else {
            let back = report ? " It is briefed to report back with report_to_parent; the report arrives here as your next prompt." : ""
            let idNote = fork ? " Its id is assigned when it starts." : ""
            return MCPToolSpec.textResult("Started \(what)\(where_) as a background tab.\(idNote)\(back)")
        }
        Self.log.info("session \(sessionId.rawValue, privacy: .public) waits for a report from \(childId?.rawValue ?? "a fork", privacy: .public)")
        do {
            let message = try await reports.awaitFirstReport(for: sessionId, from: childId)
            let child = childId.flatMap { sessions.sessions[$0] }
            let title = child.map(sessions.displayName(for:)) ?? (fork ? "the fork" : "the child")
            let header = SessionReporting.header(childTitle: title, project: child.flatMap(ProjectGrouping.project(for:))?.name, id: childId ?? sessionId)
            return MCPToolSpec.textResult(SessionReporting.compose(header: header, message: message))
        } catch let ended as SessionReportService.WaitEnded {
            return MCPToolSpec.textResult("The child session ended before reporting: \(ended.reason). Its tab (if still open) has what it did.", isError: true)
        } catch {
            return MCPToolSpec.textResult("The wait ended: \(error)", isError: true)
        }
    }

    // MARK: Run configurations (ADR-122)

    /// The four run tools, for the session's own checkout. `run` executes only commands the user has
    /// run or saved in Clinic, so a `run.json` Claude wrote (or a cloned repo shipped) is not a way
    /// around Claude Code's own permission prompts.
    private func runTool(_ name: String, args: [String: Any], tab: Tab) -> [String: Any] {
        guard let tabs, let first = tabs.runContext(for: tab) else {
            return MCPToolSpec.textResult("This session has no project to run configurations for.", isError: true)
        }
        tabs.runs.ensureLoaded(checkout: first.checkout, projectPath: first.projectPath)
        let ctx = tabs.runContext(for: tab) ?? first
        let runs = tabs.runs
        if let error = ctx.fileError { return MCPToolSpec.textResult(error, isError: true) }
        guard let file = ctx.file, !file.configurations.isEmpty else {
            return MCPToolSpec.textResult("This project has no run configurations: there is no .clinic/run.json in \(ctx.projectPath). The user can ask you to set them up, or add them in Clinic's Run menu.", isError: name != "list_run_configurations")
        }
        func resolve() -> RunConfiguration? {
            (args["name"] as? String).flatMap { runs.configuration(named: $0, in: file) }
        }
        let names = file.configurations.map { "“\($0.name)”" }.joined(separator: ", ")

        switch name {
        case "list_run_configurations":
            let lines = file.configurations.map { config -> String in
                let what = config.isCompound ? "runs \((config.compound ?? []).joined(separator: " + ")) at once" : "`\(config.command ?? "")`"
                let state = file.members(of: config).map { RunText.status(runs.run(of: $0, checkout: ctx.checkout)) }.joined(separator: ", ")
                let trusted = runs.isTrusted(config, in: file) ? "" : " (not yet run by the user, so `run` will refuse it)"
                let device = config.device.map { p in
                    " Installs onto " + (runs.devices.chosen(p, projectPath: ctx.projectPath).map { "\($0.name)\($0.isRunning ? "" : ", which Clinic boots first")" } ?? "a \(p.title) the user picks") + "."
                } ?? ""
                return "- \(config.name) [id: \(config.id)]: \(what). \(state)\(device)\(trusted)" + optionLines(config, ctx: ctx)
            }
            return MCPToolSpec.textResult("Run configurations in \(ctx.checkout):\n" + lines.joined(separator: "\n"))

        case "run":
            guard let config = resolve() else { return MCPToolSpec.textResult("No configuration by that name. There are: \(names).", isError: true) }
            guard runs.isTrusted(config, in: file) else {
                return MCPToolSpec.textResult("The user hasn't run or saved “\(config.name)” in Clinic yet, so Clinic won't run it for you. Ask them to run it once from Clinic's Run menu (or save it in Edit Configurations).", isError: true)
            }
            let options: [String: [String: RunOptionValue]]
            switch agentOptions(args["options"], for: file.members(of: config), ctx: ctx) {
            case .success(let values): options = values
            case .failure(let problem): return MCPToolSpec.textResult(problem.message, isError: true)
            }
            let started = runs.start(config, file: file, checkout: ctx.checkout, projectPath: ctx.projectPath, from: tab, byUser: false,
                                     front: false, options: options)
            guard !started.isEmpty else { return MCPToolSpec.textResult("“\(config.name)” could not be started.", isError: true) }
            return MCPToolSpec.textResult("Started \(started.map(\.name).joined(separator: " and ")) in \(ctx.checkout). It runs in Clinic's Run pane; call read_run_output for its state and output.")

        case "read_run_output":
            guard let config = resolve() else { return MCPToolSpec.textResult("No configuration by that name. There are: \(names).", isError: true) }
            let lines = max(1, min(1000, args["lines"] as? Int ?? 80))
            let parts = file.members(of: config).map { member -> String in
                guard let run = runs.run(of: member, checkout: ctx.checkout) else { return "\(member.name): not started in this checkout." }
                var state = RunText.status(run)
                if case .running(let since) = run.status { state += " for \(RunStatus.duration(Date().timeIntervalSince(since)))" }
                if let step = run.preparing { state += " (preparing: \(step))" }
                if let problem = run.problem { state += " (it never started: \(problem))" }
                let output = RunPrompts.tail(run.output ?? "", lines: lines)
                return "\(member.name): \(state).\n```\n\(output)\n```"
            }
            return MCPToolSpec.textResult(parts.joined(separator: "\n\n"))

        case "stop_run":
            guard let config = resolve() else { return MCPToolSpec.textResult("No configuration by that name. There are: \(names).", isError: true) }
            let live = file.members(of: config).compactMap { runs.run(of: $0, checkout: ctx.checkout) }.filter(\.status.isRunning)
            guard !live.isEmpty else { return MCPToolSpec.textResult("“\(config.name)” is not running.") }
            for run in live { runs.stop(run) }
            return MCPToolSpec.textResult("Stopping \(live.map(\.name).joined(separator: " and ")). It gets Ctrl-C, then a terminate signal after five seconds.")

        default:
            return MCPToolSpec.textResult("Unknown tool \(name)", isError: true)
        }
    }

    // MARK: Run options (ADR-237)

    private struct OptionProblem: Error { let message: String }

    /// The options of `config` for `list_run_configurations`: one indented line each, with what it can
    /// be and the value a run without `options` would use (the user's last).
    private func optionLines(_ config: RunConfiguration, ctx: RunContext) -> String {
        guard config.hasOptions, let runs = tabs?.runs else { return "" }
        let current = runs.rememberedOptions(config, projectPath: ctx.projectPath)
        return (config.options ?? []).map { option -> String in
            let now = current[option.id].map { RunOptions.raw(option, $0) } ?? ""
            let what: String = switch option.kind {
            case .choice: "one of " + option.choices.map { "“\($0.label)” (`\($0.value)`)" }.joined(separator: ", ")
            case .multi: "any of " + option.choices.map { "“\($0.label)” (`\($0.value)`)" }.joined(separator: ", ")
            case .boolean: "true or false" + (option.ifTrue.map { ", true adds `\($0)`" } ?? "")
            case .text: "any text, passed as one argument"
            }
            return "\n    - option `\(option.id)` (\(option.title)): \(what). Now `\(now)`."
        }.joined()
    }

    /// `run`'s `options` argument checked against every member that takes options: an id no member has,
    /// or a value that is not one of a choice's, is an error naming what is allowed. The user's last
    /// values fill in the rest; nothing here is remembered for them.
    private func agentOptions(_ raw: Any?, for members: [RunConfiguration], ctx: RunContext) -> Result<[String: [String: RunOptionValue]], OptionProblem> {
        guard let runs = tabs?.runs else { return .success([:]) }
        let given = raw as? [String: Any] ?? [:]
        if raw != nil, raw as? [String: Any] == nil { return .failure(OptionProblem(message: "`options` is an object of option id → value.")) }
        let withOptions = members.filter(\.hasOptions)
        let known = Set(withOptions.flatMap { ($0.options ?? []).map(\.id) })
        if let unknown = given.keys.sorted().first(where: { !known.contains($0) }) {
            let list = known.isEmpty ? "it takes none" : "it takes " + known.sorted().map { "`\($0)`" }.joined(separator: ", ")
            return .failure(OptionProblem(message: "No option `\(unknown)`: \(list)."))
        }
        var out: [String: [String: RunOptionValue]] = [:]
        for member in withOptions {
            var overrides: [String: RunOptionValue] = [:]
            for option in member.options ?? [] {
                guard let any = given[option.id] else { continue }
                guard let value = Self.optionValue(any), let valid = RunOptions.validated(value, for: option) else {
                    let allowed = option.kind == .choice || option.kind == .multi
                        ? " It takes " + option.choices.map { "“\($0.label)”" }.joined(separator: ", ") + "." : ""
                    return .failure(OptionProblem(message: "“\(any)” isn't a value for `\(option.id)`.\(allowed)"))
                }
                overrides[option.id] = valid
            }
            out[member.id] = RunOptions.values(for: member, remembered: runs.rememberedOptions(member, projectPath: ctx.projectPath),
                                               overrides: overrides)
        }
        return .success(out)
    }

    /// A JSON value from the tool call as an option value. JSON booleans arrive as `NSNumber`s, told
    /// apart from numbers by their CF type.
    private static func optionValue(_ any: Any) -> RunOptionValue? {
        if let n = any as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return .flag(n.boolValue) }
            return .text(n.stringValue)
        }
        if let s = any as? String { return .text(s) }
        if let a = any as? [Any] {
            let strings = a.compactMap { ($0 as? String) ?? ($0 as? NSNumber)?.stringValue }
            return strings.count == a.count ? .list(strings) : nil
        }
        return nil
    }
}
