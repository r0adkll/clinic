import Foundation

/// Clinic's own persisted state (ADR-021). Overlays keyed by session id; never written into ~/.claude (ADR-018).
public struct ClinicState: Codable, Sendable, Equatable {
    public var version: Int = 1
    public var manualNames: [SessionID: String] = [:]
    public var favorites: Set<SessionID> = []
    public var archived: [SessionID: Date] = [:]
    public var projectOrder: [String] = []
    /// Every project Clinic has seen, and when it first saw it. Sidebar membership and default
    /// order both come from this, so a project outlives its sessions (ADR-077).
    public var projectsAddedAt: [String: Date] = [:]
    public var lastModelByProject: [String: String] = [:]
    public var lastWorktreeByProject: [String: Bool] = [:]
    /// Per-project worktree base, set from the composer (ADR-118). No entry = the Settings default.
    public var worktreeBaseByProject: [String: WorktreeBase] = [:]
    public var selectedSessionId: SessionID?
    public var windowFrame: [Double]?   // x, y, w, h
    public var mutedSessions: Set<SessionID> = []
    /// Sessions Clinic started or imported (ADR-048). The sidebar shows only these.
    public var ownedSessions: [SessionID: OwnedSession] = [:]
    /// Projects the user removed from the sidebar (ADR-050); their sessions stay owned but hidden.
    public var removedProjects: Set<String> = []
    /// Images shown via `show_image` (ADR-056), newest last.
    public var attachments: [SessionID: [Attachment]] = [:]
    /// Folded project groups (ADR-062).
    public var collapsedProjects: Set<String> = []
    /// Scheduled prompts (ADR-095). Definitions only — a handful of small records; their run history
    /// grows without bound and lives in its own file (`AutomationRunStore`) so state stays small.
    public var automations: [Automation] = []
    /// Per-project task source overrides (ADR-113). No entry = Automatic (whatever `gh` resolves in the
    /// folder); a list replaces that; an empty list = None.
    public var taskSources: [String: [WorkItemSource]] = [:]
    /// Sessions started from a task, and the task (ADR-114). Clinic's own record, so it lives here
    /// rather than on the transcript-derived `SessionSummary` a rescan rebuilds.
    public var workItemLinks: [SessionID: [WorkItemRef]] = [:]
    /// PRs the agent attached with `attach_pr`, oldest first (ADR-228). Clinic's own record for the same reason
    /// as `workItemLinks`: the transcript never names them, so a rescan would drop them from the summary.
    public var attachedPullRequests: [SessionID: [PullRequestRef]] = [:]
    /// The run configuration ⌘R starts, per project (ADR-122). Never written into the repo's run.json.
    public var runSelectionByProject: [String: String] = [:]
    /// The option values last picked in the Run sheet (ADR-237): project → configuration id → option id →
    /// value. Shared by the project's worktrees, never written into the repo.
    public var runOptionsByProject: [String: [String: [String: RunOptionValue]]] = [:]
    /// Which Open In target a project opens in, by project path, overriding the global default
    /// (ADR-147). Personal to this Mac: the value is an app's path, which a teammate may not have.
    public var openInByProject: [String: String] = [:]
    /// Fingerprints (`RunTrust`) of commands the user has run from the UI or saved in the editor: the
    /// only ones Claude's `run` tool may execute (ADR-122).
    public var trustedRunCommands: Set<String> = []
    /// Pull requests the reader asked to be told about, by `PullRequestRef.id` (ADR-128). Persisted,
    /// so a watch outlives a relaunch; polling still only happens while the PR's session tab is open.
    public var watchedPullRequests: Set<String> = []
    /// The device each project's runs target, per platform (ADR-124): project → platform → `RunDevice.id`.
    public var runDeviceByProject: [String: [String: String]] = [:]
    /// Rounds the agent posted with `ask_round`, newest last, capped at `GrillRound.maxPerSession`
    /// (ADR-131). Persisted like `attachments` so a grill's decisions survive a relaunch — the pane
    /// itself is not persisted (ADR-079), only what it shows.
    public var grillRounds: [SessionID: [GrillRound]] = [:]
    /// Who each session came out of (ADR-181): a fork of it, or a session it (or the user, under it)
    /// started. Clinic's own record — the CLI writes nothing that links the two — so the sidebar can
    /// nest the child under its parent. Replaces ADR-156's `spawnedBy`, which decodes into it as spawns.
    public var parents: [SessionID: SessionParent] = [:]
    /// Parents whose children are folded in the sidebar (ADR-181), like `collapsedProjects`.
    public var collapsedSessions: Set<SessionID> = []
    /// What children reported to each parent (ADR-182), oldest first, capped at `SessionReport.maxPerParent`.
    /// Persisted so a report held while the parent was closed survives a relaunch.
    public var reports: [SessionID: [SessionReport]] = [:]
    /// Children that report to their parent (ADR-182); absent means the child does not.
    public var childReporting: [SessionID: ChildReporting] = [:]
    /// Each project's and session's sound pack, and what sessions drew from the rotation (ADR-201).
    public var soundPacks = SoundPackAssignments()
    /// Named sets of projects, in sidebar order (ADR-210). A project is in at most one.
    public var projectGroups: [ProjectGroup] = []
    /// Groups folded under their caption (ADR-210), like `collapsedProjects`.
    public var collapsedGroups: Set<UUID> = []

    public init() {}

    /// Records a report for `parent` (ADR-182). Delivered reports go first when the cap is reached;
    /// a held one is never dropped for a delivered one.
    public mutating func addReport(_ report: SessionReport, to parent: SessionID) {
        var list = reports[parent] ?? []
        list.append(report)
        while list.count > SessionReport.maxPerParent, let i = list.firstIndex(where: { !$0.isPending }) { list.remove(at: i) }
        reports[parent] = list
        childReporting[report.from, default: ChildReporting()].reportedAt = childReporting[report.from]?.reportedAt ?? report.at
    }

    public func pendingReports(for parent: SessionID) -> [SessionReport] { (reports[parent] ?? []).filter(\.isPending) }

    /// The sessions `id` is the parent of, nearest first (ADR-181).
    public func children(of id: SessionID) -> [SessionID] {
        parents.filter { $0.value.id == id && $0.key != id }.map(\.key).sorted { $0.rawValue < $1.rawValue }
    }

    /// Records a project the user added, started a session in, or imported into. Idempotent: an
    /// existing registration keeps its original date, so the project keeps its place (ADR-077).
    public mutating func registerProject(_ path: String, at date: Date = Date()) {
        guard !path.isEmpty else { return }
        removedProjects.remove(path)
        if projectsAddedAt[path] == nil { projectsAddedAt[path] = date }
    }

    /// Records a round the agent posted (ADR-131).
    ///
    /// A new round no longer closes the ones before it (ADR-142). ADR-132 made it supersede them because
    /// "the footer acts on one round", and ADR-141's title picker dissolved that: the footer acts on the
    /// round on screen, and the picker chooses it. Superseding cost a reader the round they were part
    /// way through answering. The history is still capped, oldest dropped first, so a session someone
    /// grills all day cannot grow this file without bound.
    public mutating func postGrillRound(_ round: GrillRound, to id: SessionID) {
        var rounds = grillRounds[id] ?? []
        rounds.append(round)
        if rounds.count > GrillRound.maxPerSession { rounds.removeFirst(rounds.count - GrillRound.maxPerSession) }
        grillRounds[id] = rounds
    }

    /// Throws a round away (ADR-133). It **removes** rather than recording a fifth outcome: "discarded"
    /// means gone, and the questions are still in the terminal and the transcript if they are wanted.
    /// This is the one thing in the Grill pane that destroys state, so only an explicit action calls it.
    public mutating func discardGrillRound(_ roundId: UUID, in id: SessionID) {
        guard var rounds = grillRounds[id] else { return }
        rounds.removeAll { $0.id == roundId }
        grillRounds[id] = rounds.isEmpty ? nil : rounds
    }

    /// Drops the registration without hiding the project's sessions: it disappears from the
    /// sidebar only while nothing visible lives in it (Archive Project, ADR-065).
    public mutating func unregisterProject(_ path: String) { projectsAddedAt[path] = nil }

    public struct Attachment: Codable, Sendable, Equatable, Identifiable {
        public var id: UUID
        public var path: String
        public var caption: String?
        public var addedAt: Date
        public init(id: UUID = UUID(), path: String, caption: String? = nil, addedAt: Date = Date()) { self.id = id; self.path = path; self.caption = caption; self.addedAt = addedAt }
    }

    public struct OwnedSession: Codable, Sendable, Equatable {
        public var projectPath: String
        public var addedAt: Date
        public var imported: Bool
        public init(projectPath: String, addedAt: Date = Date(), imported: Bool = false) {
            self.projectPath = projectPath; self.addedAt = addedAt; self.imported = imported
        }
    }

    enum CodingKeys: String, CodingKey {
        case version, manualNames, favorites, archived, projectOrder, projectsAddedAt, lastModelByProject, lastWorktreeByProject, worktreeBaseByProject, selectedSessionId, windowFrame, mutedSessions, ownedSessions, removedProjects, attachments, collapsedProjects, automations, taskSources, workItemLinks, attachedPullRequests, runSelectionByProject, runOptionsByProject, trustedRunCommands, runDeviceByProject, watchedPullRequests, grillRounds, openInByProject, parents, collapsedSessions, reports, childReporting, soundPacks, projectGroups, collapsedGroups
    }

    /// Tolerant decoding so state files written by older builds keep loading when fields are added.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        manualNames = try Self.sessionMap(c, .manualNames, legacy: { $0 })
        favorites = try c.decodeIfPresent(Set<SessionID>.self, forKey: .favorites) ?? []
        archived = try Self.sessionMap(c, .archived, legacy: { ISO8601DateFormatter().date(from: $0) })
        projectOrder = try c.decodeIfPresent([String].self, forKey: .projectOrder) ?? []
        projectsAddedAt = try c.decodeIfPresent([String: Date].self, forKey: .projectsAddedAt) ?? [:]
        lastModelByProject = try c.decodeIfPresent([String: String].self, forKey: .lastModelByProject) ?? [:]
        lastWorktreeByProject = try c.decodeIfPresent([String: Bool].self, forKey: .lastWorktreeByProject) ?? [:]
        worktreeBaseByProject = (try? c.decodeIfPresent([String: WorktreeBase].self, forKey: .worktreeBaseByProject)) ?? [:]
        selectedSessionId = try c.decodeIfPresent(SessionID.self, forKey: .selectedSessionId)
        windowFrame = try c.decodeIfPresent([Double].self, forKey: .windowFrame)
        mutedSessions = try c.decodeIfPresent(Set<SessionID>.self, forKey: .mutedSessions) ?? []
        ownedSessions = (try? c.decodeIfPresent([SessionID: OwnedSession].self, forKey: .ownedSessions)) ?? [:]
        removedProjects = try c.decodeIfPresent(Set<String>.self, forKey: .removedProjects) ?? []
        attachments = (try? c.decodeIfPresent([SessionID: [Attachment]].self, forKey: .attachments)) ?? [:]
        collapsedProjects = try c.decodeIfPresent(Set<String>.self, forKey: .collapsedProjects) ?? []
        // Tolerant like the rest: an automation whose cron no longer parses is dropped rather than
        // failing the whole state file and taking the sidebar with it.
        automations = ((try? c.decodeIfPresent([FailableAutomation].self, forKey: .automations)) ?? [])?.compactMap(\.value) ?? []
        taskSources = (try? c.decodeIfPresent([String: [WorkItemSource]].self, forKey: .taskSources)) ?? [:]
        workItemLinks = (try? c.decodeIfPresent([SessionID: [WorkItemRef]].self, forKey: .workItemLinks)) ?? [:]
        attachedPullRequests = (try? c.decodeIfPresent([SessionID: [PullRequestRef]].self, forKey: .attachedPullRequests)) ?? [:]
        runSelectionByProject = (try? c.decodeIfPresent([String: String].self, forKey: .runSelectionByProject)) ?? [:]
        runOptionsByProject = (try? c.decodeIfPresent([String: [String: [String: RunOptionValue]]].self, forKey: .runOptionsByProject)) ?? [:]
        openInByProject = (try? c.decodeIfPresent([String: String].self, forKey: .openInByProject)) ?? [:]
        trustedRunCommands = (try? c.decodeIfPresent(Set<String>.self, forKey: .trustedRunCommands)) ?? []
        runDeviceByProject = (try? c.decodeIfPresent([String: [String: String]].self, forKey: .runDeviceByProject)) ?? [:]
        watchedPullRequests = (try? c.decodeIfPresent(Set<String>.self, forKey: .watchedPullRequests)) ?? []
        grillRounds = (try? c.decodeIfPresent([SessionID: [GrillRound]].self, forKey: .grillRounds)) ?? [:]
        parents = (try? c.decodeIfPresent([SessionID: SessionParent].self, forKey: .parents)) ?? [:]
        collapsedSessions = (try? c.decodeIfPresent(Set<SessionID>.self, forKey: .collapsedSessions)) ?? []
        reports = (try? c.decodeIfPresent([SessionID: [SessionReport]].self, forKey: .reports)) ?? [:]
        childReporting = (try? c.decodeIfPresent([SessionID: ChildReporting].self, forKey: .childReporting)) ?? [:]
        soundPacks = (try? c.decodeIfPresent(SoundPackAssignments.self, forKey: .soundPacks)) ?? SoundPackAssignments()
        projectGroups = (try? c.decodeIfPresent([ProjectGroup].self, forKey: .projectGroups)) ?? []
        collapsedGroups = (try? c.decodeIfPresent(Set<UUID>.self, forKey: .collapsedGroups)) ?? []
        // ADR-156's `spawnedBy` (child → parent id) was written by `start_session` alone, so every entry is a spawn.
        if let legacy = (try? decoder.container(keyedBy: LegacyKeys.self)).flatMap({ try? $0.decodeIfPresent([SessionID: SessionID].self, forKey: .spawnedBy) }) {
            for (child, parent) in legacy where parents[child] == nil {
                parents[child] = SessionParent(id: parent, kind: .spawn, since: Date(timeIntervalSince1970: 0))
            }
        }
        if projectsAddedAt.isEmpty { migrateProjectRegistrations(from: decoder) }
    }

    /// Pre-ADR-077 builds derived sidebar membership from the live session list plus an
    /// `addedProjects` array that only the folder picker wrote, so a project vanished with its
    /// last session. Seed registrations from both: picked folders first (their real add dates are
    /// gone, so they keep only their relative order), then the first session Clinic owned in each.
    private mutating func migrateProjectRegistrations(from decoder: Decoder) {
        let legacy = (try? decoder.container(keyedBy: LegacyKeys.self))
            .flatMap { try? $0.decodeIfPresent([String].self, forKey: .addedProjects) } ?? []
        for (i, path) in legacy.enumerated() where !path.isEmpty {
            projectsAddedAt[path] = Date(timeIntervalSince1970: Double(i))
        }
        for owned in ownedSessions.values where !owned.projectPath.isEmpty {
            projectsAddedAt[owned.projectPath] = min(projectsAddedAt[owned.projectPath] ?? .distantFuture, owned.addedAt)
        }
    }

    private enum LegacyKeys: String, CodingKey { case addedProjects, spawnedBy }

    /// Decodes one automation, or nothing. Wrapping the element rather than the array is what keeps a
    /// single bad record from emptying the list.
    private struct FailableAutomation: Decodable {
        let value: Automation?
        init(from decoder: Decoder) throws { value = try? Automation(from: decoder) }
    }

    /// Decodes a `[SessionID: T]` written as a JSON object, or the flat `[key, value, key, value]` array that
    /// pre-CodingKeyRepresentable builds wrote (values were strings in both legacy cases).
    private static func sessionMap<T: Decodable>(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys, legacy: (String) -> T?) throws -> [SessionID: T] {
        if let map = try? c.decodeIfPresent([SessionID: T].self, forKey: key) { return map }
        guard let flat = try? c.decodeIfPresent([String].self, forKey: key) else { return [:] }
        var out: [SessionID: T] = [:]
        var i = 0
        while i + 1 < flat.count { if let v = legacy(flat[i + 1]) { out[SessionID(flat[i])] = v }; i += 2 }
        return out
    }
}

/// Atomic, debounced JSON persistence.
public actor StateStore {
    private let url: URL
    private var pendingWrite: Task<Void, Never>?
    private var current: ClinicState
    private let debounce: Duration
    /// State as loaded from disk at init; lets callers seed synchronously before any actor hop.
    public nonisolated let initialState: ClinicState

    public init(url: URL, debounce: Duration = .milliseconds(500)) {
        self.url = url
        self.debounce = debounce
        let loaded = (try? Self.load(from: url)) ?? ClinicState()
        self.current = loaded
        self.initialState = loaded
    }

    public static func defaultURL(appSupport: URL = ClinicPaths.appSupport) -> URL {
        appSupport.appendingPathComponent(ClinicPaths.directoryName, isDirectory: true).appendingPathComponent("state.json")
    }

    public var state: ClinicState { current }

    public func update(_ mutate: (inout ClinicState) -> Void) {
        mutate(&current)
        schedule()
    }

    public func flush() async {
        pendingWrite?.cancel()
        pendingWrite = nil
        try? Self.write(current, to: url)
    }

    private func schedule() {
        pendingWrite?.cancel()
        pendingWrite = Task { [debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            await self.flushNow()
        }
    }

    private func flushNow() { try? Self.write(current, to: url) }

    static func load(from url: URL) throws -> ClinicState {
        let data = try Data(contentsOf: url)
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try d.decode(ClinicState.self, from: data)
    }

    static func write(_ state: ClinicState, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try e.encode(state).write(to: url, options: .atomic)
    }
}
