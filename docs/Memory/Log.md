# Session log

## 2026-09-07 — Project kickoff
Vault created at `~/SoftwareProjects/vaults/clinic`, layout mirrors the Ditto vault (Home, Design Tree, Decisions/ADRs, Architecture, Research, Log, Backlog). Project dir `~/SoftwareProjects/main/clinic` is empty. Research dispatched on Collins and libghostty. Grilling session started.

## 2026-09-07 — Grilling session, round 1
Research filed: [[Collins]] (GTK4/Python, ~37k lines, GPL-3, PTY + screen-scraping state detection, huge feature surface) and [[libghostty]] (internal `ghostty.h` API is what all Swift embedders use; libghostty-vt is the official alpha layer; no Swift package shipped yet).
Settled: audience (ADR-001), Collins as M1 spec (ADR-002), hybrid CLI+hooks+JSONL integration (ADR-003), agent scope (ADR-004), SwiftUI+AppKit (ADR-005), macOS 15 / Swift 6 strict (ADR-006), XcodeGen (ADR-007), libghostty internal API via pinned submodule (ADR-008), user's Ghostty config + overrides (ADR-009), Developer ID + cask (ADR-010), repo/name/MIT (ADR-011), Ditto process (ADR-012).
Facts found for round 2: `claude --settings <file-or-json>` injects hooks per launch; `--session-id <uuid>` lets Clinic pre-assign ids; `-n/--name` sets a display name; libghostty main emits `PROGRESS_REPORT`, `RING_BELL`, `PWD`, `COMMAND_FINISHED` actions and surfaces accept `command`, `working_directory`, `env_vars`, `initial_input`, `wait_after_command`. Installed Ghostty is 1.3.1 (Zig 0.15.2).
Next: milestone 1 slice, state detection mechanism, launch shape, session identity, ~/.claude write policy, surface lifetime model, module structure, persistence, testing/CI, milestones/versioning, libghostty pin target.

## 2026-09-07 — Grilling session, round 2
Research filed: [[Claude Code Hooks and Transcripts]] (32 hook events, 12 notification types, handler types, flags). Verified locally: `--settings` hooks merge with existing hooks; `--session-id` creates a new session with a chosen UUID.
Settled: M1 slice (ADR-013), pin v1.3.1 (ADR-014), hook transport (ADR-015), launch shape (ADR-016), session identity (ADR-017), read-only `~/.claude` (ADR-018), window/surface lifetime (ADR-019), module structure (ADR-020), persistence (ADR-021), testing/CI (ADR-022), zero deps (ADR-023), versioning (ADR-024), vocabulary (ADR-025).
Next: state machine + hook set, outside sessions, discovery, grouping, naming, config overrides + shell integration, action callbacks, new-session flow, notifications, shortcuts, close/quit, exited sessions, preferences, logging, build order.

## 2026-09-07 — Grilling session, round 3
Settled: state machine (ADR-026), hook set (ADR-027), outside sessions (ADR-028), discovery (ADR-029), grouping (ADR-030), naming (ADR-031), new-session flow (ADR-032), notifications (ADR-033), config overrides + shell integration (ADR-034), action scope (ADR-035), shortcuts (ADR-036), close/quit/exited (ADR-037), prefs/diagnostics (ADR-038), build order (ADR-039).
Next (round 4, small): sidebar ordering/visuals, one-tab-per-session, launch restoration, concurrency model, fixture strategy.

## 2026-09-07 — Grilling session, round 4 (final)
Settled: sidebar ordering/visuals (ADR-040), one tab per session (ADR-041), launch restoration (ADR-042), concurrency model (ADR-043), fixture strategy (ADR-044). Design tree frontier empty; 44 ADRs. Backlog seeded by milestone. Awaiting user confirmation of shared understanding before any implementation.

## 2026-09-07 — Implementation, milestone 1 (steps 1–5 first pass)
Repo bootstrapped at `~/SoftwareProjects/main/clinic`, public at https://github.com/r0adkll/clinic. See [[Repo Layout]], [[Hook Protocol]], [[Terminal Integration]].
- Step 1: XcodeGen spec, ghostty submodule v1.3.1, `scripts/build-ghostty.sh` (needed `brew install zig@0.15 gettext` and `xcodebuild -downloadComponent MetalToolchain`), CI workflow. Build script bug found and fixed: v1.3.1 emits the xcframework at `vendor/ghostty/macos/GhosttyKit.xcframework`, not `zig-out/frameworks/`.
- Step 2: GhosttyBridge written by a subagent against Ghostty's own Swift sources; 4 XCTests including a real headless surface lifecycle. Deviations from the ADR-034 plan: libghostty has no unbind-by-action, so the bridge resolves each action's trigger with `ghostty_config_trigger` and writes `keybind = <trigger>=unbind` in rounds. Linker needs `c++` + AppKit, Carbon, CoreFoundation, CoreGraphics, CoreText, CoreVideo, IOSurface, Metal, QuartzCore, UniformTypeIdentifiers. v1.3.1 quirks: explicit `command` forces wait-after-command; the Swift view must not set `wantsLayer` (Zig installs an IOSurfaceLayer); `wakeup` arrives off-main, everything else on main; no C API for foreground pid/tty (bridge uses sysctl).
- Step 3: ClinicCore — models, TranscriptReader (head 256 KB / tail 64 KB, tolerant), SessionStateMachine, ClaudeLaunch + HookSettings, StateStore, SessionScanner, DirectoryWatcher. 24 Swift Testing tests with a synthetic fixture builder.
- Step 4: HookServer (POSIX Unix socket + DispatchSource), `clinic-hook` helper (always exits 0, trace-file fallback), verified with real `claude -p` runs: hooks passed via `--settings` merge with existing hooks; `--session-id` creates a new session with a chosen UUID.
- Step 5: TabStore, SessionStore, HookService (+ hidden `ClinicHookTrace` default), NotificationService, sidebar, new-session sheet, exited overlay, ⌘N/⌘T/⌘W/⌘⇧[]/⌘1–9. Hidden smoke keys `ClinicOpenShellOnLaunch`, `ClinicNewSessionOnLaunch <path>`.
Verified on screen: shell renders in-window with the user's Ghostty config; a session started from Clinic with a pre-assigned id received its SessionStart hook and showed the idle glyph; title follows pwd. Fixed on the way: helper must be copied to `Contents/MacOS` (XcodeGen `copy.destination: executables`); pending rows were dropped on rescan; Clinic launched from inside a Claude session inherited `CLAUDE_CODE_CHILD_SESSION` (now scrubbed at launch).
Not yet verified by hand: working/waiting transitions and notifications during a real conversation; close/quit prompts; Resume after exit. Synthetic hooks drove working → waitingForPermission → idle correctly (glyphs confirmed). CI: run 1 failed only because the skeleton commit had no app sources; runs 2 and 3 green on macos-15 (xcframework built on the runner, ~6–8 min uncached).

## 2026-09-07 — Milestone 1 rough edges, batch 1
User confirmed the first build works. Fixed: launch commands are typed at the prompt via `GhosttySurfaceView.sendLine` (text + synthesized Return, keycode 36) on the first `pwd` action or a 700 ms fallback — `ghostty_surface_text` alone does not submit a newline, and `initial_input` wrote before the shell was ready; `GHOSTTY_RESOURCES_DIR` now points at `/Applications/Ghostty.app/Contents/Resources/ghostty` when present (ADR-034), which fixed both fish shell integration and the user's `theme = Dracula` lookup; sidebar selection keyed by session/tab id; one retry + alert on `ghostty_surface_new` failure (one OutOfMemory seen once, 0/5 on a repeat loop); `make test` runs both package suites.
Diagnostics gotcha: on this machine `log` is shadowed in fish — use `/usr/bin/log show --info --predicate 'subsystem == "com.r0adkll.clinic"'`. libghostty logs under subsystem `com.mitchellh.ghostty`. Notification permission is granted (`auth granted=true`).
Verified on screen: `❯ claude --session-id …` appears at the prompt, Claude Code banner renders, SessionStart hook received, row selected. Still to verify by hand: working/finished notifications in a real conversation, close/quit sheets, Resume after exit.

## 2026-09-07 — Ghost rows after closing an unused session
User report: a closed session stayed in the sidebar. Sessions with a transcript are meant to stay (resumable; ADR-013). The bug was placeholder rows (ADR-017) for sessions closed before the first prompt, which never get a transcript and so were never reconciled. Fixed: `SessionStore.removePending` on tab close when the transcript file does not exist.

## 2026-09-07 — Milestone 2, batch 1
Rename, favorite, archive + undo + show-archived, sidebar search, ⌘K quick switcher (ADR-045). New "Session" menu. Lesson: adding a Swift file requires `xcodegen generate` (Makefile `build` does it; a bare `xcodebuild` does not).

## 2026-09-07 — Milestone 2, batch 2
Tab footer: model (launch alias, then transcript `message.model`, shortened e.g. "Opus 5"), git branch (`GitInfo.branch` = `symbolic-ref --short HEAD` then `rev-parse --abbrev-ref`; the former is needed before the first commit), cwd (click to copy), foreground pid. Refreshed on `pwd` actions and SessionStart/Stop/PostModelSwitch/CwdChanged/WorktreeCreate hooks. Verified on screen.

## 2026-09-07 — Milestone 2, batch 3
Preferences window (⌘,): reopen last session on launch (waits for `SessionStore.initialScan`), default model, notification sound, hook trace toggle, Reveal in Finder, copy log command. Keys in `Prefs`. Not relaunched for a screenshot because the user had the app open; build green.

## 2026-09-07 — Milestone 2, batch 4
Notification history (`NotificationStore`, bell in toolbar, ⌘⇧B, 200 entries), per-session mute (`ClinicState.mutedSessions`), StopFailure → error entry. Found and fixed a persistence bug: `[SessionID: T]` encoded as a flat array because `SessionID` was not `CodingKeyRepresentable`; now encodes as an object, with a legacy-array fallback in `ClinicState.init(from:)` (tests cover both). The state file on disk only had empty arrays, so nothing was lost.

## 2026-09-07 — Milestone 2, batch 5
⌘J terminal panel (ADR-046): one shell under the agent surface per tab, `VSplitView`, lazily created, freed with the tab; delegate lookups now match either surface.
Verified on screen. Remaining milestone 2: multiple windows, rebindable shortcuts, opt-in global hook (user decision, revisits ADR-018), signing/Sparkle (waits on Developer ID).

## 2026-09-07 — User feedback round: scope and polish
User: no global hook (ADR-047); Apple developer account added to Xcode (no Developer ID certificate on the machine yet; signing scaffold added: `Local.xcconfig`, `scripts/release.sh`, `make release`); sidebar too cluttered from auto-discovery → Clinic-owned sessions only with import via ⌘K (ADR-048); project icons/decoration/actions (ADR-050); visible tab bar (ADR-049); usage panel wanted (ADR-051, next).
Facts: Claude Code on macOS keeps the OAuth token in the Keychain (`Claude Code-credentials`), not `~/.claude/.credentials.json`; the usage endpoint is `GET https://api.anthropic.com/api/oauth/usage` with `anthropic-beta: oauth-2025-04-20`, response `limits[] {kind, percent, severity, resets_at, scope.model.display_name}` plus `extra_usage`/`spend` (from Collins `usage.py`).
Implemented ADR-047/048/049/050 in one batch (build green, 29 tests).

## 2026-09-07 — Usage panel and a state race
ADR-051 implemented: `UsageService` reads the Keychain item `Claude Code-credentials` (generic password) via `SecItemCopyMatching`, falls back to `~/.claude/.credentials.json`, fetches `/api/oauth/usage` every 5 min, renders bars (session / weekly all / weekly scoped) + extra-usage credits + reset countdowns; preference to hide. Parsing tolerant, tested (32 core tests).
Bug fixed: `SessionStore.start()` re-read state from the actor after `registerPending` had already registered a new owned session, so the first launch showed "No sessions yet". State now seeds synchronously from `StateStore.initialState`.
First Keychain read from Clinic prompts the user; "Always Allow" expected.
Verified on screen: project header (monogram, count, ⋯ menu), owned session row, tab bar, footer, usage panel prompting for Keychain access. Caveat: ad-hoc signed dev builds get a fresh code identity every rebuild, so the Keychain "Always Allow" does not stick until builds are Developer ID signed; the usage panel can be hidden in Preferences meanwhile.
Signing still needs, from the user: a "Developer ID Application" certificate (Xcode → Settings → Accounts → Manage Certificates → +), the Team ID in `Local.xcconfig`, and `xcrun notarytool store-credentials clinic-notary`.

## 2026-09-07 — Roadmap re-evaluation against Collins
User asked to re-check planned features against https://episode6.github.io/collins/guide/features with project/session management as top priority. Wrote [[Collins Feature Gap]] (full table) and re-cut the Backlog: milestone 3 is now session & project management parity (8 batches), git/PR/composer/editor move to milestone 4+. Awaiting user confirmation of the order.
User chose: milestone 3 = the Collins pages (git → PR → composer → attachments → MCP tools → editor → replay/details → background agents → polish), milestone 4 = management parity. Starting with the git page.

## 2026-09-07 — Milestone 3, batch 1: git page
ADR-052 implemented. Core git layer written by a subagent (GitRepository actor, UnifiedDiff parser + hunk/line patch reconstruction verified against real `git apply`, FSEventsWatcher; 11 tests). UI: GitPage right column per tab (⌘⇧G, footer), DiffView reusable component, GitPageModel. Verified on screen against the repo's own uncommitted changes: status lists, hunk Stage/Discard, commit box, commit history. Found on the way: the usage panel's synchronous Keychain read on the main thread froze the UI while the prompt was up — now off-main. Smoke keys: `-ClinicShellDirectory <path>`, `-ClinicOpenGitPageOnLaunch YES`, `-ClinicShowUsage NO` (avoids the Keychain prompt on dev builds).

## 2026-09-07 — Milestone 3, batch 2: pull request page
ADR-053 implemented. Core by subagent: `PullRequestRef` (pr-link records + prompt URLs), `PullRequest.parse` over `gh pr view --json`, `PullRequestMark` (checks failing > conflicts > changes requested > unanswered comments (bots ignored) > pending > approved), `GitHubService`; `ProcessEnvironment.withToolPaths()` prepends Homebrew to PATH for all subprocesses. gh quirks recorded in the subagent report: merged PRs still report CONFLICTING/DIRTY; rollup mixes CheckRun and StatusContext; reviews use `submittedAt`. UI: PRStore, PRPage (overview/checks/timeline/files), chips, sidebar mark, ⌘⇧P, merge-method pref. Verified on screen with Campfire #1054 (merged). Smoke keys: `-ClinicOpenSessionOnLaunch <id>`, `-ClinicOpenPRPageOnLaunch YES`.
Layout lesson: `HSplitView` with minWidth/idealWidth children overflowed the window (and `layoutPriority` made it worse). Replaced with `RightSplit` (GeometryReader + drag divider, right width clamped to `[320, total − 360]`, persisted in `ClinicRightPaneWidth`). Verified: PR page fits at a 1300 px window.
User feedback: right-column divider hard to grab (1 px line; hit area swallowed by the terminal NSView) → 8 px divider column with a grip; icons too small/ambiguous → footer toggles are labeled (Panel / <branch> / PR #n), state glyphs 10 px with tooltips, project icons 22 px, toolbar "New Session" uses `square.and.pencil`.

## 2026-09-07 — Milestone 3, batch 3: composer, new-chat screen, drafts
ADR-054 implemented. Key fact: libghostty's `text:` binding action writes raw bytes to the pty with escape parsing, so `sendPaste` wraps text in `ESC[200~ … ESC[201~` (bracketed paste) and `pressEnter` submits; verified by a bridge test piping into `cat`. `ClaudeLaunch` gained `prompt` (positional) and `--effort`. ⌘N → new-chat screen (project header, editor, worktree/model/effort, Send / Empty Session), ⌘⇧N → folder picker first. Drafts: `ClinicState.newChatDrafts` shown as pencil rows; `sessionDrafts` restore composer text per session. ⌘. composer docked under the terminal, Send gated on `idle`. Both screens verified on screen (smoke keys `-ClinicNewChatOnLaunch <path>`, `-ClinicOpenComposerOnLaunch YES`). Not yet verified by hand: an actual Send from the composer into a live Claude prompt.

## 2026-09-07 — Composer removed (ADR-055)
User: the embedded terminal is the prompt; the composer and new-chat screen are redundant. Removed both plus drafts; the New Session sheet launches directly again and gained an effort picker. Bridge `sendPaste` and `ClaudeLaunch.prompt` kept for tools/PR page.

## 2026-09-07 — Milestone 3, batch 4: session MCP tools + attachments
ADR-056 implemented. `clinic-hook mcp <sock> <session-id>` is the stdio MCP server (session identity travels in the per-session `--mcp-config` file, no process-tree tricks). Clinic's `MCPServer` answers `tools/list`/`tools/call` on the main actor. Tools: set_session_title, notify_user, show_image (→ attachments panel, ⌘⇧I), read_terminal (`GhosttySurfaceView.visibleText` = `ghostty_surface_read_text` over a viewport selection), run_in_terminal (shell panel; off by default), attach_pr, start_session. Per-tool switches in Preferences → Session tools.
Verified: the CLI's own MCP client called tools/list ~0.8 s after launch; a hand-driven shim conversation set the sidebar title and read the screen. Bug found: the shim exited on stdin EOF before worker threads replied — now waits on a DispatchGroup.
Deferred: show_diff/annotate_diff/highlight_diff (need diff marks), open_in_editor (needs the editor), transcript-image scanning for attachments.
User: right-column resize jittery. Cause: custom split wrote `@AppStorage` on every drag event and relaid out both panes per event. Replaced with `NSSplitView` (`RightSplit` is now an `NSViewRepresentable` hosting the two SwiftUI trees in `NSHostingView`s; environment objects re-injected; min widths via delegate; `autosaveName = "ClinicRightPane"`). Team ID placed in gitignored `Local.xcconfig` (see `Local.xcconfig.example`); the user's `notarytool store-credentials` attempt failed with 401 (app-specific password).

## 2026-09-07 — What a macOS port of Collins would actually cost
User asked, as an aside from Clinic work, how much lift it would take to make Collins itself run on macOS. Investigated against a shallow clone in the session scratchpad (dependency/platform surface only — no implementation copied into Clinic; [[ADR-002 Collins as the Milestone 1 Spec]] permits study).
Findings: the dependency wall upstream cites is gone — Homebrew's `vte3` bottle for arm64 ships `Vte-3.91.typelib` + `libvte-2.91-gtk4.dylib` (formula builds `-Dgtk4=true`), and gtk4/libadwaita/gtksourceview5/pygobject3/gstreamer all have arm64 bottles (64-formula closure). Whether VTE renders and takes input on the GTK4 quartz backend is untested and is the one blocking unknown; the bottle ships a `vte-2.91-gtk4` demo binary that answers it in half a day.
Real Linux couplings are small and contained: `statusicon.py` + `traymodel.py` (1436 lines of hand-rolled StatusNotifierItem over D-Bus — no macOS equivalent, and close-to-hide/badge/unread hang off it), `proctree.py` (188 lines, `/proc`, ~13 call sites in terminal.py/app.py), `SO_PEERCRED` in `mcpserver.py` (→ `LOCAL_PEERPID`), `desktopentry.py`/`openwith.py` (.desktop, xdg-terminals), screen-lock detection over D-Bus, `Gtk.Application.inhibit` for Caffeine. XDG paths degrade harmlessly. Probed `g_file_trash` on this Mac via ctypes: it succeeds but writes the *freedesktop* trash (`~/.local/share/Trash`), not the Finder one — "move to trash" would silently hide transcripts from Finder.
The real cost is the tail: no native menu bar under GTK4 quartz, CSD window controls, ~40 Ctrl-based default bindings, an untested-by-anyone GTK4+VTE+quartz stack (the code already carries Wayland/X11 segfault workarounds), and a `.app` bundle with 64 dylibs + typelibs to codesign and notarize. Estimate given: half a day to spike, 1–2 weeks to "runs degraded on my Mac", +3–6 weeks to bundled/signed/Mac-idiomatic, then permanent ownership of a second platform in a 82k-line app whose CI is ubuntu+xvfb only.
No Clinic code changed.

## 2026-09-07 — VTE-on-quartz spike: it works
Ran the spike rather than guessing. Installed `vte3 pygobject3 adwaita-icon-theme` via Homebrew (GTK 4.22.4, VTE 0.84.1, arm64 bottles) and drove a `Vte.Terminal` from PyGObject on this Mac.
Result: `GdkMacosDisplay` + GSK `GLRenderer`; `spawn_async` opened a real pty (`/bin/sh`); the emulator parsed its output back through `get_text_range_format`; the widget rendered to PNG with correct glyphs, bold-green SGR and reverse video; `grab_focus()` succeeded. **OSC 9;4 progress termprops work on macOS** — feeding `\033]9;4;1;42` made `vte.progress.value` read back 42, so Collins' most-trusted busy signal survives the port. OSC 7 works too (`get_current_directory_uri()` → `file://localhost/private/tmp`), which is the better replacement for the `/proc` cwd read anyway.
The other two unknowns also resolved green: `proc_pidinfo(PROC_PIDVNODEPATHINFO)` reads a same-uid child's cwd with no root and no entitlement (so `proctree.py` ports cleanly), and `LOCAL_PEERPID` + `getpeereid` replace `SO_PEERCRED` for the MCP shim's identity check. One real behavioural difference: `LOCAL_PEERPID` returns ENOTCONN once the peer exits, where Linux's `SO_PEERCRED` keeps answering — it must be read at accept time.
Untestable without a human: real keystrokes through quartz GDK (GTK4 removed synthetic event injection).
Revised estimate: the dependency and syscall risk is gone; what's left is the tail — tray/StatusNotifierItem, Cmd bindings, no native menu bar, CSD window controls, Finder-vs-freedesktop trash, and a signed/notarized `.app` bundle. Relevance to Clinic: none of it changes the ADR-002 plan, but it confirms the two mechanisms Clinic replaced with hooks (`/proc` walking, `SO_PEERCRED`) were portable after all — the reason to prefer Clinic's design is robustness, not platform.

## 2026-09-07 — Milestone 3, batch 5: editor panel
User: editor wanted for quick checks with syntax highlighting; editing a bonus. Mid-batch the user allowed third-party packages → ADR-058 supersedes ADR-023; ADR-057 switched from a home-grown tokenizer to CodeEditApp/CodeEditSourceEditor 0.15.2 (tree-sitter). The subagent writing the core pieces hit the session usage limit; FuzzyMatcher, FileIndex (git ls-files with a walk fallback), `SessionSummary.recentFiles` (Write/Edit/MultiEdit/NotebookEdit tool_use paths) and tests written by hand (76 core tests).
Two bugs found by launching: (1) the main window collapsed to its title bar when the editor pane appeared — nested `NSHostingView`s in `RightSplit` were pushing SwiftUI size constraints to the window; fixed with `sizingOptions = []` on both hosts. (2) SIGABRT with no stderr, found via `/usr/bin/log … HIExceptions`: CodeEdit's `MinimapView.setTheme` raised `NSInvalidArgumentException` on macOS dynamic colours; `EditorThemes` now resolves every colour to sRGB under the current appearance. Build passes `-skipPackagePluginValidation -skipMacroValidation` (SwiftLint plugin). Package pinned with `exactVersion`.
Smoke keys: `-ClinicOpenEditorOnLaunch YES -ClinicOpenFileOnLaunch <abs path>`.
Third bug: the file tree stayed empty because `.task` hung off a `ForEach` with zero rows; replaced with a prebuilt `FileTreeNode` tree rendered by `OutlineGroup`. Verified on screen: tree, Swift highlighting, header with Save/Revert.

## 2026-09-07 — Collins forked; upstream is already porting to macOS
User asked to fork Collins and hand the macOS port to a separate session. Forked to `r0adkll/collins`, cloned to `~/SoftwareProjects/main/collins` (origin = fork, upstream = episode6).
**Discovery that changes the picture: episode6 started the macOS port on 2026-09-05.** Branch `upstream/macos-spike-pr0`, closed spike PR #497, a private spec at `~/specs/collins/macos-homebrew-port.md` on the maintainer's machine with a numbered plan (PR 0 spike → PR 2 AF_UNIX socket paths → PR 3 trash shim → PR 4 real macOS CI), and a `macos-15` CI workflow. **Collins already launches on macOS 15** — sidebar, header bar, usage row, no traceback, with proctree both live and stubbed.
Their spike answers the question I couldn't: typed input echoes in VTE on quartz. It also surfaces one I had missed and which matters most — **kqueue directory monitors do not fire on appends to existing files**, and Collins' sidebar watches `~/.claude/projects/` for exactly that, so live updates are the architectural risk, not the terminal. Also: `Gio.AppInfo.get_all()` returns 0 on macOS (footer apps/open-with is a "never"), GLib has no launchd D-Bus lookup (`gdbusaddress.c` TODO #694472) so `Gio.Application` uniqueness is lost without an explicit `DBUS_SESSION_BUS_ADDRESS`, and pytest is 2996 passed / 40 failed (35 of them `AF_UNIX path too long` under macOS temp dirs).
One correction worth sending upstream: their spike concludes brew's glib is "built without Cocoa … by the same token no Cocoa notification backend". On this machine `otool -L libgio` shows Foundation/CoreFoundation/AppKit/CoreServices linked and `nm` exports `g_osx_app_info_*`, with `GCocoaNotificationBackend` in the binary — so the trash behaviour is explained by their *other* finding (the `HAVE_COCOA` trash branch is GLib main #1161, not 2.88.3), and desktop notifications may be closer to free than their spec assumes.
User chose: get it running locally first, no PRs, and spawn a separate interactive session for it. Wrote `macos-port/NOTES.md` (research + port map) and `macos-port/BRIEF.md` (task, safety rules: `~/.claude` read-only, sandboxed XDG dirs, no trash/archive/worktree actions, no push) into the fork, with the VTE/peer-pid probe scripts and the render PNG. Installed the rest of the runtime stack via brew; all 12 gi namespaces import under `python@3.14`. Launched the porting session in a new Ghostty window (`open -na Ghostty … -e fish -l -c claude …`).
Clinic itself unchanged. Clean-room boundary noted in both handoff docs: porting work stays in the collins repo, never moves code into clinic.

## 2026-09-07 — Milestone 3, batch 6: replay and session details
ADR-059 implemented. `TranscriptTurns` (full read, ≤50 MB, off-main) → turns + stats. Replay is a tab (`Tab.Kind.replay`) with a dormant `/usr/bin/true` surface so `Tab` stays uniform; bubbles, Step/Play/Show all. Details sheet (⌘I / context menu) verified on Campfire session: 662 turns, 270 tool calls, 115M cache-read tokens, $84.53, 10h 11m. Smoke keys: `-ClinicReplayOnLaunch YES`, `-ClinicDetailsOnLaunch YES` with `-ClinicOpenSessionOnLaunch <id>`.
Remaining in milestone 3: MCP servers browser (small), background agents, polish.

## 2026-09-07 — Milestone 3, batch 7: MCP servers browser
ADR-060 implemented: `MCPServersConfig` reads `~/.claude.json` (global + `projects[path].mcpServers`, enabled/disabled lists) and project `.mcp.json`; sheet on ⌘⇧M. Verified on real config (2 global, Campfire project 2 + 1 from .mcp.json). Real args contained a bearer token → `MCPServerEntry.redact` masks bearer tokens, `key=value` secrets and `sk-…` keys in the display.

## 2026-09-07 — Milestone 3, batch 8: background agents
ADR-061 implemented. CLI facts differ from docs: `claude agents --json` reports `kind: "background"` (not `background_agent`) and a waiting detached session as `state: "blocked"` (not `needs_input`); both accepted. First poll must wait for the sidebar's initial scan or nothing can be adopted. Verified via state file that a real `claude --bg` test session (id de9b277b, blocked on a `sleep 90` permission) was adopted; screen capture unavailable (display asleep) so the sidebar glyph, Attach/Stop/Logs/Remove menu and the close sheet's Background button are unverified on screen. The test agent was left running for the user to exercise them.
Milestone 3 remaining: polish (select mode, rebindable shortcuts, multiple windows, caffeine) — then milestone 4 management parity.
Verified on screen after the display woke: the detached `clinic-bg-test` session appeared under its project; clicking it attached (full conversation visible in the tab). Limitation found: `claude attach <id>` takes no `--settings`, so attached tabs receive no hooks; they now show a moon glyph ("attached, state not reported") and count as running for the close confirmation.

## 2026-09-07 — Milestone 4, batch 1: project groups
ADR-062 implemented and verified on screen (window capture by id works even when the user is on another Space: `screencapture -l <wid>`). Manual order via `projectOrder`, folds via `collapsedProjects`, sort via `ClinicSessionSort`, folder paths via `ClinicShowFolderPaths`.

## 2026-09-07 — Milestone 4, batch 2: session lifecycle controls
ADR-063 implemented. Verified by hook trace: Stop → SessionStart then SessionEnd; Fork → SessionStart(source: fork) under a new id, tab rebound, new id owned. Found on the way: `ownedSessions` accumulated placeholder ids from sessions killed before their first prompt (app quit before `removePending`), which hid the clinic project entirely; stale ids are now dropped on scan. Scratch folders prompt for trust on fork/resume (expected, ADR-018). Smoke keys: `-ClinicStopAfterLaunch <s>`, `-ClinicForkOnLaunch <id>`.
Not verified on screen: Open in Ghostty, Open In…, Export as Markdown (all straightforward NSWorkspace/save-panel calls).

## 2026-09-07 — Milestone 4, batch 3: model and effort switching
ADR-064 implemented and verified: `/model sonnet` typed from the footer path, CLI confirmed, chip updated. `PostModelSwitch` payload has no model field. Smoke key `-ClinicSwitchModelAfterLaunch <alias>`.

## 2026-09-07 — Milestone 4, batch 4: repo upkeep
ADR-065 implemented; core worktree ops tested against a real temp repo (list/remove/add/prune, checkout refused while a worktree holds the branch). UI actions (Git Pull, Checkout default, Archive Project, worktree trash/undo) not exercised on screen.

## 2026-09-07 — Milestone 4, batch 5: attention
ADR-066 implemented; card verified on screen (session finished while a shell tab was selected → card with project icon, row unread dot, bell badge). Update check unverified (no releases exist yet). Smoke key `-ClinicSelectTabAfterLaunch <index>`.

## 2026-09-07 — Milestone 4, batch 6: menu bar status item
ADR-067 implemented. The item is created and updates (log: `bell.badge.fill unread=1`, frame x=970 w=50 in the menu bar), but on this MacBook the menu bar is full and new items land under the notch, where macOS hides them. It will show once an item is removed or on an external display. Not a code defect.

## 2026-09-07 — Milestone 4, batch 7: Chats
ADR-068 implemented and verified: pinned Chats project with bubble icon; chat runs in `~/Library/Application Support/Clinic/Chats` (trust prompt once). Smoke key `-ClinicNewChatOnLaunch YES`.

## 2026-09-07 — Milestone 4, batch 8: Keep Running and quit behaviour
ADR-069 implemented; the quit sheet (Quit / Background All / Hide Window / Cancel) verified on screen via an AppleScript quit request. Milestone 4 complete.
Remaining before 0.1.0: hand checks, Developer ID certificate + notarization, Sparkle. Milestone 3 polish group (select mode, rebindable shortcuts, multiple windows, caffeine) still open.

## 2026-09-07 — Usage panel consent (ADR-070)
User: never prompt for credentials by default. Panel now starts disconnected with Connect (also in the collapsed header) and Preferences has Connect/Disconnect; verified by log that launch performs no Keychain read and no fetch. Dev-build Keychain prompt annoyance is gone.

## 2026-09-07 — Bug: terminal vanished when closing the git/PR page
User report (reopening the page brought it back). Diagnosed with lifecycle logging: SwiftUI created a transient `SurfaceContainer` inside the dying `RightSplit` hosting view during teardown; it stole the surface (single-owner guard did not help because the thief was created last) and was torn down with the surface inside → surface orphaned; reopening created a fresh container that re-adopted it. Fix: surfaces are never re-parented by SwiftUI any more — `Tab.contentView` is a persistent `TabContentView` (`NSSplitView` tree) and `TabContentRepresentable` only syncs panel/page. `RightSplit` and `SurfaceContainer` deleted. Verified: close page → terminal stays; panel + page together lay out correctly.

## 2026-09-07 — New-session screen (ADR-071)
User: starting a session should be a screen in the content area (prompt, model, effort, worktree/branch), not a sheet; the docked composer stays out. Restored and extended the earlier screen: `NewSessionScreen` + `NewSessionDraft` (in-memory per project), `ClaudeLaunch.worktreeName` → `-w <name>`. Verified on screen. Smoke key `-ClinicNewSessionScreenOnLaunch <path>`.
Release: Developer ID certificate and `clinic-notary` profile present; first archive failed linking x86_64 (native xcframework) → `ARCHS = arm64`; archive + Developer ID export succeeded; notarization submitted.

## 2026-09-08 — First-prompt bug and first notarized build
User hit `Error: Invalid MCP configuration: MCP config file not found: …/clinic/Where are we at…`: the CLI's `--mcp-config <configs...>` is variadic and swallowed the positional prompt. `ClaudeLaunch.arguments` now emits the prompt first (tests updated, 86 green).
Release: `make release` produced `build/release/Clinic-0.1.0.zip` — archive + Developer ID export succeeded, notarization **Accepted** (id 17e12dac…), stapled, `spctl` says "Notarized Developer ID". Apple Silicon only (ADR-010 note). Not yet tagged.

## 2026-09-08 — Milestone 3 polish group: windows, shortcuts, select mode, caffeine
ADR-072 (multiple windows), ADR-073 (rebindable shortcuts), ADR-074 (sidebar multi-select), ADR-075 (caffeine) implemented in one batch; 90 core tests green (4 new for KeyChord).
Design: one `TabStore`, `Tab.windowId` + per-window `WindowState` (selection, draft, select mode); `tabs.selectedTab`/`editingDraft` forward to the active (last key) window. The content area is now one AppKit `TerminalStackView` per window that adds/hides each tab's persistent `TabContentView` and removes only its own subviews, so moving a tab between windows is a plain re-parent (`TabContentRepresentable` deleted). Closing a non-last window re-homes its tabs. `KeyChord`/`ShortcutOverrides` in ClinicCore (grammar `cmd+shift+n`), `ShortcutAction` + `KeyBindings` store + AppKit recorder in the app; every menu chord reads the store. Multi-select: `List(selection: Set<SidebarItem>)`, plain click still opens, ⌘/⇧-click or select mode builds the bulk set; `contextMenu(forSelectionType:)` serves the single/bulk menus. Caffeine: `ProcessInfo.beginActivity(.idleSystemSleepDisabled)`.
Bug found and fixed on the way: with `WindowGroup(id: "main", for: UUID.self)` the app launched with **no window at all** whenever AppKit saved state from the old scene shape existed (`restoreWindowWithIdentifier` accepted, then nothing presented); `.restorationBehavior(.disabled)` and `.defaultLaunchBehavior(.presented)` did not help. Bisected with concurrent flagged instances; fix: `applicationWillFinishLaunching` sets `ApplePersistenceIgnoreState`, windows are `isRestorable = false`, the primary window keeps its frame via `setFrameAutosaveName("ClinicMainWindow")` (ADR-042 unchanged in effect).
Testing lesson (costly): a second Clinic instance unlinks and rebinds the *live* instance's `hook.sock`/`mcp.sock` — the hosting Clinic of this session lost hooks/MCP until relaunch. Added `CLINIC_APP_SUPPORT` (all App Support lookups go through `ClinicPaths`); smoke instances now run with `open -n -g --env CLINIC_APP_SUPPORT=~/Library/Caches/clinic-smoke -a build/…/Clinic.app --args …` (a short path: unix sockets cap at 103 bytes; windows launched via `nohup` from the tool sandbox never reach the window server). `screencapture -l <wid>` needs the sandbox off; window ids from a tiny CGWindowList lister.
Verified on screen: move tab to new window (cascaded +28 px, live terminal), close secondary → tab re-homes, select mode checkboxes + action bar, Shortcuts preferences tab, `pmset -g assertions` shows the caffeine assertion. Not verified by hand: the recorder's conflict message, Move to Window ▸ submenu, bulk archive.
Smoke keys: `-ClinicMoveToNewWindowAfterLaunch <s>`, `-ClinicCloseSecondaryAfterLaunch <s>`, `-ClinicSelectModeOnLaunch YES`, `-ClinicCaffeineOnLaunch YES`, `-ClinicPreferencesOnLaunch YES -ClinicPreferencesTab shortcuts`.

## 2026-09-08 — New-session screen layout pass
User: centre the project logo, name and path in a column above the prompt; halve the prompt box; put model, effort and worktree on one row with a switch for worktree. `NewSessionScreen` now has a centred header `VStack` (icon 48 pt, name at `.largeTitle`) with the discard ✕ as a top-trailing overlay on the *content area*, not the header, a `TextEditor` at 80–180 pt (was 160–360), and one `HStack(spacing: 24)` holding both pickers (`.fixedSize`), the `Worktree` toggle (`.switch`) and the branch field. No ADR change: [[ADR-071 New Session Screen]] specifies the controls, not their arrangement. The whole block is centred in the content area (outer frame alignment `.center`) rather than pinned to the top. Verified on screen with `-ClinicNewSessionScreenOnLaunch <path>` on a `CLINIC_APP_SUPPORT` smoke instance.

## 2026-09-08 — Project icon generation (ADR-076)
User: "add the ability to generate project icons". ADR-050 had ruled headless generation out, so [[ADR-076 Project Icon Generation]] amends that one clause (ADR-050's menu and hover actions stand) and the design tree + backlog now point at it. User chose repo storage (`<project>/.clinic/icon.svg`, ADR-050's existing lookup path) over Application Support, and a preview sheet over a one-shot action.
Implementation: `ProjectIconGenerator` in ClinicCore runs `claude "<prompt>" -p --model sonnet --allowedTools Read,Glob,Grep --permission-mode dontAsk --no-session-persistence --strict-mcp-config` with the project as cwd (prompt first, same variadic-swallow trap as `ClaudeLaunch`), extracts the `<svg>` from fenced or bare output, rejects script/foreignObject/image/href/DOCTYPE/entity/event-handler/>64 KB, repairs a missing `xmlns`, and writes only `.clinic/icon.svg`. `ProcessBox` carries cancellation and the 180 s timeout onto the child process. `GenerateIconSheet` has the hint field, Generate/Regenerate/Stop, 64 pt + 22 pt previews on light and dark chips (plus the current icon when there is one) and Use; `ProjectIconCache` is `@Observable` with a `revision` counter and per-path `invalidate`, so every `ProjectIcon` redraws after Use. Project menu gained *Generate Icon…* and *Remove Generated Icon*.
Facts worth keeping: `NSImage` renders SVG natively (`_NSSVGImageRep`), from a file **and** from `Data`, even without an `xmlns`; a headless icon run costs ~8-20 s on sonnet; `--no-session-persistence` keeps the run out of `~/.claude/projects`; stdin must be `/dev/null` or the CLI waits 3 s for piped input.
Verified on screen (smoke instance, `CLINIC_APP_SUPPORT`): sheet with light/dark previews for this repo; then on a scratch project ("Fern", a plant-watering README) `-ClinicGenerateIconAutorun use` wrote a green frond + droplet SVG and the new-session screen's 48 pt icon swapped from the monogram to it without a relaunch. Per-window `screencapture -l` produced stale composited layers for the sheet — full-display `screencapture -D 1` was the reliable capture. 97 core tests green (7 new). Not verified by hand: the two new menu items, Stop mid-run, and a rejected-SVG error state.
Smoke keys: `-ClinicGenerateIconOnLaunch <path>`, `-ClinicGenerateIconAutorun generate|use`.

## 2026-09-08 — Sidebar polish: persistent projects, added-order, row legibility (ADR-077)
User: "Projects that are added should be persistent. When I close a lone session (or archive) sometimes the project disappears. The ordering doesn't seem to stay consistent (should be when the project was added). It shouldn't say 'Sessions'. The sizing and spacing could use some refinement. When a session is selected, the hover actions are hard to read due to coloring."

Root cause of the disappearing project: sidebar membership was derived from *live* sessions plus `ClinicState.addedProjects`, and only the "+" folder picker ever wrote that array. A project first seen through ⌘N was therefore only as durable as its sessions — archiving the last one (or `removePending` dropping a session whose transcript never appeared) took the whole group with it, contradicting [[ADR-030 Project Grouping]].

[[ADR-077 Persistent Projects and Sidebar Polish]] (supersedes parts of ADR-040, ADR-050, ADR-062):
- `ClinicState.projectsAddedAt: [String: Date]` replaces `addedProjects`. `registerProject`/`unregisterProject` are on the state struct; every entry point registers (folder picker, `registerPending`, `adopt`). Legacy state migrates in `init(from:)` — picked folders keep their relative order at epoch 0…n, everything else takes its first owned session's `addedAt` — and the old key stops being written.
- `ProjectRoster.paths(_:)` in ClinicCore is the whole membership + ordering rule as a pure function: registered ∪ has-a-visible-session, minus removed; pinned (Chats) → `projectOrder` (drag) → the rest by registration date ascending, ties on path. `SessionStore.rebuildProjects` is now four lines over it. 10 new tests (107 green).
- Archive Project *unregisters* rather than removing, so unarchiving a session brings the project back at its old position (the roster falls back to its earliest session date); Remove Project does both.
- Sidebar toolbar: no caption, right-aligned `ToolbarIcon` row (secondary → primary on hover, accent while select mode is on).
- Session row: hover actions moved from "replace the timestamp" to trailing icon buttons (`RowAction`) with **no colour of their own**. That was the legibility bug — `.foregroundStyle(Color.accentColor)` on an accent-filled selected row. Plain-styled labels inherit the row's selection foreground instead. The row also no longer reflows on hover.
- Header: 18 pt icon, count pill only while collapsed, `+`/`⋯` at opacity 0 until hover but always occupying their space.

Verified on a `CLINIC_APP_SUPPORT=~/Library/Caches/clinic-smoke` instance seeded with a copy of the live `state.json`: migration produced the expected `projectsAddedAt` and dropped `addedProjects`; order (livewire, clinic, Campfire) survived a relaunch; star and archive hover actions fire and persist; archiving both of `clinic`'s sessions left the project sitting between livewire and Campfire.

Testing notes: `CGWarpMouseCursorPosition` + a synthetic `mouseMoved` is enough to drive SwiftUI `onHover` (no accessibility grant needed), but the live Clinic hosting the session keeps stealing focus — activate the smoke pid via `NSRunningApplication(processIdentifier:)?.activate` **inside the same script** that clicks and shells out to `screencapture -D 1`, or the capture lands on the wrong app. Screen is 1800×1169 pt at 2×, so screenshot pixel ÷ 2 = warp point. `sips --cropOffset` is (top, left) and `-c` is (height, width).

Follow-up pass the same day (ADR-077 metrics amended): count pill shows expanded as well as collapsed; 6 pt between the header's hover actions and the sidebar edge; 8 pt `contentMargins(.top, for: .scrollContent)` above the first project; a `NewSessionPlaceholderRow` under any project with no sessions ("New Chat" in Chats, "New Session" elsewhere — the project menu's wording); add-project is `folder.badge.plus`; project icon 18 → 22 pt and the name `.subheadline` → `.body` semibold. Verified on a smoke instance.

User: "The sidebar is missing the persistent Chat project for non-project-affiliated chats." ADR-068 had deliberately hidden Chats until it had a session, which the persistent-projects pass made inconsistent — an always-there scratch group is the point. ADR-077 now supersedes that clause too: `ProjectRoster.Inputs.pinnedFirst` forces membership (always listed, first, immune to `removed`) rather than only ordering, so Chats shows with its speech-bubble icon and the "+ New Chat" placeholder from a cold start; *Remove Project* is dropped from its menu. 108 core tests green.

User: the new gap above the first project "pops into existence when I scroll the list at all". `.contentMargins(.top, 8, for: .scrollContent)` on a `List(.sidebar)` is applied on a later layout pass, so it is absent on the first paint and appears once the scroll view settles. A leading spacer row is not the fix either — a `Color.clear.frame(height: 6)` row takes the sidebar's minimum row height (~27 pt). Landed on `Divider().padding(.bottom, 8)` in the sidebar `VStack`: the gap is plain stack layout outside the scroll view, so it is there on the first frame and scrolling cannot move it. ADR-077's metrics line updated.

User: indent sessions and the placeholder so the sidebar reads like a tree. `SidebarMetrics.childIndent` = 28 pt, derived rather than eyeballed: the header puts its name at 12 pt chevron + 6 + 22 pt icon + 6 = 46, a child row puts its title at 10 pt glyph + 8 = 18, so 46 − 18 = 28 aligns the two text columns exactly and leaves the chevron alone in the left margin. Applied as `.padding(.leading, …)` inside the row content, so selection and hover fills still span the full width. Favorites rows share it — the session-row column stays uniform down the whole sidebar.

User: the indent was "too aggressive", the child title did not line up with the project name and the glyph/'+' did not line up with the project icon. The first attempt (a flat 28 pt indent on a child whose glyph column is only 10 pt wide) could satisfy at most one of those two alignments at a time — it aligned the text and left the glyph floating between the header's chevron and icon. Fix: children reuse the header's columns instead of choosing an indent — `childIndent` 18 (chevron 12 + gap 6), `glyphColumn` 22 (the icon's width), `glyphGap` 6, with the leading glyph wrapped in a `Group` frame so every variant (state dot, `moon.zzz`, attention badge, placeholder `+`) centres in the icon's column. Text then lands at 12+6+22+6 = 46 pt for both rows by construction. Verified by decoding the screenshot and comparing pixel columns rather than by eye: header text 117 px, child text 121 px at 2× — a ~2 pt residual that is glyph side bearing (semibold "C" vs regular "N"/"S"), not layout.

Third pass on the indent, user's call: `childIndent` 18 → 12, i.e. the chevron's width and nothing more (the 6 pt gap after the chevron is not indented). The shared 22 pt glyph column stays, so the leading glyphs still share one column; children now sit one chevron in from the project rather than aligned under its name. Lesson for this sidebar: the derived "correct" alignment (18, both columns matching) read as too deep — the shallower hanging indent wins on feel.

Fourth pass: `childIndent` 12 → 6. The indent settled far shallower than the geometry suggested — 28 (title-aligned) → 18 (both columns aligned) → 12 (chevron) → 6. In a ~230 pt sidebar where the header already carries an icon and the child a small glyph, the icon/glyph contrast alone reads as nesting; a real outline indent just eats title width. Don't re-derive this from column maths next time.

Indentation reverted entirely at the user's call ("not happy, reset and remove this past effort"). `SidebarMetrics`, the shared 22 pt glyph column and every `.padding(.leading, …)` are gone; `SessionRow` and `NewSessionPlaceholderRow` are back to `HStack(spacing: 8)` with 10 pt leading glyphs, exactly as before the tree-view attempt. Four values were tried (28 → 18 → 12 → 6) and none felt right: **do not propose indenting sidebar sessions under their project again.** In a ~230 pt sidebar the project's 22 pt icon against a session's 10 pt dot already carries the hierarchy, and any indent just eats title width. ADR-077 now records the rejection so the option is closed rather than re-litigated.

## 2026-09-08 — "Open In" app icons and the footer quick action (ADR-078)

User: render the app image for each choice in the session menu's "Open In", and add a quick action (menu/toolbar) that opens the current session in a chosen app, with a dropdown of app images for changing the default.

`OpenInApps` (new, `Sources/Clinic/OpenInApps.swift`) is now the single source of Open In destinations: Finder, Ghostty (when its binary resolves) and the ADR-063 editors Launch Services knows about, each with its bundle path so the icon can be read and cached per size; re-resolved when older than 60 s. `OpenInMenu` (sidebar session menu, project menu) is a thin wrapper over it, and picking an entry anywhere sets the default (`UserDefaults` `ClinicOpenInDefault`). The quick action is a split chip in the tab footer beside the working directory: icon + app name opens the cwd there, the chevron shows the icon list.

The quick action started in the window toolbar and had to move. On macOS 26 a colour app icon in a `ToolbarItem` menu label renders **desaturated** — verified by screenshot, and `.renderingMode(.original)` does not help; SwiftUI also drops sibling views in that label (a red `Circle()` probe next to the image never appeared), so the toolbar item is taking only the image. Menus are fine: an `NSHostingMenu` probe of `Label { Text } icon: { Image(nsImage:) }` shows Finder/Ghostty/Xcode icons in full colour, same as a hand-built `NSMenu`. Rule of thumb for this app: **colour icons belong in menus and the footer, never in an NSToolbar item.**

Testing notes: `-ClinicOpenShellOnLaunch YES` on a `CLINIC_APP_SUPPORT=~/Library/Caches/clinic-smoke` instance gives a tab (and therefore a footer) from a cold start with no state to seed. `NSHostingMenu(rootView:).popUp(positioning:at:in:)` is a cheap way to screenshot what a SwiftUI menu actually renders without needing accessibility permission to click one open.

Follow-up: user prefers the toolbar placement on sight and wants to try it live, so the toolbar item is back *alongside* the footer chip — both ship until the call is made, ADR-078's placement clause now records the trial rather than the footer-only decision. The toolbar icon is still desaturated (VS Code renders as a grey silhouette); that is the thing to judge.

Placement settled: **toolbar**, footer chip deleted. User: "changing the program to open shouldn't attempt to open it" — so the dropdown became a picker (`Section("Open with")` + `Toggle` rows, which `NSHostingMenu` renders as a checked list with the colour icons intact) that only rebinds `ClinicOpenInDefault`, and the button beside it is what opens. The converse now holds too: the sidebar/project "Open In" submenus open without silently rebinding that default, so neither control has a hidden side effect. ADR-078 amended from "on trial" to the decision.

## 2026-09-08 — The right panel becomes a tab strip (ADR-079)

User: the right split panel should be generic with tab support — clicking git, prs, files, terminal or attachments adds a tab for that view; the footer quick actions stay but control the panel's visibility and whether their tab exists; clicking a type that is already open just fronts it.

`SidePanel` + `PanelPane` (new `Sources/Clinic/SidePanel.swift`) replace `Tab.rightPane` / `gitPage` / `editor` / `panelSurface`: an ordered strip of panes, one per kind (`terminal`, `git`, `files`, `attachments`, `pr(ref)` — PRs keyed by ref so each gets its own), one selected, plus a visibility flag. Every entry point goes through `TabStore.showPane` (front it, or hide the panel when it is already front) or `revealPane` (never hides — what the MCP tools use). `Tab.panelSurface` survives as a computed lookup of the terminal pane, so the ghostty delegate paths (`surfaceRequestedClose`, `surfaceChildExited`, `tab(forSurface:)`) were untouched.

The shell moved from below the agent surface into the panel, so `TabContentView` lost its vertical `NSSplitView` and the `ClinicPanelSplit` autosave. `SidePanelHostView` is a plain AppKit container: a 30 pt `NSHostingView` strip on top, and below it one page host plus a parked `SurfaceHostView` for the shell — switching panes swaps `rootView`/`isHidden` and never re-parents a libghostty surface. Panes that are not on screen stop their git watcher (`SidePanel.syncWatchers` off `didSet` on `selectedId`/`isVisible`), which is why the watcher bookkeeping vanished from the toggles.

Footer chips now carry three states (filled = on screen, outlined = open behind, plain = closed); `FooterToggle` grew an `open` flag and `PRChip` the same. The five toggles moved out of the Tabs menu into a new **Panel** menu with Next/Previous/Close Panel Tab (⌘⌃] / ⌘⌃[ / ⌘⌃W) and into a "Panel" section of the shortcut editor; chords are unchanged, and `ShortcutAction` raw values are, so existing overrides survive.

Smoke tested on the `clinic-smoke` instance: `-ClinicOpenGitPageOnLaunch` alone (one chip, footer accented), git + panel + editor (three chips, editor fronting widened the panel to its 520 min, the two behind showing the outlined footer state), panel-only (a live shell prompt rendering inside the right column), and `-ClinicToggleGitPageAfter 4` to confirm the terminal still fills the width when the panel hides — the ab0e12d regression did not come back.

Layout lesson from the same batch: inside `SidePanelHostView` the page `NSHostingView` was first given only a frame (set from `layout()`), and the editor collapsed to its fitting size in the bottom-left corner of the panel — an `NSHostingView` keeps `translatesAutoresizingMaskIntoConstraints = false`, so a hand-set frame is simply discarded. Everything in that container is pinned with constraints now (strip 30 pt at the top, content below it, page and shell host pinned to the content's four edges). The old code got away with frames only because the split view constrained the page for it.

Same day, after the user tried the build:

- **Blank panel on first show.** Opening a pane from the footer added `SidePanelHostView` to the split view at zero width and left it there until a divider drag forced a layout pass, so the panel came up empty. `setPanel` now adds the view, applies the content, then calls `layoutSubtreeIfNeeded()` and sets the divider synchronously when the window already has a width (the async placement stays as the cold-start fallback). Same class of bug as the editor collapsing to its fitting size earlier: hosting views need a real layout pass, not just a frame.
- **The quick actions stopped being toggles** (user's call): a footer chip or its shortcut now only *opens* — front the pane, show the panel if hidden, never hide. `showPane` and the old `revealPane` collapsed into one method, so the MCP tools take the same path.
- **Hiding got its own always-present control**: a chevron pinned to the trailing edge of the session tab bar (accent-tinted while the panel is open), plus `Show / Hide Panel` (⌘⌥J) in the Panel menu and the strip's own chevron. `SidePanel.close` no longer flips `isVisible`, so visibility and content are independent.
- **Empty state**: the panel open with no tabs shows "Nothing open here" with a button per available view, the same list the `+` menu offers. Add affordances use the kind's plain name ("Git"); open chips and footer chips keep the live title (the branch, the image count).
- Debug flag `-ClinicToggleGitPageAfter` (meaningless now that the toggles do not toggle) was replaced by `-ClinicCyclePanelAfter <seconds>`, which hides and re-shows the panel from a settled window — the exact path the blank-panel bug needed.

Third round on the panel, same day:

- The panel strip's own show/hide chevron is gone — the session tab bar's chevron is the single control — and the strip's chips now use `TabChip`'s metrics (callout title, caption icon, 10/4 padding, 220 pt cap, 5 pt strip padding) with the strip at 34 pt, so the two tab bars read as one control.
- **The editor pane rendering as a ~200 pt strip along the bottom of the panel was not the panel's layout at all.** Frame logging showed the hosting view at the full 520×976 and a `Color.red` probe filled the panel, so the host was fine; `EditorPanel`'s `HSplitView` was collapsing to its children's ideal height, which is small only when no file is open — every earlier smoke run passed `-ClinicOpenFileOnLaunch`, so the code editor's large ideal height hid it. Both halves now carry `maxHeight: .infinity`. Lesson: probe with a background colour before rearranging AppKit containers; two of my attempted fixes (flipping the container, `sizingOptions`) were aimed at the wrong layer and were reverted.

Panel width is now persisted. Hiding the panel removes it from the `NSSplitView`, so the split view's `ClinicRightPane` autosave was recording a one-subview layout and every re-show fell back to the 480 pt default. `TabContentView` keeps the width itself: `splitViewDidResizeSubviews` records the panel's width (ignoring anything under 200 pt, which is only the transient sizes a freshly added arranged subview passes through), `UserDefaults` `ClinicPanelWidth` holds it — one width for every tab and window — and showing the panel opens the divider to `max(pane minimum, saved width)`. Fronting a wider pane (the editor's 520) therefore raises the remembered width rather than snapping back. Verified with `-ClinicPanelWidth 700` plus `-ClinicCyclePanelAfter`: the panel comes back at 700 after a hide/show, and a run with the editor pane left `ClinicPanelWidth = 520` on disk after the app quit.

The width still came back wrong, and my first test had hidden why: pinning `-ClinicPanelWidth 700` puts the value in the *argument* domain, which shadows every read, so the restore looked right while the recording path was broken. The real fault: `addArrangedSubview` makes the split view hand the new panel a width of its own (roughly half the window) and post `splitViewDidResizeSubviews` **before** we restore the divider, so that interim width was recorded over the user's and then restored. `TabContentView` now holds an `isAdjusting` flag across install-and-position (including `openDividerWhenSized`, which retries until the window has a width at launch), and `rememberWidth` ignores anything recorded while it is set.

New smoke hook because the tests cannot drag a divider: `-ClinicDragPanelTo <points>` calls `TabContentView.setPanelWidth` from the `-ClinicCyclePanelAfter` task, just before the hide/show. Verified end to end without pinning the default: drag to 640 → hide → show → 640; drag to 380 → quit → relaunch → 380; drag to 600 → 600 on disk and on screen. Lesson: never verify a persistence path with a value supplied through the argument domain.


## 2026-09-08 — The git page becomes a Diff panel (ADR-080), step 1

User: *"I don't think a generic GIT interface is very useful in the context of this project. I'm
thinking more of a 'Diff' panel where we can scroll through the diffs of different contexts related
to our current session — the last/current turn, unstaged/staged changes, the branch by commit."*
Right call: a git client is a commodity and the terminal is two keystrokes away, while "what did
this agent just change?" is a question only Clinic can answer — it has the session model, the turn
machine (ADR-026) and the hook stream (ADR-027), and the git page used none of them.

Answers taken before writing the ADR: **fully read-only** (no staging, no commit box), **continuous
scroll plus a file rail** rather than list-then-detail, and **all four scopes** in the first cut
(turn / session / working tree / branch).

The mechanism was settled by measurement before it was written down. A turn is not a git object, so
turn diffs need the tree captured at each boundary — without writing to the user's repo. Tried in a
throwaway repo first:

```
GIT_OBJECT_DIRECTORY=<clinic>/snapshots/<key>/objects
GIT_ALTERNATE_OBJECT_DIRECTORIES=<repo>/.git/objects     # absolute, or read-tree fails
GIT_INDEX_FILE=<clinic>/snapshots/<key>/index
  git add -A . && git write-tree
```

45 ms cold on this repo, 22 ms with a warm index, **zero objects added to `.git`**, untracked files
included, `.gitignore` honoured. The first attempt failed with `fatal: failed to unpack tree object
HEAD` purely because `git rev-parse --git-path objects` hands back a *relative* path and the
alternates variable needs an absolute one — worth remembering, the error names the wrong thing.

Consequences that fell out of the mechanism rather than being designed: commits, amends and rebases
*inside* a turn stop mattering (a tree pair states the net change regardless), and no new hooks are
needed — SessionStart/UserPromptSubmit/Stop are already installed, which is the whole reason this
is cheap. `read-tree HEAD` is deliberately **not** run per snapshot: the scratch index is kept
between calls for its stat cache, and it only ever needs to describe the worktree, never HEAD.

ADR-080 written, ADR-052 marked superseded with a pointer, Design Tree and Backlog updated (new
milestone 5). Amended one clause mid-session: ADR-080 first said `GitRepository` loses `apply` *and*
`commit`; `commit` is what every `GitTests` fixture is built from, so only `apply` goes.

Step 1 (core) built and tested: `GitObjectScratch` + `TurnSnapshot` + `SessionSnapshots`
(`Git/TurnSnapshot.swift`), a `SnapshotStore` actor (`Git/SnapshotStore.swift`), and
`writeSnapshotTree` / `tree(of:)` / `diff(from:to:scratch:)` / `diff(from:toWorktree:)` on
`GitRepository`. `GitProcess.run` gained an environment overlay to carry the three variables.

One actor for every repo, not one per repo: a snapshot is `git add -A` against a shared index, so
two at once would corrupt it, and serialising across repos costs nothing at 20–45 ms. An in-flight
turn (no `headTree`) diffs its base against a fresh snapshot of the live worktree, so "current turn"
and "session" reuse exactly one code path. A `UserPromptSubmit` arriving while a turn is still open
closes the old one where it stood — interrupts otherwise leave a turn in flight forever.

13 new tests in `SnapshotTests.swift`, incl. the two that matter most: the repo's object count is
unchanged by a snapshot and the user's index still reads unstaged, and trees written by an earlier
`SnapshotStore` instance still resolve. Full suite 121/121.

Next: hook wiring (`HookEvent.prompt`, the four events, retention sweep, Diagnostics readout), then
`DiffPanelModel`, then `DiffScrollView` + rail, then the `.git` → `.diff` pane rename.

Step 2 (hook wiring) same day. `HookEvent` gained `prompt`; `SnapshotService` (`Sources/Clinic`)
owns the store and drives it from `TabStore.handle(hookEvent:)`, placed **before** the SessionEnd
close path so a closing session still gets its last turn sealed. `CwdChanged` / `WorktreeCreate`
call `forget(session:)`, which is what makes "a change of repo root starts a new lineage" true in
the app and not just in the store.

Two design corrections while wiring:

- **The routing rules moved into ClinicCore as `SnapshotTrigger(event:)`** — which events matter,
  and the rule that a `compact`/`clear` SessionStart is not a new attach. In the app target they
  would have been untestable; as a pure initialiser they are five tests. An unlabelled SessionStart
  counts as a startup. `SnapshotStore.record(_:session:repoRoot:at:)` is now the single entry point.
- **Events are pumped through one `AsyncStream`, not a Task per event.** `beginTurn` must never
  overtake the `endTurn` before it, and two snapshots of one repo would fight over the scratch
  index. Also: no `deinit` teardown — a `deinit` cannot touch main-actor state, and dropping the
  continuation finishes the stream anyway.

Preferences → Diagnostics shows the snapshot store's size with a Clear button (`SnapshotService` is
now in the Settings environment); retention sweeps 10 s after launch, keeping the repos of sessions
this launch has resolved whatever their age.

**Verified `prompt` is really in the payload** rather than trusting the docs: a `UserPromptSubmit`
hook that writes stdin to a file and `exit 2` blocks the prompt, so the payload is captured with no
model call. `UserPromptSubmit` carries exactly `cwd`, `hook_event_name`, `permission_mode`,
`prompt`, `prompt_id`, `session_id`, `transcript_path`. The Research note's "common fields" line had
omitted `prompt`; corrected there. `prompt_id` is the handle the deferred turn → Replay link wants.

126/126 core tests, app builds. Note `make build` needs `-skipPackagePluginValidation
-skipMacroValidation` (SwiftLint plugin), which plain `xcodebuild` does not pass.

Next: `DiffPanelModel` (the scope enum), then `DiffScrollView` + rail, then `.git` → `.diff`.

Steps 3–5 (model, view, rename) same day; the panel is now real. `DiffPanelModel` replaces
`GitPageModel`: a `Scope` enum (turn / session / workingTree / branch) with each scope's
sub-selection stored *beside* it, not inside, so switching away and back lands where you were.
`currentDiff(_:)` is the one place a scope becomes a pair of trees. `GitPage.swift` and
`GitPageModel.swift` are gone; `PanelPane.Kind.git` → `.diff` ("Diff", `plus.forwardslash.minus`),
`toggleGitPage` → `toggleDiffPanel`. `ShortcutAction.toggleDiffPage` keeps the raw value
`"toggleGitPage"`, so ⌘⇧G overrides on disk survive the rename ([[ADR-073 Rebindable Shortcuts]]).

Reuse that fell out of the snapshot machinery: **Working tree → All changes is HEAD's tree diffed
against a fresh snapshot**, which gets untracked files and deletions in one pass instead of stitching
`diff` + `diff --cached` + a `--no-index` walk. Unstaged and Staged still use `diffAll(staged:)`.
New in `GitRepository`: `branchBaseRef()` (factored out of `commits()`), `diff(branchFrom:to:)` for
`base...HEAD`, `diff(commit:)` (`-m --first-parent`, or a merge commit shows a header and nothing
else), and `stat(from:to:scratch:)` → `DiffStat` from `--numstat`, which is what makes `+n −n` per
turn in the menu affordable. `GitRepository.root` is now `nonisolated` — it is an immutable Sendable
`let`, and every caller wanted it for cache keys without hopping onto the actor.

Two SwiftUI layout lessons, both found by looking at the screen rather than by reasoning:

- **Row highlights stopped at the longest line.** Inside a horizontal `ScrollView`,
  `maxWidth: .infinity` resolves to the *content* width. Fix: measure the viewport with
  `onGeometryChange` and give the stack `minWidth: viewport`. The first attempt did nothing because
  `.fixedSize(horizontal: true)` was still on the stack — fixedSize makes a view ignore the proposed
  width, so the frame widened while the children stayed put. Removing it was the actual fix; each
  line's own `Text` is already fixed-size, which is what gives the stack its content width.
- The branch and ahead/behind moved into the Branch scope's control instead of their own header
  field: 380 pt has no room for a third row, and the pane chip and footer already name the branch.
  ADR-080 amended for both.

Smoke tested on a scratch repo (staged, unstaged, untracked, deleted, a 299-line file, one commit on
a feature branch) with new keys `-ClinicDiffScope <scope>`, `-ClinicPromptOnLaunch <text>`, and
`-ClinicOpenDiffPanelOnLaunch` lifted out of the `ClinicOpenShellOnLaunch` block so it applies to a
real session too. Working tree and Branch scopes verified by screenshot; then a **real haiku session
started from Clinic** wrote a real turn to disk (prompt text, base tree, head tree, sealed on Stop)
and the Turn scope rendered exactly the one line the agent added — isolated from the three unrelated
dirty files in the same repo, which is the entire point of the feature.

Smoke-testing hazard worth remembering: the live app and the smoke instance are the same binary, so
`pkill -f Clinic.app/Contents/MacOS/Clinic` would take down the running app along with the test one,
and `open <path>` activates the *live* instance rather than the smoke one. Kill smoke instances by
pid (`ps -eo pid,command | grep '[C]linic.app'` shows their launch args) and let them activate
themselves on launch.

129/129 core tests (13 snapshot + 8 for the hook routing, branch/commit scopes and numstat), app
builds clean. Remaining from ADR-080: nothing blocking — deferred items are the reviewed-mark on
turns, the turn → Replay link, and `show_diff` / `annotate_diff`.

Later 2026-09-08 — the panel chugged on large diffs, and wanted syntax highlighting.

**The chug was structural, not volume.** `DiffFileBody` put a non-lazy `VStack` of every line inside
a *per-file* horizontal `ScrollView`. The outer `LazyVStack` only deferred whole files, and
virtualisation stopped dead at that nested scroll view — so a file coming near the viewport built
every one of its lines at once, four `Text`s and a `.textSelection` each. The per-file horizontal
scroll chosen earlier the same day was itself the cause. Paging alone would not have fixed it.

Fixes, in the order they mattered:
1. **Flatten to one row per line** (`DiffPage` / `DiffRow` in ClinicCore) and render them directly in
   one `LazyVStack` inside one `ScrollView([.vertical, .horizontal])`. Sections still pin the file
   headers. Virtualisation now reaches individual lines.
2. **Content width by arithmetic**: monospaced font, so `longest line × advance`. Kills the whole
   measuring problem that the earlier `minWidth`/`fixedSize` fight was about, and the width cannot
   jump as lazy rows come and go.
3. **Paging as a line budget** (20,000 rows), extended by a "Show more" row or by clicking a rail
   chip for a file not yet reached (`reveal(path:)` — the rail lists every changed file, so a chip
   that scrolled to nothing was a bug the first screenshot exposed).

Measured before picking the budget: building rows is cheap — 72k rows across 40 files in ~26 ms — so
the array was never the problem and the budget exists for *highlighting* cost, not row cost.

**Syntax highlighting** reuses the tree-sitter stack the editor panel already pulls in
([[ADR-058 Third-Party Packages Allowed]]) and `EditorThemes`' palette, so a file reads the same in
both panes. `CodeLanguage.detectLanguageFrom(url:)` → `.language` + `.queryURL`, query compiled once
per language and cached, parser per call. Each hunk is parsed as **two snippets** — new side
(context + additions), old side (context + deletions) — instead of fetching both whole files;
tree-sitter is error tolerant enough that a fragment still yields keywords, strings, comments and
types. Runs off the main actor *after* the plain text is on screen.

One real bug caught by measuring rather than by looking: the first version did
`captures.filter { intersects(span) }` per line — O(lines × captures), tens of millions of
comparisons on an 1,800-line file. Replaced with a single ordered pass that buckets captures into
their lines.

Verified on a synthetic 40-file, 64,000-line diff: renders, highlights, and sits at **0% CPU idle**
(377 MB RSS) where the old shape was unscrollable. 138/138 tests, 9 of them new for flattening and
paging (budget stops, prefix-not-subset, one enormous file still renders, collapse frees budget).

Two notes for later:
- `CLAUDE.md` still says "No third-party Swift packages (ADR-023)", which ADR-058 superseded on
  2026-09-07. Stale; worth fixing.
- The PR page's Files tab still renders each file's rows non-lazily
  ([[ADR-053 Pull Request Page]]); a large PR will chug the same way the diff panel did. It could
  adopt `DiffScrollView` wholesale.

Follow-up: a one-file diff floated in the middle of the panel. A two-axis `ScrollView` centres
content smaller than its viewport — new behaviour introduced by the virtualisation rewrite, since
the old shape was a vertical-only scroll. The viewport measurement that already existed for the
content width now carries both dimensions, and the stack takes `minHeight: viewport.height` with
`alignment: .topLeading`; tall content is unaffected because its natural height already exceeds the
minimum. Also corrected `CLAUDE.md`, which still forbade third-party packages after
[[ADR-058 Third-Party Packages Allowed]] superseded that on 2026-09-07.

Later still — collapsing files was slow with many files. Measured before touching anything, with a
`-ClinicCollapseAllAfterLaunch` smoke hook that collapses every rendered file in turn and logs the
run (a click cannot be scripted). On the 40-file, 64,000-line repo: the model work was only 164 ms,
but CPU sat pegged at 100–150% for ~18 s afterwards, and the log gave the reason —
`highlighted 12 files … 1559 ms` at load, then `highlighted 24 files … 15332 ms` after collapsing.

Three compounding faults, none of them the one I would have guessed:
1. **Collapsing freed budget, so it pulled in more files** — 12 became 24. Collapsing *added* work.
   The rule is now: the budget decides the page size when the reader asks for more, never on a
   rebuild. Collapsing changes what a page costs, not which files it holds.
2. **Every toggle restarted the whole highlight pass**, re-parsing files already coloured. Now
   incremental: row ids are stable for the life of a diff, so results accumulate per file and only
   new files are parsed.
3. **The highlighter never checked cancellation** — only the caller did, after the whole pass
   returned. Twelve superseded passes each ran to completion, contending on one actor, which is
   where 2× the files became 10× the time. It now checks per file.

Also fixed while in there: `DiffScrollView` took `DiffPage` and the highlight dictionary *by value*.
Both are `Equatable` and enormous, so SwiftUI deep-compared tens of thousands of rows and strings on
every update; the view now takes the model by reference. The rail was worse — it took the entire
`[UnifiedDiffFile]`, every hunk and line of the diff, to draw chips; it takes `DiffFileSummary` now.
And rows are cached per file (`DiffPage.RowCache`), so a rebuild is array assembly, not construction.

Result on the same run: 164 ms → **42 ms**, no re-highlighting at all, CPU flat at ~10% instead of
pegged for 18 s. 140/140 tests, including the new invariant as a test — collapsing must never add or
remove files from the page.

Lesson worth keeping: every one of these was found by measuring, and the timing that mattered was in
the *unified log* (`/usr/bin/log show --predicate 'subsystem == "com.r0adkll.clinic"'`), not in
anything visible on screen. The smoke hook that drives an interaction and logs its duration is the
tool that made it possible; keep reaching for it.

## 2026-09-08 — App icon

Clinic has an app icon: a dark rounded square (`#262320`) holding a bone-white shell chevron next to
an orange plus (`#D97757`) — prompt plus care, the two halves of the name.

The source is one SVG, `scripts/clinic-icon.svg`, already drawn on Apple's macOS icon grid (an 824pt
rounded square, corner radius 185, centred in a 1024pt canvas), so every size is a straight render of
the full canvas onto transparency — no per-size padding maths, no hand-tuned artwork. Because the
mark is that simple, `scripts/make-appicon.sh` regenerates the whole set with `rsvg-convert` (seven
PNGs, 16→1024, shared across the ten `Contents.json` entries). The asset catalog is at
`Sources/Clinic/Assets.xcassets`; `project.yml` sets `ASSETCATALOG_COMPILER_APPICON_NAME` and
`CFBundleIconName`. Verified in the built bundle: `AppIcon.icns` plus the renditions in `Assets.car`.

Not an ADR — no decision was made here beyond "keep the source vector and regenerate", which the
script encodes. If the icon ever gains per-size artwork (a simplified 16pt mark, say), that is a
decision and needs one.

## 2026-09-08 — Focus modes for the Files panel (ADR-081)

User: *"The 'Files' panel could use some UX love. We should be able to show/hide the file tree.
Additionally, it might be nice to easily expand the selected file to full screen in the app, and/or
open it in a dedicated window."* Three asks, three different answers — the interesting decision was
refusing to build one mechanism for all three.

**The tree toggle is a preference, not pane state.** `EditorPrefs.shared.showTree`, one observable
object read by every Files pane and persisted under `ClinicEditorShowTree`. A flag per `EditorModel`
would have been less code and wrong: hiding the tree says how you read code, not how one pane is
arranged. Its button lives in the *code view's* header — the only chrome on screen in both states, so
the toggle can never hide itself. The pane's minimum width follows it (520 → 360), which meant
`PanelPane.Kind.minWidth` had to become `@MainActor` and the flag had to join `SidePanel.renderKey`:
the width is the one thing the SwiftUI page cannot re-decide for itself, because only the AppKit host
knows about the divider.

**Zoom belongs to the panel, not the editor.** "Full screen in the app" is `SidePanel.isZoomed`, so a
diff, a PR and a shell get it too; zooming a single pane would have needed a second mechanism only the
editor could use. The mechanics matter: `TabContentView` takes the panel *out* of the `NSSplitView`
and pins it over the whole tab, hiding the split view. The obvious implementation — drive the divider
to zero — would resize the agent surface to zero columns and make libghostty reflow scrollback it
would then have to give back at a width it never had. Hidden, the surface keeps its real size and only
its occlusion flag flips. Also had to stop two places from handing the keyboard back to a surface
nobody can see: `focusPanel` and `TerminalStack`'s first-responder fallback.

**A file window is AppKit, not a scene.** `FileWindowController`: plain `NSWindow`, its own
`EditorModel(root:tree:false)`, registry looked up by *the file each window currently shows* so
quick-opening inside a window keeps "one window per path" without a stale key. A `WindowGroup(for:)`
would have dragged in state restoration, which ADR-042 deliberately disarmed. Two buffers on one file
is allowed: ADR-057's watcher reconciliation already handles it (silent reload when clean, prompt when
dirty), and locking one editor out would be the worse answer.

Shared `FileEditorView` (header + `SourceEditor` + quick open + external-change alert) is used by the
panel's right half and by the window; `EditorPanel` keeps the tree and the agent-files list.

Smoke run (second instance, `CLINIC_APP_SUPPORT` isolated): zoom fills the tab, the file window opens
titled and subtitled with its proxy icon, `-ClinicHideFileTree` gives a one-column Files pane, and
hide→show after a zoom puts the panel back in the split view rendering (the blank-panel failure mode
from ADR-079 did not come back). 140/140 tests.

## 2026-09-08 — The Files pane only ever showed its first file (ADR-081 follow-up)

User: *"when clicking a file in the tree it doesn't update the file view."* The cause was in the
vendored editor, not in our view code: `SourceEditor` copies its text binding into the text view in
`makeNSViewController` and **never again** — `updateNSViewController` pushes language, configuration
and editor state, but not text. So the pane kept rendering whichever buffer existed when the
representable was built. Latent since ADR-057: at launch `open` runs before the view exists, so the
first file always looks right and only the second click exposes it. My ADR-081 refactor did not cause
it and did not fix it either.

Fix: the code view is now a `CodeView` whose `.id` is `EditorModel.loadGeneration`, bumped on open,
external reload and revert. A load rebuilds the editor instead of trying to push text into one that
will not take it — and takes the previous file's cursor, scroll position and undo stack with it, which
is the right behaviour regardless (undo could previously replay edits from another file).

Provable now rather than by eye: `-ClinicOpenSecondFileAfterLaunch <path>` opens a file into a Files
pane that is already on screen, which is exactly the tree-click path a smoke test cannot click.

Lesson: when a SwiftUI wrapper around AppKit "ignores" a change, read its `updateNSView*` before
theorising about SwiftUI identity or observation. Half the state a representable accepts at birth is
never accepted again.

## 2026-09-08 — Files pane: empty state stops floating, tree width is remembered (ADR-081)

User: *"The empty state displays mid panel for the files content, when empty the file toolbar should
be at the top. We should also remember the width of the file tree subpanel."*

The floating toolbar was a frame in the wrong place: with no file open the pane's `VStack` shrinks to
its ideal height, and `.frame(maxHeight: .infinity)` on the *pane* centres the whole thing, header and
all. The filling frame belongs on the empty state, not on the pane — then the header sits at the top in
both states and only the placeholder is centred.

Remembering the tree width cost the `HSplitView`. It neither reports the width the user dragged to nor
accepts one back, so the pane is now a plain `HStack` with a 9 pt `TreeResizeHandle` and
`.pointerStyle(.columnResize)` (macOS 15 API; the app targets 15). The handle is a real column rather
than an overlay on a hairline — an overlay wider than its parent is not reliably hit-tested outside the
parent's frame, which is the classic way a hand-rolled splitter ends up ungrabbable.

The bit worth keeping: the stored width is clamped **on the way out** (`EditorPrefs.treeWidth(in:)`),
never on the way in. A panel too narrow for the chosen width borrows from the tree and hands it back
when it widens, instead of quietly rewriting the number the user chose — the same reason
`PanelPane.Kind.minWidth` for a Files pane is now `treeWidth + 330` rather than a constant.

## 2026-09-08 — The hand-rolled splitter was a mistake (ADR-081 correction)

User: *"the width is now remembered. But resizing the file tree / file view is SUPER jittery and
buggy now."* Correct, and the diagnosis is worth keeping because it is two separate feedback loops
stacked on each other:

1. `DragGesture` measures translation in `.local` coordinate space unless told otherwise, and the
   handle **moves as you drag it**. Every frame's translation was measured against an origin that had
   just moved, so the reported delta kept collapsing back toward zero — the pointer and the column
   chase each other. This is the canonical hand-rolled-splitter bug and I walked straight into it.
2. `PanelPane.Kind.minWidth` for a Files pane tracked the live tree width (`treeWidth + 330`), so
   widening the tree moved the *panel's own* `NSSplitView` divider mid-drag, which changed the width
   the tree was being measured in. Layout answering a question that changes the question.

The fix was not `.global` coordinates — it was deleting the handle. `HSplitView` is back, and
persistence is solved by direction instead: the stored width goes **in** as `idealWidth`, read once
into `@State`, and comes **out** through a `GeometryReader` behind the tree (rounded, so layout noise
cannot drift the number). Native divider, native feel, and no view depends on `treeWidth` any more, so
there is no loop left to close. The pane minimum is a constant again.

Lesson: "the framework control does not report what I need" is a reason to change the *direction of
the data*, not to rebuild the control. In from state, out through geometry.

## 2026-09-08 — Tree width, third time lucky; and markdown gets a highlighter (ADR-081)

User: *"Can we make the default tree width smaller? Also, can we add more syntax highlighting for
files? I noticed markdown files are not highlighted."*

**The width.** Default 180 — the tree is a picker, not a reading surface. Making it stick took a third
attempt, and the failure was one I had already declared fixed: `HSplitView` **ignores `idealWidth`**
and hands its first child the maximum its frame allows. So "width in as idealWidth, out through a
GeometryReader" applied nothing and stored 480 (the clamp ceiling) on every launch. I only caught it
because I read `defaults read com.r0adkll.clinic` instead of eyeballing a screenshot — the screenshot
looked plausible both times. Now: a real `.frame(width:)` column, a 9 pt handle whose `DragGesture`
measures in **global** space (the fix I should have made the first time instead of deleting the
handle), live width in `@State`, persisted once on `onEnded`.

**Markdown.** The grammar was never the problem — CodeEditLanguages detects `.md` and parses it fine.
Its captures are `text.title`, `text.literal`, `punctuation.special`; CodeEditSourceEditor's
`CaptureName` has none of them, `fromString` returns nil, and every span renders as plain text. A
`HighlightProviding` implementation can only speak that same vocabulary, so the fix is to scan the
document ourselves and map onto the captures the theme paints. `MarkdownSyntax` lives in ClinicCore
(Foundation-only, 11 tests: fences swallow inline markup, backticks beat emphasis, front matter only
counts at the top, unclosed `*` is just an asterisk); `MarkdownHighlighter` maps kinds to captures.

Also: detection now gets the file's first and last 2 KB, so shebang and modeline files are recognised
(verified: an extensionless `#!/usr/bin/env python3` file highlights as python), plus a small
name/extension table for fish/zsh → bash, Podfile/gemspec → ruby, Package.resolved/jsonc → json.

**Swift 6 note:** `HighlightProviding` comes from a Swift 5 package, so its `@MainActor` completion
closures are non-Sendable — a shape a Swift 6 witness cannot spell, and no amount of `@Sendable` or
`@preconcurrency` *conformance* helps. `@preconcurrency import CodeEditSourceEditor` is the fix.

**Mistake worth recording:** `CLINIC_APP_SUPPORT` isolates a smoke instance's Application Support but
**not** its `UserDefaults` — smoke runs write to the real `com.r0adkll.clinic` domain. Mine set
`ClinicEditorShowTree` and left `ClinicEditorTreeWidth = 480` in the live app. Cleared both; told the
user. Check `defaults read com.r0adkll.clinic` after any smoke run that touches preferences.

## 2026-09-08 — New session screen becomes a composer card (ADR-082)

User: "can we spice up this new session screen? the input box placeholder doesn't align with the actual
typed text. Visually, what are some other design things we can try?" Offered four directions; they took
all four.

**The alignment bug.** The placeholder was overlaid on the *padded* frame with `.padding(14)`, while the
text sat at `padding(8)` plus `NSTextContainer`'s 5pt line-fragment padding — 13pt across, 8pt down. So it
rendered 6pt low. Fix: put the overlay on the `TextEditor` *before* `.padding`, compensating only the 5pt
inset SwiftUI does not expose. Proved it rather than eyeballing it: screenshot the placeholder, relaunch
with the same string typed in, compare first-ink pixel — (72,9) and leftmost x=50 in both.

**The redesign.** Model / effort / worktree moved off their floating toolbar row into a bar *inside* the
prompt box, with a circular send button at its trailing edge and an accent focus ring on the card. The
48pt centred hero shrank to a 40pt icon beside the name, with the repo's current branch as a pill. Effort
is now a five-bar gauge (a dial glyph at Auto) instead of a pop-up, since it is an ordered scale. Three of
the project's recent first prompts sit under the card as clickable pills.

**The wash.** The card sits on a radial gradient of the project's colour. First cut used ADR-050's hashed
monogram hue, which for clinic is purple against a coral icon — clashed. Now `ProjectIconCache.tint(for:)`
averages the icon down to one pixel (un-premultiplied, saturation and brightness floored so a dark icon
still yields a usable hue) and falls back to the hash when there is no icon.

**Two SwiftUI traps, both found by screenshot.** A `Menu` with `.menuStyle(.borderlessButton)` renders only
its label's text and image — the chip capsule and the bar gauge silently vanished. `.menuStyle(.button)` +
`.buttonStyle(.plain)` keeps the custom label. And view-level `.opacity` is dropped in that render path, so
"Auto" showed five fully-lit bars; the fill had to move into the colour itself.

Added `-ClinicDraftPromptOnLaunch` and `-ClinicDraftEffortOnLaunch` (ADR-038 smoke keys) — the screen has
states no smoke run could otherwise reach. Checked `defaults read com.r0adkll.clinic` afterwards: clean.

## 2026-09-08 — Worktree enablement and input (ADR-083)

User on the ADR-082 screen: "the worktree part of this could be better. I don't find its enablement and
input intuitive enough." Fair — I had compressed a boolean *and* a free-text field into a row of pills
whose other two members are menus. Nothing said the pill was a switch, and the branch field was an
unlabelled text run with no indication it was optional or what it produced.

Offered three shapes; user took the toggle-plus-revealed-row. The chip now carries a hollow circle / filled
checkmark, so it reads as a switch beside the two menus. Turning it on reveals a row inside the card:
"New branch from main", a bordered field, and beside it either the live `.claude/worktrees/<name>` or the
explicit "Claude names the worktree if you leave this empty." The header pill becomes `main → fix-resize`
in the accent colour, which puts the consequence where branch context already lives and let the footer go
back to just the ⌘↩ line. Focus follows the toggle, so `@FocusState` is a `Field?` now, not a `Bool`.

Rejected: a single "Runs in" destination menu (merges enablement and input neatly but duplicates the
header pill), and a full-width form row under the card (most conventional, but breaks the one-card look
ADR-082 just bought).

Added `-ClinicDraftWorktreeOnLaunch` / `-ClinicDraftBranchOnLaunch`; screenshotted both states. Live
defaults domain clean afterwards.

## 2026-09-08 — A Marketplace screen for plugins (ADR-084)

User: "add a 'Marketplace' feature for easily installing claude plugins and other skills (like those
from skills.sh, or github). Its own screen, and a navigation item (with icon) in the sidebar above the
projects list and its actions bar."

**Two findings decided the shape before any code.** First, `claude plugin list --json --available`
returns installed plugins *and* the whole catalogue of every added marketplace in ~150 ms, and
`~/.claude/plugins/` already holds `marketplace.json` (author, category, homepage),
`plugin-catalog-cache.json` (install counts, component inventory, per-model token cost) and
`blocklist.json`. So the screen needs no network code and no API key at all. Second, **skills.sh is
not usable**: its documented `/api/v1/skills*` endpoints answer `401 authentication_required` and want
a Vercel OIDC token, which a Mac app cannot get. `npx skills find <q>` does work headlessly but prints
ANSI-coloured prose, not JSON. Offered the user both with their costs; they took Claude plugins only.
GitHub needs no separate path — `claude plugin marketplace add owner/repo` *is* the GitHub path.

**ADR-018 was the real design question.** Installing writes `~/.claude`, which ADR-018 forbids without
its own ADR. ADR-084 amends rather than repeals it: Clinic still writes nothing there — mutations are
argv handed to the `claude` CLI, each user-initiated and shown in full in a confirmation sheet before
it runs (`claude plugin install foo@bar --scope user -y`), with the CLI's own stderr shown verbatim on
failure. Editing those files directly stays forbidden.

**CLI facts worth keeping**, all probed rather than assumed: `install`/`uninstall`/`update` *require*
`-y` when stdout is not a TTY; `enable`/`disable` auto-detect scope and **reject** `-y`; the
`marketplace` subcommands reject `-y` too and prompt for nothing (`claude plugin marketplace add --help`
prints the *parent* help, so the flags had to be probed with a bogus repo). Failures exit 1 and write
to **stderr**, decorated with `✘` and ANSI — `PluginError.plain` strips both.

**A latent bug found on the way.** `ProcessEnvironment.toolPaths` prepended only `/opt/homebrew/bin`
and `/usr/local/bin`. This machine's `claude` is at `~/.local/bin/claude` — where Claude Code's own
installer puts it — so a GUI-launched Clinic could not find it, which also affected background agents
(ADR-061). `~/.local/bin` joined the list. The gh/claude process plumbing (the concurrent two-pipe
drain that stops a chatty stderr deadlocking stdout) moved into a shared `ToolProcess` rather than
being copy-pasted.

**Testing.** Fixture tests cover every parser, the merge and all nine argv shapes (35 → 161 tests
green). Then the whole thing was driven for real: a smoke instance launched with **both**
`CLINIC_APP_SUPPORT` *and* `CLAUDE_CONFIG_DIR` pointed at throwaway dirs — the second is the trick
worth remembering, since it isolates the *plugin* state too, so a live install/uninstall round trip
never touches the real `~/.claude`. Added a marketplace from empty (292 plugins appeared), installed
`agent-sdk-dev`, disabled it, uninstalled it, and watched the UI follow each step; `claude plugin list
--json` agreed at every one. Real config verified untouched afterwards, and `defaults read` clean.

Not verified by hand: the "Claude Code was not found" empty state (would need `claude` off PATH
entirely), and Update on a plugin that actually has a newer version.

Small trap: the first synthetic click missed Install by 5 pt because the detail card is *shorter*
before a plugin is installed — no version chip, no Installed badge. Screenshot, measure, re-click.

**Follow-up the same session:** user found the nav row too padded. It had inherited the project
header's 22 pt glyph *box*, but a 13 pt symbol only fills 13 of it — so the accent capsule was 28 pt
tall around a 17 pt label. Kept the 22 pt column (alignment) and dropped the glyph's height to 16
with 2 pt vertical padding: 28 → 21 pt, still label-aligned with the project names beneath it.

**Icon.** User asked for options, so all ten candidates were rendered to a PNG at the real 13 pt size
in both states (accent-filled and idle) with `NSImage(systemSymbolName:)` and shown through the
`show_image` MCP tool — cheaper and fairer than ten builds. User picked `storefront.fill`. Reasoning
worth keeping: the shopping glyphs (`bag`, `cart`, `basket`, `tag`) all imply purchase and nothing here
is bought, and `puzzlepiece` was wrong for a different reason — the plugin *rows* already wear it, so
the destination was wearing its own contents' icon. The screen header now matches the row that opens it.

**Padding, second pass.** User: "much less horizontal padding." The real cost was not the pill's inset
but its *interior*: the row had borrowed a project header's 12 pt disclosure column plus a 22 pt glyph
column, so the label started 62 pt from the window edge. Dropping both (18×16 glyph box, 6 pt interior)
brought the label to 36 pt and the glyph to 24. Cutting the outer inset 10 → 6 as well was a step too
far — measured by pixel column, it put the pill 4 pt left of the search field directly above it — so
the outer 10 came back: the box aligns with everything else in the sidebar, only its contents shrank.
The alignment-to-project-names argument in ADR-084 was simply wrong: this row sits *above* the toolbar
and divider, outside the outline it was aligning to.

**Padding, third pass.** 2 pt vertical read too tight once the horizontal indent was gone — the pill
looked squashed under the 30 pt search field. 4 pt gives a 24 pt row: settled between the original 28
and the over-corrected 20.

## 2026-09-08 — Tab titles follow the session name live (ADR-031 fix)

User: after Clinic or the model names a session, only the sidebar picks the name up; the tab keeps its
old one until the session is closed and reopened.

`Tab.title` was a stored copy, refreshed from `SessionStore` only inside `handle(hookEvent:)` for
`SessionStart` / `Stop` / `PostModelSwitch`. The sidebar has no such copy — it calls
`sessions.displayName(for:)` in its body, so every watcher rescan reaches it. The CLI writes its
`ai-title` record *after* the turn's `Stop` hook, so the record arrived through the watcher with no hook
behind it and the tab bar never heard about it. A manual Rename… (which only touches
`state.manualNames`) had the same hole; `set_session_title` was the one path that worked, because it
poked `tab.title` by hand as well.

Fix: delete the copy. The stored property is now `openedTitle` — the name a tab opened with — and
`title` is computed: session and replay tabs read `SessionStore` on every access, shells and
not-yet-on-disk sessions (a new session, a fork awaiting its id) fall back to `openedTitle`. Because
`SessionStore` is `@Observable`, reading it inside the computed getter registers the dependency in
whatever view body asked, so the tab chip, the window title and the status-item menu all update at the
same moment as the sidebar. `refreshTitle` and the hand write in `set_session_title` are gone; the
`Task` on those hooks still refreshes the store, only its title side-effect went away.

ADR-031 already says "names update live as the tail scan sees new title records", so this is the ADR
being honoured rather than changed. Build only — verifying the timing for real would mean a live
session waiting on the CLI's own title generation.

## 2026-09-08 — Collapsed usage panel is a snapshot (ADR-085)

User: the collapsed usage panel should carry a small snapshot of current usage. Offered three layouts
(inline meters / headline + edge bar / compact list); user picked inline meters, reset times on
hover only.

Collapsed is now one row of chips — `5h ▰▰▱▱ 47%  7d ▰▱▱▱ 45%  Fable ▰▰▰▱ 70%` — at the panel's
existing height, and the whole row is the disclosure control. Expanded is untouched. Two things
worth keeping: the percent stays secondary ink unless the limit is actually pressing (three
accent-red numbers in a row read as three alarms, which is worse than no snapshot), and
`ViewThatFits` over `UsageSnapshot.compactBars(limit:)` drops the *calmest* chip first rather than
the last one, so an exceeded scoped limit outlives a quiet session one. `compactBars` and
`shortTitle` are pure ClinicCore, so the drop order is a test.

Verified against the live endpoint at 322 pt (three chips) and 222 pt (two), plus the expanded panel.

Two build/harness traps cost most of the session:
- `xcodebuild -project Clinic.xcodeproj -scheme Clinic build` writes to **shared DerivedData**, not
  `./build`. The app everything runs from is `./build/...`, which `make build` produces via
  `-derivedDataPath build`. Three screenshots were of a stale binary before this surfaced. Always
  `make build`.
- Seeding a narrow sidebar through the argument domain (`-"NSSplitView Subview Frames main-AppWindow-1,
  SidebarNavigationSplitView" '(...)'`) is read-only going in, but the smoke instance **wrote 228 back
  into the real `com.r0adkll.clinic` domain on quit**. Restored to 322; `ClinicUsageExpanded` was
  likewise flipped to 0 and restored to 1. The ADR-077-era warning about smoke instances and shared
  UserDefaults applies to window/split geometry too, not just panel widths.

## 2026-09-08 — The PR tab could not find `gh`, and the panel got rebuilt (ADR-086, ADR-087)

User: "The PR tab doesn't seem to be working. It says to login to the gh cli, but that is logged in.
I also think we could completely re-think the design of this screen too."

**The bug was PATH, not auth.** `gh` is at `~/.nix-profile/bin/gh` here. A GUI-launched app gets
launchd's `/usr/bin:/bin:/usr/sbin:/sbin`, and `ProcessEnvironment.toolPaths` only prepended the two
Homebrew prefixes and `~/.local/bin` — so `/usr/bin/env gh` exited 127, `isAvailable()` returned
false, and the panel's single failure message told a logged-in user to log in. Proved it with a
throwaway test under `env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin`: 127 before, `.ready` after.

ADR-084 had already hit this once and answered by appending `~/.local/bin` to the constant. Nix was
the second miss, so ADR-086 stops growing the list and asks the login shell instead
(`$SHELL -l -c '/usr/bin/printenv PATH'`, once per launch, prewarmed off the main thread, 3 s
timeout, empty on failure). `printenv`, not `echo $PATH` — fish would print a space-separated list.
Login rather than interactive, because interactive can block on a prompt; the hardcoded prefixes stay
as the fallback that covers what a login shell misses (zsh `-l -c` skips `.zshrc`, which is where
`~/.local/bin` comes from — so ADR-084's entry still earns its keep).

Second half of the same bug: `isAvailable() -> Bool` collapsed "missing" and "logged out". Now
`Availability` is `.ready` / `.notInstalled(searchedPath:)` / `.notAuthenticated(stderr)`, exit 127
being the discriminator, and the panel renders each with a Retry button.

**Panel redesign (ADR-087).** Offered three directions; user picked status-first single scroll. The
judgement moved into `PullRequestStatus` in ClinicCore — tone-ordered lines, one suggested action,
`canMerge` — so the wording is a unit test, not a screenshot. The raw `mergeable`/`mergeStateStatus`/
`reviewDecision` grid is gone. Two things real data changed after the first draft: the draft line had
to be *pinned above* the tone sort (it reframes every line under it, so it cannot rank last as
neutral), and an approving review had to stop counting as an "unanswered comment" — that rule now
lives once and `PullRequestMark` calls it, which fixes the sidebar summary too.

Traps worth remembering:
- **`make build` pipes xcodebuild through `tail -20`, which swallows `error:` lines.** A failed build
  printed only "(5 failures)" and the failing task names. Run the bare `xcodebuild -project
  Clinic.xcodeproj -scheme Clinic -configuration Debug -derivedDataPath build …` and grep `error:`
  when `make build` fails; the flags are identical, so it is the same build.
- **`open -n --env …` propagates the calling shell's `PATH` to the app**, so a smoke instance does
  *not* reproduce the launchd environment by default. A first attempt at the missing-`gh` screen
  silently exercised the working path. Pass `--env PATH=/usr/bin:/bin:/usr/sbin:/sbin` explicitly
  (and `--env SHELL=/nonexistent-shell` to defeat the new login-shell layer) to get the real thing.
- Seeding a smoke instance with a PR: `CLAUDE_CONFIG_DIR=<tmp>` plus a hand-written
  `projects/<encoded-cwd>/<uuid>.jsonl` holding a `{"type":"pr-link",…}` record, and a
  `CLINIC_APP_SUPPORT=<tmp>/Clinic/state.json` whose `ownedSessions` names that uuid. Cheaper than it
  looks and gives a real PR against live `gh`. Checked `ClinicPanelWidth`/`ClinicRightPaneWidth`
  before and after — unchanged, nothing leaked into the real defaults domain this time.

## 2026-09-09 — Pull request glyph (ADR-088)

User asked for a better PR icon, pointing at "the iOS glyphs" or an icon set already in the project.

Probed what this macOS actually ships rather than guessing from memory: SF Symbols 6's
`arrow.trianglehead.{pull,merge,branch}` all resolve on macOS 15, and CodeEditSymbols (already
vendored via CodeEditSourceEditor) carries `branch`, `commit`, `checkout`, `github` — its `branch` is
the octicon two-dots-and-a-curve.

Rendered the candidates at the sizes Clinic actually draws them, in a real PRChip, on the panel's
background. That killed the obvious answer: `arrow.trianglehead.pull` is the *correct* symbol and its
redraw is real, but it only shows above ~20 pt, and every place Clinic draws a PR glyph is 13 pt.
Offered the comparison; user picked `point.topleft.down.to.point.bottomright.curvepath` — GitHub's
own shape, the only candidate that is not just "an arrow" in a chip.

Bound it once as `PullRequestMark.symbol` in ClinicCore instead of repeating a 49-character symbol
name at four call sites; the test asserts against the constant now. `merge`/`branch` still moved to
the trianglehead family — they are drawn larger and in prose, where the solid head reads.

Method note worth keeping: for any icon question, render the candidates *at the real size, in the
real container, on the real background* before deciding. The 26 pt blow-up said "trianglehead is
clearly better"; the 13 pt chip said "you cannot tell these apart". Only the second one matters.

Also: `ClinicPanelWidth` read 626 on 2026-09-08 and 761 today. Initially suspected a smoke instance,
but a second smoke run left it at 761 untouched — it was the live app being resized by the user.
Check twice before "restoring" a preference; the earlier ADR-077-era warning makes it tempting to
assume the smoke instance did it.

## 2026-09-09 — The PR glyph was the right one all along, at the wrong size (ADR-089)

User: "Lets try the arrow.trianglehead.pull, but lets make the icons larger so they appear visually
correct." That supersedes this morning's ADR-088.

The ADR-088 comparison was not wrong about what it measured — at 12 pt in a chip, the arrow really is
indistinguishable from any other small arrow. It was wrong about what was variable. Every PR glyph
inherited the point size of the text beside it (`.callout` 12, `.caption` 10, `.body` 13); nobody had
ever *chosen* a size. `arrow.trianglehead.pull` is a tall narrow shape — stroke, stub, solid head —
so at the same nominal size as `terminal` or `doc.text.magnifyingglass` it lays down much less ink
and reads smaller. That is a glyph owed optical compensation, not a glyph to reject.

Sizes now live in one table, `PRStyle.glyphSize` (chip 14, sidebar 12, header 15, status line 13,
tab strip 12), each ~2 pt over its neighbouring text. The panel tab strip compensates per kind via
`PanelPane.Kind.glyphSize` — 10 pt for the boxy glyphs, 12 for `.pr` — so the strip is optically even
rather than nominally even. Status-line glyph frame went 14 → 16 pt so the text column does not
shift. Verified at all four sites in a smoke instance.

The lesson generalises past icons: **when something looks wrong, check whether the property was ever
chosen before concluding the thing itself is wrong.** Inheriting a text style is a default, not a
decision — and yesterday's method note ("render at the real size") is only half the tool if the real
size is itself an accident.

Because `PullRequestMark.symbol` was already bound once (ADR-088's one durable idea), swapping the
symbol back was a single line.

## 2026-09-09 — GitHub renders the bodies now (ADR-090)

User: "For the comments and description we should render all of github's markdown / html (like images
and the like)."

Checked how bad it actually was before choosing an approach: across the user's real Campfire PRs,
comments carry 18 raw `<table>` blocks and 21 Markdown tables. Danger posts its whole report as raw
HTML, so Clinic was showing the reader the tags *and* the `<!-- DangerID -->` comment. That single
fact decided the design — no Markdown-only renderer can ever fix it, which ruled out
swift-markdown-ui before it was worth evaluating further.

The find that made this cheap: **`gh` returns GitHub's own rendered HTML.** `bodyHTML` over GraphQL
(or `body_html` with `Accept: application/vnd.github.full+json`) on PRs, issue comments, reviews and
review comments. No parser to write, and fidelity is exact by construction — images, raw tables,
`<details>`, alerts, task lists, emoji shortcodes, `@mentions`, issue cross-references.

Took GraphQL over REST for one reason worth remembering: **its node ids are the same ids
`gh pr view --json comments,reviews` already returns**, so merging rendered HTML into the parsed PR
is a dictionary lookup. REST's numeric ids would have forced matching on author + timestamp.

Two operational details that are easy to miss:
- **The embedded image URLs are signed and expire in ~300 s** (`X-Amz-Expires=300`). So the HTML is
  re-fetched on every refresh rather than cached; ADR-053's existing 5-minute poll happens to be
  exactly the right cadence.
- The fetch is a **separate, non-fatal call**. `bodyHTML` is optional and the panel falls back to the
  Markdown source, so a GraphQL failure cannot blank a PR that already loaded. `MarkdownText` stays
  alive as that fallback rather than being deleted.

The web view is locked down: CSP `default-src 'none'` with images allowed, scripts confined to a
per-load nonce (so only the height reporter runs), links opened in the browser and every other
navigation refused. Comment bodies are written by strangers; that is the boundary that makes
embedding them safe. Height comes from a `ResizeObserver`, not a one-shot measure, because the case
that matters is an image finishing its download.

Known cost, written into the ADR rather than discovered later: **one WKWebView per body.** Fine today
(Conversation is collapsed and lazy); if a 50-comment PR ever hurts, the fix is one document for the
whole section instead of one per comment.

Verified against the user's test PR (raw `<img>` GIF in body and comment) and Campfire #1057 (Danger
tables, cross-references, merged header).

Commit-signing trap: commits here are SSH-signed through the 1Password agent (`gpg.format=ssh`,
`commit.gpgsign=true`), and while it was locked every `git commit` failed with
`error: 1Password: failed to fill whole buffer`. When it unlocked, the ADR-089 changes were *still
staged* from the failed attempt, so `git add -A` swept them into the ADR-090 commit under a message
naming only ADR-090. Split afterwards with a backup branch (`git branch _split_backup <sha>`,
`git reset --hard <parent>`, `git checkout <backup> -- .`, peel the later change back out, commit,
then `git checkout <backup> -- .` again) — verified by `git diff <backup> HEAD` coming back empty.
Lesson: **after a signing failure, re-check what is staged before the next `git add -A`** — a failed
commit leaves the index loaded, and the next commit silently absorbs it.

## 2026-09-09 — PR panel: tabs, a files tree, and the scroll bug ADR-090 caused (ADR-091)

User reported four things: the design "is lacking", Checks and Files should be tabs, Files should use
a tree + single-file viewer "like we do on other screens" with syntax highlighting, and "the webviews
eat scrolling gestures".

The last one was a regression I shipped yesterday. `WKWebView` consumes the wheel event, so with the
pointer over any body — most of the panel — the whole panel refused to scroll. Fix is a `WKWebView`
subclass forwarding vertical scrolls to `nextResponder`; horizontal is kept so a wide `<table>` still
scrolls sideways. The direction is latched at `phase.began` and held through momentum — deciding per
event let a flick a few degrees off-axis switch owners mid-gesture and stall.

Layout is now header / pinned status / tabs (Conversation, Checks, Files). Status stays pinned rather
than becoming a tab: ADR-087 exists precisely because "is this mergeable" needed a click.

Two things I only learned by *using* the thing, not by reasoning about it:
- **The first Files render had a huge empty gap and wrapped every line.** Both were rules ADR-080 had
  already discovered and that I did not inherit by building a second scroll: content width from the
  monospaced advance (else rows wrap), and `minHeight: viewport.height` (else a two-axis ScrollView
  centres short content in the middle of the pane). If you build a new diff scroll, copy both.
- **A PR file tree needs single-child chain compression.** It holds only touched paths, so Kotlin gives
  `infra/audioplayer/api/src/commonMain/kotlin/com/…` — every level with one child, six clicks to a
  file. GitHub and VS Code both fold these. Only visible once a real multi-module PR was on screen;
  the clinic repo's own shallow paths would never have shown it.

Reuse that paid off: `FileTreeNode.build` + `FileGlyph` (ADR-081), `DiffPage.build` → `DiffRowView` +
`DiffSyntaxHighlighter` (ADR-080). `DiffFileRows` has no public init, so the one-file page goes through
`DiffPage.build(files:limit:)` — which happens to be exactly the type the highlighter takes.

Avatars came free: the ADR-090 GraphQL call just needed `author{login avatarUrl}` added, keyed by login
since a person's avatar is the same in every comment. The conversation is now a rail with avatars on
it rather than detached cards, which is what actually made it read as a thread.

## 2026-09-09 — Filter and hide the PR file list (ADR-092)

User: filter/search the files in the PR Files tab, and be able to collapse the tree.

Reused `FuzzyMatcher` (ADR-081's Quick Open matcher) rather than writing substring filtering, so
"search" means one thing across the app. Filtering swaps the tree for a flat ranked list — searching
and browsing are different acts, and the hierarchy is noise once you are typing a name. A "13 of 19"
count sits opposite the field because fuzzy matching is loose enough that the reader should see how
much it actually narrowed.

The toggle lives in a toolbar row present in *both* states, so it can never hide itself (the editor
panel's rule). With the list hidden the row shows the open file's path instead. The filter field
belongs to the list and disappears with it: a search box returning results into a hidden pane would
be a puzzle. Own key, `ClinicPRShowTree`, not the editor's — different surfaces.

**Two harness mistakes worth not repeating:**
- **`winlist | head -1` picked the user's live Clinic**, and I drove three clicks into it before
  noticing the content was the clinic repo tree rather than the Campfire PR. Nothing destructive, but
  it moved their app. Always pick the window by checking the owning pid's environment for
  `clinic-smoke` — never by position in the list. Added a loop that does this.
- **A newly-launched smoke window is not focused**, so the first click only activates it and is
  swallowed. Click the target twice, or click once to focus and then proceed.

Also: the smoke run wrote `ClinicPRShowTree=0` and `ClinicPRTreeWidth=187` into the *real*
`com.r0adkll.clinic` domain (the CLINIC_APP_SUPPORT/UserDefaults split, as always). Both were new keys
the user had never set, so I deleted them rather than restoring a value — leaving them would have
shipped the feature to them with the tree already hidden. **Check for keys a new feature introduces,
not just ones that existed before the run.**

## 2026-09-09 — Design an MCP configuration screen (ADR-093, supersedes ADR-060)

User wanted to configure "local and global" MCP servers from inside Clinic. Explored against the real
`claude mcp` CLI in a scratch `CLAUDE_CONFIG_DIR` before proposing anything; the CLI's shape decided
most of the design.

The findings that mattered: **`add` refuses to overwrite** (exit 1), so there is no edit — only
remove-then-add, with a gap and a rollback. **`mcp list` has no `--json`**, health-checks for ~3.8 s
and only sees `cwd`'s project, so it cannot back the list; reads stay on disk and the CLI is for
writes plus on-demand status. **There is no `disable`** — `.mcp.json` approval lives in
`enabled/disabledMcpjsonServers`, written only by a session prompt, so Clinic cannot offer a toggle
without breaking ADR-018. Said so on the screen rather than inventing one. **`add-json` exists**, and
since every MCP README ships a JSON snippet, paste-JSON became the headline affordance rather than a
convenience — build it before the form.

Named the vocabulary trap explicitly: two of Claude's three scopes are "local". Kept the CLI's names
so the mapping survives, subtitled each, and refused to inherit the CLI's `local` default silently.

Two deviations recorded rather than smuggled: the command preview is **redacted**, not "shown in
full" as ADR-084 promised, because an API key in full is worse; and the redaction is display-only —
the value still goes through argv and lands in `~/.claude.json` in plaintext, which the screen admits.

**Bug found on the way:** `MCPServersConfig.configFileURL` computes `configDirectory/../.claude.json`.
Correct for the default (`~/.claude` → `~/.claude.json`), wrong under `CLAUDE_CONFIG_DIR`, where the
CLI writes *inside* the directory — watched it do so. Every smoke instance has been reading the real
`~/.claude.json`, which made the sheet look right for the wrong reason. ADR-060's "sibling file" was
just mistaken; ADR-093 corrects it.

Also proposed shrinking `WindowState`'s pairwise exclusivity to `screen: Screen?` before a fourth
content mode makes it twelve `didSet` assignments — but left `editingDraft` alone, since it is
mutated through the optional (`tabs.editingDraft?.prompt = …`) and an enum payload would fight that.

Glyph is `powerplug.fill` (`network`/`terminal` are the row badges, out by ADR-084's rule;
`server.rack` mushes at 13 pt). Availability confirmed, **the at-size render comparison is still
owed** — did not pretend to have run ADR-084's ten-candidate check.

Nothing implemented. No writes to the real `~/.claude.json`; every scratch mutation reported the
scratch path.

## 2026-09-09 (later) — Build the MCP configuration screen (ADR-093)

Implemented in the order the ADR set: reader fix and paste-JSON first. `ClinicCore/MCP/MCPService`
(actor over `claude mcp`, static `arguments(for:)`), `MCPServersConfig` rewritten around the CLI's own
scope names, `MCPServersScreen` + `MCPServersModel` + `MCPServerFormSheet`, ADR-060's sheet deleted.
206 core tests green (23 new). Verified on screen in a smoke instance with a scratch
`CLAUDE_CONFIG_DIR`; the real `~/.claude.json` was byte-identical (shasum) before and after, and the
run introduced no new keys in the real defaults domain.

**Verified end to end on screen:** nav row, list grouped by scope with "Show all projects", detail
pane with masked env/header values, live `claude mcp get` health (a real HTTP 401 from Sentry rendered
as `.failed` with its issue truncated), paste-JSON → parsed row → Use → filled form, redacted command
preview, confirm sheet, and a real `add-json` writing to the scratch config. Then a full two-step
edit: the confirm sheet listed `remove` then `add-json` in order and both ran, `sentry` surviving.

**Every mutation goes through the CLI as one `add-json`**, not `-e`/`-H`/`--` argv assembly. Same code
path for the form and for a pasted snippet, and no separator subtleties to get wrong.

**Entries carry key *names* only.** `MCPServersConfig.load` never reads env or header values; the edit
path re-reads the definition from disk at the moment it needs it, so secrets never sit in an
observable model. Also: `claude mcp get` prints env values and headers in plaintext, so the health
parser keeps only the `Status:`/`Issue:` lines and truncates the issue to 200 chars — a failing HTTP
server returned an entire HTML page as its issue during testing.

**Rollback premise verified against the real CLI**, not just assumed: `remove` succeeds, a bad
`add-json` exits 1 leaving the server gone, re-adding the snapshot restores it byte-for-byte. There
is no app-level test target (ClinicCore is the only one), so the two decisions that are easy to get
wrong moved into `MCPEditRecovery` in ClinicCore and are unit-tested there — notably that a failure on
the *first* step must NOT restore, or it would add back a server that was never removed.

**Four refinements found by using it, none contradicting the ADR:**
- Command preview escaped `https:\/\/` (JSONSerialization's default). `.withoutEscapingSlashes` — the
  string is shown to a human, not just parsed.
- After a run, `health = [:]` left the detail's status box rendering *empty*, because `.task(id:)`
  does not re-fire for a selection that never changed. Added a "Not checked" branch and a forced
  re-check of the selected server.
- The project picker defaulted to "Chats", a pseudo-project with no repo and no `.mcp.json`. Now the
  first real project.
- The Name placeholder was `hardcover` — indistinguishable from a filled-in value when a server of
  that name exists. Now `my-server`.

Dropped the ADR's "keep `showingMarketplace` as a computed shim": the setter's semantics were
confusing and there were only six call sites, so `WindowState.screen` replaced them outright.

**Pre-existing break found and left alone:** `ProjectViews.swift:96` calls `OpenInMenu`, which
ADR-078 renamed. I "fixed" it before realising **my own edit had deleted the definition** — I replaced
`SidebarView.swift` from a marker to EOF and dropped 370 lines including `struct OpenInMenu`, then
grepped, found nothing, and concluded `main` was broken. Restored from HEAD and reapplied the two
intended edits. **Never anchor a whole-file rewrite on "from marker to end of file"; bound the
replacement by the next top-level declaration** (what the second attempt did).

Smoke-driving notes: synthetic clicks on an open `Menu` dismiss it without selecting — drive menus by
keyboard instead, but an `NSPopUpButton`'s arrow keys jump to first/last rather than stepping, so
click the item directly inside the *same* run. `TextEditor` ignores `keyboardSetUnicodeString`; set
the pasteboard and send ⌘V. `screencapture -l` picks the sheet once one is open — select the window
by largest area, or capture `-D 1`.

Not verified by hand: Log In / Log Out (needs a real OAuth server), Import from Claude Desktop, Reset
Approval Choices, `.mcp.json` approval pills (no project-scoped server to hand), and the rollback
branch *through the UI* (its premise and its decision logic are both tested). The `powerplug.fill`
glyph still owes ADR-084's at-size render comparison.

## 2026-09-09 (later still) — The MCP glyph, decided on evidence (ADR-093 amended)

User: *"i wonder if a 'server' icon for MCP sidebar item would be better?"* — which is exactly the
check ADR-093 had deferred, so I ran it rather than argued from memory: ten candidates rendered at the
row's real metrics (13 pt in an 18×16 box, semibold callout), unselected and accent-filled.

**My ADR reasoning had been wrong on the facts.** `server.rack` does not "mush at 13 pt" — it is the
most legible mark of the set. `powerplug.fill` is the one that collapses: at this size the prongs
merge into the body and it stops reading as a plug at all.

**The real objection only appeared in the stacked view**, which the first contact sheet did not have:
`server.rack` under `storefront.fill` twins it — same rounded box, same mass, divided interior. So I
re-rendered the candidates *in their actual adjacency*, which is the lesson worth keeping: **render
the neighbours, not just the glyph.** A single-column contact sheet cannot show an adjacency fault.

Went with `server.rack` anyway: unambiguous semantics beat a similarity that two different labels
resolve on first read. Verified in the running app, selected and unselected — in situ the awning and
the rack bands separate more cleanly than the mock suggested. Recorded the similarity in the ADR as a
live constraint: a third box-shaped destination in the pinned nav block is the trigger to revisit.

Amended ADR-093 in place rather than writing a superseding ADR, because ADR-093 had explicitly
reserved this decision ("the visual check is owed before it ships") — completing a deferred choice,
not deviating from a settled one.

Two renderer traps: `NSImage` template + `fill(using: .sourceAtop)` wipes the alpha and draws every
symbol as a solid block — use `SymbolConfiguration(paletteColors:)`. And a smoke window's origin is
not stable across relaunches, so window-local click coords go stale; prefer absolute screen points.

## 2026-09-09 (later) — Marketplace filters by what a plugin adds (ADR-094)

User: *"could we add tabs/filters for the type of 'plugins' to install. Such as Skills, Agents, Commands,
MCP, etc"* — and the first thing worth checking was whether Claude Code has such a type at all. **It does
not.** A plugin is a bundle: `superpowers` is 14 skills *and* a hook, `vercel` is 33 skills, an MCP server
and two hooks. So tabs were the wrong shape — they partition, and a plugin belongs to several kinds at
once. Chips that filter, not tabs that file.

Measured the axis before designing it rather than assuming coverage: 291 plugins in
`plugin-catalog-cache.json`, of which 237 add skills, 124 an MCP server, 57 hooks, 51 commands, 33 agents,
14 LSP servers. Every one carries a full `components` block, so the facet is real and dense — worth a
persistent bar, not a menu.

Order of the chips is the *user's* phrasing (Skills, Agents, Commands, MCP, Hooks, LSP), not the
catalogue's prevalence order, so the bar does not reshuffle when a marketplace is added.

Two details that only showed up on screen:
- **`bolt.horizontal` for Hooks is an anonymous squiggle at 13 pt.** Swapped for `bolt`, which reads
  instantly — the ADR-093 lesson again: render it in the bar with its neighbours, not on its own.
- **A selected chip whose count falls to zero must stay in the bar.** Dropping empty kinds is right, but
  dropping the one that is *doing* the filtering leaves no way to turn it off.

Smoke-driving: `CGEvent.postToPid` mouse clicks **do not activate SwiftUI buttons** — the hover highlight
appears, the action never fires (cost four rounds of screenshots today). `post(tap: .cghidEventTap)` works.
Guarded it: the helper refuses to click unless the target pid is frontmost *and* the point is inside a
window that pid owns, which is the missing check behind the 2026-09-09 misfire into the live app.
Also: the opaque-alpha bounding box of a `screencapture -l` PNG gives the exact content rect
(`x=112 y=76` of shadow padding here), so `screen_pt = (px − 112)/2 + winX, (py − 76)/2 + winY` — measuring
the shadow beats guessing it symmetric.

`ClinicCore` gained `PluginKind`, and `PluginComponents.groups` is keyed by it, so the detail pane's
"What it adds" and the filter bar cannot drift apart on names. Filter is per-run state like `query` and
`category`; nothing new is persisted (checked `defaults read com.r0adkll.clinic` after the run).

## 2026-09-09 (later still) — Automations designed on probe evidence (ADR-095)

User asked for an Automations screen: cron-schedule a prompt in a project or a chat, name it, pick from
template tiles, manage the configured ones. The screen was never the hard part — ADR-084 and ADR-093
settled that shape twice. **The hard question was what actually runs at 9 a.m.**, so I probed the CLI
with four throwaway `--bg` sessions before designing anything (all stopped, `claude rm`'d, worktree and
branch list verified clean afterwards).

**The finding the whole design rests on: Clinic's hooks fire for a `--bg` run.** A `--settings` file
pointing at a scratch script produced `SessionStart` (`source: startup`) and `Stop` with the real
`session_id`. So a scheduled run joins the state machine, the sidebar, attention, notifications, the
transcript reader and the snapshot store *for free*. An automation run **is** a background agent; the
feature is a scheduler, a saved prompt and a launcher, and the whole downstream already exists. The two
alternatives — a visible tab, or headless `claude -p` — either fire at a window nobody is watching or
throw away everything Clinic has built.

Five constraints the probes imposed, none of them documented anywhere:
- **`--bg` refuses `--session-id`** ("--bg manages the session id"). ADR-017's pre-assignment does not
  hold. But the printed short id is the full UUID's first 8 chars, so correlation is deterministic —
  parse stdout, bind the next matching `SessionStart`. Same rebind machinery ADR-063 built for forks.
- **A finished bg agent stays resident**: `status: idle, state: done`, pid alive, attachable. A daily
  automation leaks one `claude` process per run forever. Reaping is a requirement, not a nicety.
- **`--bg` accepts `-w`**, creating a *locked* worktree with the agent's cwd inside it.
- **`claude rm <id>` reaps the worktree, branch and lock too** — `claude stop` says so in its own
  output. So "fresh worktree per run" costs one CLI call, not a git dance. ADR-061 described `rm` as
  job state only; corrected.
- **`claude logs <id>` is a raw ANSI TUI replay** — 4 KB of cursor addressing for a five-word answer.
  Run output must come from the transcript `SessionStart` hands us. Reinforced the hook-based design.

**A defect fell out on the way**: `BackgroundAgent.isRunning` treats completed/failed/stopped as
terminal, but the CLI reports **`done`** with `status: idle` — so every finished agent currently reads
as running, and every automation would have looked permanently in-flight. Same shape as the
undocumented `blocked` that `needsAttention` already had to learn.

**The launchd question resolved itself once framed properly.** The user chose "in-app now, launchd
behind a preference", and I had framed that as two scheduling paths to keep honest. It isn't: launchd
is a *wake-up*, not a scheduler. A static bundled `SMAppService.agent` with `StartInterval 300` runs a
new `clinic-wake` helper that does `open -g -j -b com.r0adkll.clinic`, and the one in-app scheduler
does all the work in its normal catch-up pass. Static plist over a dynamic one in `~/Library/LaunchAgents`
because computed `StartCalendarInterval` means regenerating and re-bootstrapping on every edit and
`* * * * *` expands to sixty dicts; the price is 5-minute granularity, stated on screen. And explicit
Quit writes a suppression marker the helper checks — an app that resurrects itself four minutes after
you quit it is hostile, and that is one line of code to prevent.

**Worktree isolation follows the permission posture**, which is the tidiest thing in the design: a
`plan`-mode report automation cannot write, so it gets no worktree; an `acceptEdits` one gets a fresh
worktree per run. A run that ends with no commits and a clean tree is `claude rm`'d immediately — *a run
that changed nothing leaves nothing behind* — which is what stops "fresh worktree per run" becoming
thirty directories a month. Anything with work in it is retained and only ever offered for removal.

Also settled: templates ship as bundled JSON (adding one is data, and ADR-086's tool discovery greys out
the ones whose `gh` is missing), eight in v1 split evenly between read-only reports that structurally
cannot stall and code-touching jobs worth their worktree; run history in a sibling
`automation-runs.json` rather than `ClinicState`, per ADR-021's own consequence note; the editor is
ADR-082's composer card reused, which is what the user asked for in their first sentence and is why the
screen should read native rather than bolted on.

Glyph deliberately **reserved**, not guessed — ADR-093's lesson is to render the neighbours, and one
constraint is already known: a third box-shaped destination under `storefront.fill` and `server.rack` is
the thing to avoid, which handicaps `calendar.badge.clock` before the render starts. ⌘⌥A verified free.

## 2026-09-09 (later still) — Automations glyph: `alarm.fill`, decided at size and in adjacency

Ran ADR-093's comparison properly this time — twenty candidates at the row's real metrics (13 pt in an
18×16 box, 13 pt semibold label, 6 pt-radius pill, copied verbatim from `ScreenNavRow`), both states,
both appearances, and **stacked under `storefront.fill` and `server.rack` from the first render** rather
than after a single-column sheet had already misled the choice. Harness was a 90-line `swiftc` script
over SwiftUI `ImageRenderer` at scale 2 (real size, for judging) and scale 5 (for reading detail).

**Four candidates were excluded before rendering, on vocabulary the app has already spent** — and this
check should come before any contact sheet. `clock.arrow.circlepath` already means *recent* in Clinic:
the Diff panel's session scope and, more awkwardly, the Quick-starts pill on the very New Session screen
whose composer card the Automations editor reuses. Likewise `bolt` (ADR-094's Hooks chip),
`arrow.clockwise` (refresh), `sparkle`/`wrench` (Replay). Grepping `systemName:` across `Sources/` took
one command and killed the two glyphs I would otherwise have shortlisted first.

What only the adjacency view showed:
- **The box fault ADR-093 predicted is real.** `calendar.badge.clock` and `calendar.day.timeline.left`
  make a third rounded box under two rounded boxes and the block becomes one texture, not three
  destinations.
- **The alarm clock wins**: its two bell ears are a silhouette neither neighbour has, so it reads as a
  different kind of thing rather than a third variant of the same box.
- **`metronome` is `bolt.horizontal` all over again.** At 5× it is unmistakable and the most distinct
  silhouette in the set; at the real 13 pt it is an anonymous triangle. Judge at size — never scale a
  glyph up to admire it. The 5× sheet is for reading *why* something fails, not for choosing.

Recorded the residual cost in the ADR instead of waving it away: an alarm clock carries a mild
notification connotation and `bell.slash` is already Clinic's mute badge. Different marks, different
places, never adjacent — but if notifications ever earn a destination, that is the pairing to re-render.

**Addendum, same day — asked whether the block could be uniformly filled.** User: *"Is there a 'filled'
version of the server glyph?"* There isn't: SF Symbols gives `server.rack` no `.fill`, and `xserve`,
`xserve.raid` and `macpro.gen3.server` are all outline too. The other route to a uniform block *is*
available — drop Marketplace to outline `storefront` — so I rendered it instead of asserting, four
variants at real metrics in both appearances and states.

**It loses, and my stated hypothesis about why was right for the wrong reason.** I predicted outline
storefront would twin `server.rack` worse; what the render actually shows is more specific — ADR-093's
twin was "same rounded box, same mass, divided interior", and going all-outline makes the two share
*stroke weight* as well, the one axis that still separated them. `storefront.fill`'s solid mass against
`server.rack`'s bands is doing real work, clearest in dark mode.

The lesson worth keeping: **the mixed fill weight in that block is load-bearing, not an inconsistency.**
Anyone who "tidies" it will re-open the twin ADR-093 spent a render deciding. Recorded in ADR-095 so the
question doesn't get asked a third time.

**Correction, same day — `alarm.fill`, and the method error behind the first answer.** User chose the
fill. I had argued against it ("the ears merge, the face becomes a blob"), and **that claim was formed
on a vector re-rendered at 5× — the exact error I had just named in the `metronome` finding two
paragraphs earlier.** Judging a glyph at size means magnifying the *rasterisation*, not re-drawing the
vector larger.

So the harness gained the right technique, which is the thing to keep: render at the 2× the app really
draws at, take the `cgImage`, blit it into a context `zoom`× larger with `interpolationQuality = .none`.
What comes back is the actual pixels a 13 pt glyph gets, big enough to read.

Under that test `alarm.fill` holds: ears clearly notched off the body, face a clean knockout with
legible hands, feet intact, light and dark alike. And two arguments for it that I had missed entirely:
it is **crisper in the selected state** (outline `alarm`'s thin white stroke thins against the accent
fill; the fill's knockout face doesn't), and it **improves ADR-093's twin instead of being neutral to
it** — fill / outline / fill leaves `server.rack` as the only outline of the three, pushing it further
from `storefront.fill`. I had dismissed that rhythm as "odd" from the 5× sheet; at real pixels it is the
strongest argument for the choice.

Corrected the earlier entry in place rather than leaving a wrong record next to a right one.

## 2026-09-09 (later still) — Fixed the `done` state defect found while designing Automations

Landed the ADR-061 correction rather than leaving it in the backlog, because it is a live defect today.
`BackgroundAgent.isRunning` treated only `completed`/`failed`/`stopped` as terminal; the CLI actually
reports **`done`** with `status: idle` and the process still resident. Six user-visible consequences,
all of which had been shipping: the sidebar kept `moon.zzz.fill` on a finished agent, the row action
stayed *Attach* instead of *Open*, *Stop Detached Session* stayed on the menu, `RepoUpkeep` thought the
directory was still in use, `runningAgent(for:)` handed back a corpse, and — the expensive one —
`BackgroundAgentsService`'s backoff never engaged, so `claude agents --json --all` was spawned every
15 s forever after the first detached session instead of dropping to 60 s.

**A second hole, same root cause, that I only found by reading the caller**: `refresh()`'s announce
trigger list was `["needs_input", "blocked", "completed", "failed"]` — so ADR-061's promise that a
detached agent reaching completion posts a notification *never fired on a normal finish*. Worth the
habit: when a constant's contents turn out to be wrong, grep for every other place the same vocabulary
was hand-written. Fixed by hoisting all three sets onto `BackgroundAgent` (`terminalStates`,
`attentionStates`, `announcedStates`, the last derived from the first two minus `stopped` — a stop the
user asked for needs no telling), so running-ness and notify-ness cannot drift apart again. Same move as
`PluginComponents.groups` being keyed by `PluginKind`.

**The regression test is the CLI's verbatim payload**, captured during the probe, not a hand-written
fixture — the whole bug was that the real output does not match the documented shape, so a fixture I
wrote from the docs would have reproduced the error rather than caught it. Verified it actually bites:
swapped the old expression back in, watched it go red, restored, green. 210 tests pass; `make build`
succeeds.

**Committed, three commits, one per ADR.** The tree had been carrying *two* uncommitted features, not
one — ADR-094's marketplace filter as well as ADR-093's MCP screen — so "commit it all" was a split, not
a single commit. Checked separability rather than assuming it: `showingMarketplace` existed at HEAD only
in the four files ADR-093's set already contained, the Marketplace files never touched `window.screen`,
and the MCP files never touched `PluginKind`. Clean.

Then actually verified bisectability instead of claiming it, which is the part I nearly skipped: a
throwaway worktree at each intermediate commit with the gitignored xcframework symlinked in, `swift test`
(206 → 208 → 210, green at each) and a full `xcodebuild` at both. Both green; worktree removed.
`bb628c9` ADR-093, `840deeb` ADR-094, `04fc10f` the ADR-061 correction.

## 2026-09-09 (evening) — Automations built (ADR-095, commit 9831280)

All six backlog steps in one pass: `ClinicCore/Automations` (CronSchedule + presets, Automation/Run,
templates, launcher, run store, scheduler), the `--bg` launch path, `AutomationsModel`, the sidebar row
and ⌘⌥A, the screen with its gallery/detail and the ADR-082 composer card reused as the editor, and the
`clinic-wake` LaunchAgent behind its preference. 247 tests (was 210), app builds, smoke-run verified.

**Two things the build taught that no amount of design would have:**

- **Catch-up was 2.25 s per decision** for a week-stale `* * * * *`, because "what was the last time
  this should have run" stepped forward one fire at a time — on every wake, for every automation. The
  fix is a `lastDate(atOrBefore:)` that walks days *backwards*: O(days) whatever the expression,
  microseconds instead of seconds. Caught only because I gave the test a wall-clock bound rather than
  just asserting the answer. **Perf assertions in unit tests earn their keep when the slow path is
  proportional to something the test can make pathological.**
- **The first smoke run showed three of eight template tiles speaking raw cron.** `0 18 * * 1-5` is not
  one of the five presets, so `summary()` fell through to the expression. Fixed by phrasing weekday
  shapes ("Every weekday at 6:00 PM") *without* adding a sixth picker segment — the picker's vocabulary
  and the display vocabulary are allowed to differ, and conflating them would have been the wrong fix.
  A `noBundledTemplateShowsRawCron` test now makes the gallery's English a property of the templates.

**A design refinement worth recording:** completion is not a hook. `SessionEnd` never fires for a `--bg`
run and `Stop` is end-of-turn, so runs settle from the `claude agents` poll instead —
`BackgroundAgentsService` gained an `onRefresh` callback so one poll serves both readers. This is the
direct payoff of this morning's `done` fix; without it every run would have read as permanently
in-flight, which is exactly the bug that fix removed.

**Verification technique worth reusing:** rather than driving the UI to test the launch path, I built a
throwaway SPM package in the scratchpad depending on `Packages/ClinicCore` by path and ran the real
production code — argv, `AutomationRunner.launch`, `parseAgentId` — against the live CLI. It proved the
correlation design in production (short id `fbedf704` → session `fbedf704-e7dc-…`) in about a minute,
where a UI-driven smoke test would have needed synthetic clicks. Linking a bare `swiftc` binary against
SPM build products failed; a scratch package with a path dependency is the cheap way in.

Two Swift-6 details: the actor mutation closure in `AutomationRunStore.update` needs `@Sendable`, and
`Bundle.module` needs `resources: [.process("Resources")]` in Package.swift — the first resource
ClinicCore has shipped. Also `-ClinicScreenOnLaunch automations|marketplace|mcpServers` now lands a
smoke run straight on a screen, avoiding the synthetic-click problem entirely.

Not built, and said so in the ADR rather than left to be found: no Replay deep link from a run row, and
`keepRuns` is only enforced when auto-prune is on.

**Smoke instances share `UserDefaults` with the live app — amended ADR-038.** User asked to stop the
Claude Code credential prompt in smoke runs. The cause was not the prompt code: `CLINIC_APP_SUPPORT`
isolates state, sockets, chats and snapshots, but **`UserDefaults` is keyed by bundle id**, so a smoke
instance inherits the real app's stored usage consent (ADR-070), polls the Keychain on launch, and macOS
prompts because the smoke build's path is not in the keychain item's ACL.

`ClinicPaths.isSmokeInstance` now names the condition. The rule worth keeping: **anything that acts
outside Clinic's own container on the strength of a stored preference must check it first** — today the
usage poll and the wake agent, the latter because registering would install a real LaunchAgent pointing
at the installed app that outlives the test.

Proved the fix with the unified log rather than a screenshot, which mattered: SecurityAgent *was*
running after the fix, and a screenshot would have read as failure. The log showed the smoke pid never
called `SecItemCopyMatching` at all, and the call that woke SecurityAgent came from the **live app's**
5-minute usage poll. Attribute by pid before concluding anything from a system-wide symptom.

Side note for the dev loop: a debug build prompts for `Claude Code-credentials` on its own poll anyway,
because each build is a new binary at a DerivedData path the ACL has not seen. Different problem, same
dialog.

Also removed `ClinicPathsShim` from `AutomationWake` — it existed only to avoid importing ClinicCore,
and the smoke check made that import necessary anyway.

## 2026-09-09 (later) — The automation editor did not fit its sheet

User: *"The new automation dialog looks busted, the UI does not fit inside it."* It did not, and the
mechanism is worth keeping: **a SwiftUI sheet sizes to its content, so a child that refuses to compress
gets clipped rather than resized — and because the stack is centred, one over-wide row clips every other
row's leading text as well.** The dialog looked comprehensively broken when exactly one row was wrong.

The row: three `.fixedSize()` controls whose labels alone need ~650 pt, in a 620 pt sheet. Fixed by one
label-and-control pair per `GridRow`. A first attempt at *two* pairs per row only moved the problem —
`Grid` shares width between columns, so "Failures and stalls only" truncated while its neighbour did
not. Also swapped the prompt editor's `maxHeight` range for a fixed height: with a range it grew to fit
a long template prompt and clipped the final line halfway, so the text appeared to bleed into the chips.

**Measure before diagnosing.** The display is 1800 pt wide and the captured PNG 3600 px, so the sheet
measured 618 pt — proving `.frame(width: 620)` *was* being honoured and the content was overflowing it,
rather than the frame being ignored. Guessing would have sent me to the wrong fix.

**New smoke keys, both of which paid for themselves immediately:**
`-ClinicAutomationDraftOnLaunch <template-id|blank>` opens the editor without synthesising a click, and
`-ClinicFloatOnLaunch YES` puts every window at `.floating` and activates the app. The second exists
because two unrelated apps on this machine stole focus mid-capture and produced screenshots of *them* —
twice. A smoke run that can be photographed regardless of z-order removes a whole class of wasted round
trip.

**A real defect the screenshot exposed, unrelated to layout:** a project-scope template opened with the
target set to **Chat**, because this machine's fresh smoke profile has no projects and the gallery falls
back. A "Morning triage" prompt that says "this repository" would have run in the Chats scratch
directory and quietly been about nothing. `AutomationDraft.missingProject` now blocks Create and says
why. Worth remembering that an empty-state smoke profile surfaces fallbacks the real app hides.

## 2026-09-09 (later) — Automation editor, second pass

User: *"The spacings are inconsistent and UI elements could be bigger. Project picker could include
their icons."* All three were fair.

- **The spacings were inconsistent because nothing named them.** The sheet had accumulated 6, 8, 10, 14
  and 20 pt gaps, each locally reasonable. A private `Metrics` enum (section / row / inset / sheet /
  width / corner) makes a gap a decision instead of whatever the line above used. Cheap, and the kind
  of thing worth doing the first time a view grows past three rows.
- **Captioned sections did more than the spacing fix.** Four unlabelled blocks never said which control
  belonged to which idea; SCHEDULE and BEHAVIOUR cost two lines. Controls went to `.controlSize(.large)`.
- **A project's icon cannot go in a `Menu`.** macOS menu items render a title and a system image only,
  so `Image(nsImage:)` has nowhere to go — the picker had to become a popover. That turned out better
  anyway: 24 pt `ProjectIcon`, name, and abbreviated path, which is what actually distinguishes two
  projects whose folders share a name. Rows needed their own hover state; a list of plain buttons that
  do not light up under the pointer reads as disabled.

**Two smoke lessons.** A popover cannot be opened by a synthesised click, so it needed its own launch
key (`-ClinicAutomationPickerOnLaunch`) to be photographable at all. And the draft key was reading
`sessions.projects` synchronously at launch, before the transcript scan had found any — so every
screenshot showed the Chat fallback and I nearly "fixed" a product bug that was a harness bug. It now
awaits `initialScan`. **Seeding a smoke profile by copying the live `state.json` is the fast way to get
real projects and real icons on screen.**

## 2026-09-09 (later) — Placeholder alignment, and how to actually measure it

User: *"The placeholder text and input text on the prompt box of this dialog is not aligned at all."*
Correct. I had overlaid the placeholder on the **padded container** in a `ZStack` and nudged it with a
guessed `.padding(.top, 8)`. ADR-082 had already solved this for the New Session screen — the
placeholder rides *inside* the `TextEditor`, before any padding, offset only by the 5 pt
`NSTextContainer` line-fragment inset. **The lesson is not the 5 pt; it is that I re-derived a fix the
vault already had.** Copying the working view would have cost one grep.

**Verifying it took longer than fixing it, and the technique is the keeper.** Compare the placeholder
against the *same string typed*, and look at the ink bounding box, not just its first pixel. Two
confounds both look exactly like misalignment:
- the **focus ring** exists only in the empty state (`promptFocused` is true when the prompt is empty),
  adding ink at the card edge;
- the **caret** sits at the text origin, taller than the glyphs and ~3 px to their left.
Naively measured, the empty state therefore reads as starting higher and further left. **The tell was
the right edge of the ink box, which matched from the first measurement** — same string, same font,
same width, so a genuine offset would have moved both edges. Once the crop excluded the caret the boxes
were identical at every threshold.

**Two smoke-harness fixes this forced, both worth keeping:**
- `-ClinicFloatOnLaunch` now re-asserts level *and activation* on a loop for 20 s. A fullscreen app
  (Discord) took over its Space mid-capture and the screenshot contained no Clinic at all.
- It also **pins the window origin** to (80, 80). Smoke windows land wherever the restored frame puts
  them, so two runs photographed for comparison did not line up and cross-image pixel coordinates were
  meaningless — the instability this log already warned about, now removed rather than worked around.
- `screencapture -l <windowID>` fails here ("could not create image from window") even though
  `CGWindowListCopyWindowInfo` happily returns ids, so full-screen capture plus a pinned, floating
  window is the only reliable route on this machine.

## 2026-09-09 (late) — CI had been red for five pushes and I had not looked

User: *"Looks like we have failing CI tests."* It had been failing since the automations commit —
**five consecutive red runs that I pushed straight past.** Local `make test` green is not the same as
CI green, and the gap between them is exactly the class of bug worth catching. **Check `gh run list`
after pushing; it costs one command.**

Two distinct problems, and the interesting thing is that both were *tests asserting the wrong thing*
rather than product bugs.

**1. A test that pinned Foundation's typography.** `weekdayShapesArePhrasedNotPrinted` asserted the
rendered time as a literal, `"Every weekday at 8:30"`. `en_US_POSIX` renders `.short` as **12-hour on
this machine and 24-hour on the CI runner** — so the test was about ICU, not about the phrasing it
exists to check. Now it builds the expected time with the same formatter and is parameterised over a
12-hour and a 24-hour locale, so the difference is *covered* rather than tolerated. Confirmed the guard
is not vacuous: en_US_POSIX → "6:00 PM", en_GB → "18:00".

Note that I had already been bitten by rendering once today (the U+202F narrow no-break space) and
"fixed" it with `hasPrefix`, which merely moved the hardcoding earlier in the string. **The general rule
is: never assert a formatter's output; assert your own text and derive the formatter's part.**

`CronSchedule.summary` also had a fallback that silently changed format — it built a date from bare
hour-and-minute components, and on the nil path rendered 24-hour where the formatter renders 12-hour.
A failure there would not have looked like a failure, only like a different time format on some
machines. Now it builds a complete date and pins the formatter's calendar and time zone.

**2. A flake that was always wrong, not newly wrong.** `snapshotWritesNothingIntoTheRepository`
(ADR-080, not mine) required the file count under `.git/objects` to be *exactly* equal before and
after. Git may pack loose objects or write a commit-graph between the readings, which **lowers** the
count without anything having been added — CI saw 4 then 3. Equality was never the claim; "adds
nothing" is. Now `<=`, plus the direct form: `git cat-file -e <tree>` in the user's repo must fail.
Checked that probe distinguishes a present tree (exit 0) from an absent one, so it is not vacuous.

Also worth knowing: the red runs finished in ~1–2 min because they bail at Core tests before the
expensive Ghostty build, while a green run is ~8 min. A fast CI failure is not a cheap one.

## 2026-09-09 — Session status indicators (ADR-096)

The state dots stopped saying "state". `StateGlyph` painted `working` **and** `unread` in
`Color.accentColor` — the same colour as the selection fill under them, the active panel icons, the
selected tab chip and the drop indicator. On this machine the accent is *red*, so a working session
and a selected row were the same red. Worse, the palette meant something different on every machine,
because it is a System Settings choice.

Fixed by picking a vocabulary and writing it down (ADR-096): **motion carries "running", colour is
spent only on the states that want the user.** `working` is a 0.7 arc turning once a second;
`launching` the same arc in `.secondary`; waiting is an orange dot that breathes; `unread` blue,
`idle` grey, `exited` a hollow ring. Nothing is the accent any more, including the attached
`moon.zzz`, which went `.secondary` to match the background-agent moon beside it.

Two things I only got right because I looked:

**The working arc must take no colour of its own.** My first instinct was `Color.primary` for the
neutral spinner. That is near-black in light mode and would have vanished into a selected row's
accent fill. `AnyShapeStyle(.foreground)` inherits the row's label colour instead — the same trick
ADR-077 used for the hover actions. I checked it in a harness built around a real `List(selection:)`
rather than a hand-painted fill, because the question *is* whether SwiftUI's selection styling
reaches a Shape: it does, focused and unfocused both.

**The first pulse made the most important state the faintest.** Scale 0.68 / opacity 0.55 at the
bottom of the swing left the orange "needs you" dot smaller and dimmer than the idle dot next to it,
for half of every cycle. Shallowed to 0.85 / 0.7. A screenshot caught this; reasoning about it
would not have, because you write the numbers thinking about the *peak*.

Also flipped the precedence: `StateGlyph` switched on `unread` before `state`, so a session that had
started working again still showed the stale unread dot. Live state first now, in the menu bar too.

Method note: a throwaway SwiftUI app that `sed`s the two shape structs straight out of
`SidebarView.swift` is a cheap way to iterate on a 10 pt glyph — no seeded smoke instance, no live
session in five states. Copying the source verbatim is what makes it honest; a hand-retyped copy
would have proved nothing about what ships.

## 2026-09-09 (night) — Notification sounds: your own files, in rotation (ADR-097)

User asked for local audio files as the notification sound, round-robin over several, and a way to
test it from Preferences.

**The hard constraint is `UNNotificationSound`.** It can only name a file in the app bundle or
`~/Library/Sounds`; an arbitrary path cannot be handed to it. Copying user audio into
`~/Library/Sounds` to work around that would be Clinic writing outside its own container for a
cosmetic preference, so instead Clinic plays custom files itself (`AVAudioPlayer`) and posts the
system notification *silent*. It can always do this: it is by definition running at the moment it
posts.

**The cost is Focus**, and it is worth naming rather than discovering later: a system notification's
sound is suppressed by Do Not Disturb, an `AVAudioPlayer` is not. Kept the empty-list default
routing through the system, so the behaviour only changes for a list the user built on purpose.

**Two sound paths existed and neither was chosen by the user.** One boolean drove
`UNNotificationSound.default` on the system path and `NSSound(named: "Ping")` in-app. Both now go
through one `NotificationSoundPlayer`, which is the only thing that decides whether a notification
makes a noise; `TabStore.notify` plays nothing itself.

**Missing files fall back rather than going quiet.** A rotation entry whose file has moved is
skipped; if *every* entry is missing the caller gets `.systemDefault`. A notification nobody hears
is indistinguishable from a notification that never fired, which is the one failure this feature
must not introduce.

**Smoke method.** Seeded the list by writing the JSON straight into the real defaults domain as
`-data` hex and launching a smoke instance against it (deleted the key afterwards — `CLINIC_APP_SUPPORT`
does not isolate `UserDefaults`). Verified the rotation end-to-end by streaming the unified log
while clicking Test Notification: `chime` then `ding`, i.e. it skipped the deliberately-missing
third entry. `log show --debug` shows nothing for debug-level messages; `log stream --debug` does.

Also: `move(fromOffsets:toOffset:)` comes from SwiftUI, not the standard library, so ClinicCore had
to spell it out — first compile error of the change, and a fair reminder of where that module's
Foundation-only line sits.

## 2026-09-09 (night) — `-w` never worked, and our own hook was why (ADR-098)

"Trying to create a new session with a worktree failed." No transcript, no tab, nothing in the unified
log — the CLI had died before a session existed, which was itself the clue: the failure was upstream of
anything Clinic writes.

Reproduced by replaying the exact launch line into a scratch repo. `claude --session-id X -w probe -p …`
worked. The same command plus Clinic's own `--settings ~/Library/Application Support/Clinic/hooks.json`
failed with *"WorktreeCreate hook failed: hook succeeded but returned no worktree path"*. The difference
was one line of our own JSON.

**`WorktreeCreate` replaces `git worktree add`; it does not report it.** ADR-027 installed every event
Clinic could name on the assumption they were all notifications. For this one, registering a command hook
means *you* create the worktree and print its path. `clinic-hook` forwards and prints nothing, so from the
CLI's side we claimed the job and produced an empty answer. Every `-w` launch Clinic has ever made was
broken this way.

Removed the event (ADR-098). Re-ran the same command with an otherwise identical settings file and the
worktree appeared — and the hook log showed `SessionStart` already carrying the *worktree* path as its
`cwd`, which is the signal the `WorktreeCreate` branches in `TabStore` were reaching for anyway. So the
removal costs nothing: `SnapshotService` resolves the repo root from each event's own `cwd`.

The lesson is narrower than "test your hooks": an event list is not a menu of notifications. Two of the
CLI's hooks are *overrides*, and registering one silently converts a listener into an implementation.
`LaunchTests` now asserts `WorktreeCreate` is absent, so the next "register everything" edit fails a test
rather than a launch.

Note for the next debugging session: Clinic writes `hooks.json` at startup, so a changed hook set needs an
app restart, not just a rebuild.

## 2026-09-09 (late) — the file tree's rows were never the thing you were clicking (ADR-099)

"The touch targets/responsiveness of items in the filetree of the 'files' tab is not very good."
One cause, four symptoms. `OutlineGroup` hands its content closure a view sized to its *own* label,
so `.contentShape(Rectangle())` on a `Label` shaped the label: the hit area of `Models.swift` was
about 110 pt of a 195 pt column, and the rest of the row was dead. Directory rows had no tap
handling at all — only the 12 pt triangle. Expansion lived inside the outline view where neither the
FSEvents rebuild nor "reveal the file I just opened" could reach it. And a PR's tree arrived
collapsed, which is the worst possible default for a list containing only the files that changed.

Fixed by flattening: `FileTreeNode.rows(_:expanded:)` in ClinicCore produces `[FileTreeRow]` and the
view is a `ForEach` of `FileTreeRowView` — a `Button` whose label fills the row, with the fill and
the hit shape as the same rectangle. Flat rows are the enabling move for all four: they are what let
a row be full-width at all, and they put expansion in the model, where `open` can union in
`ancestors(of:)` and a `ScrollViewReader` can scroll to it.

**`ancestors(of:)` is every path prefix, not a walk of the node graph** — that is what makes reveal
work on ADR-091's *compressed* tree, whose folded row keeps the deepest path as its identity. Worth
remembering: a fold that renames a row is fine as long as its id stays prefix-addressable.

**macOS `List` cannot be made dense.** It inserts ~8 pt of row spacing, `listRowSpacing` is
`unavailable` on macOS, and `listRowInsets(EdgeInsets())` does not touch it — a 24 pt row drew at a
32 pt pitch. Measured 64 px vs 48 px at 2× in a throwaway harness built from the real source files
(the trick from [[clinic-smoke-instances]], and it paid for itself again — three layout questions
answered in two screenshots without seeding a session). Switched to `ScrollView` + `LazyVStack`.

**Also found while in there**, both invisible until you look: `PRFilesView.tree` rebuilt the node
tree, ran the single-child fold and rebuilt the stats dictionary *inside `body`*, with the fuzzy
filter re-ranking 300 paths twice more — on every selection and every keystroke. And
`FileTreeNode.build` ran on the main actor over a 50 000-entry index on every FSEvents burst. Both
moved: the first into `PRFilesModel`, the second into a detached task.

**Verification.** Added `-ClinicPRPaneOnLaunch files` rather than synthesising a click into the tab
strip — a smoke hook is cheaper and more honest than a coordinate. Then the one thing a screenshot
alone could not prove: a guarded synthetic click 110 pt to the *right* of the `impl` folder's name
in Campfire #1069 collapsed it. That is the gesture that did nothing before.

Keyboard navigation is deliberately still missing; it needs the tree to hold focus beside a live
terminal surface, which is its own decision (noted in ADR-099).

## 2026-09-10 — the diff scrolled badly because every row was four selectable Texts (ADR-100)

"The Diff view still feels like its not scrolling smoothly. For comparison, when viewing files in the
files tab it feels good." *Still*: [[ADR-080 Diff Panel]] had already fixed how much the panel
**built** per frame by flattening the diff to one row per line. What was left was what each visible
row **costs**, which virtualisation cannot touch.

**Measured before deciding anything.** A throwaway harness (the scratchpad trick from
[[clinic-smoke-instances]]) with `DiffScrollView` copied verbatim, a real 7,524-row patch, a
timer-driven scroll and main-thread CPU per frame. Release build, per frame at 40 pt / 80 pt:

| shape | 40 pt | 80 pt | over 16.7 ms @ 80 |
|---|---|---|---|
| today | 10.6 ms | 19.4 ms | 637/900 |
| selection only on the code `Text` | 5.7 | — | — |
| no per-row selection | 3.7 | — | — |
| one `NSTextView` | 1.7 | 2.0 | 1/900 |

**`.textSelection(.enabled)` costs ~35 µs per selectable `Text`, and every row had four of them** —
two line numbers, the marker, the code — for selection that could never span a row anyway. Moving
the modifier to the environment changes nothing; the cost is per `Text`. Pinned headers were another
~1 ms; `scrollTargetLayout`, the visibility callback and the horizontal axis were noise.

The number that decided the *shape* rather than the size of the fix: **SwiftUI's cost scales with
scroll speed** (10.6 → 19.4 as the step doubled) because it is paid per row materialised, while the
text view is flat. Trimming could reach ~5 ms; it could not make a flick free. And the comparison in
the complaint was exact — the Files pane is already an `NSTextView`.

So the body is now one text view (ADR-100), and the shipping code measures 2.2 / 2.3 / 3.4 ms at
40 / 80 / 160 pt per frame. `DiffDocument` in ClinicCore holds the text plus per-line metadata;
uniform line height makes every geometry question integer arithmetic (`y / lineHeight`), the
vertical counterpart of ADR-080's `columns × advance`.

Four things cost a round each and are worth remembering:

- **`NSTextView` sizing itself is a full-document layout.** With `isVerticallyResizable`, building a
  7,580-line page took **222 ms**; with it off and the frame set arithmetically, **14 ms**.
- **AppKit does not inset the clip view for an `NSRulerView`** (macOS 26, and `tile()` does not help
  — measured `clip.frame == scroll.frame` either way). The gutter is therefore an overlay and the
  text is inset past it with **`textContainerInset`**. A paragraph head indent is *not* equivalent:
  fragments laid out at x = 106 drew their runs shifted left, under the gutter — which looked
  exactly like a horizontal scroll offset and sent me hunting the wrong bug.
- **`drawHashMarksAndLabels(in:)`'s rect is not in the ruler's coordinates.** `rect.fill()` painted
  over the entire window — every glyph in the app vanished, including SwiftUI's. Fill `bounds`.
- **`NSString.draw(at:)` per number costs 1.8 ms a frame** at 55 visible lines; it builds a layout
  per call. One attributed string with right-aligned tab stops, drawn once, is ~0.2 ms.

Also: the highlighter now returns `[DiffToken]` (range + colour) instead of an `AttributedString`
per row, which is what a text storage wants and is cheaper across the actor hop. `DiffScrollView`,
`DiffRowView`, `DiffLineView` and the unused `DiffView` are gone; the PR panel's Files tab renders
through the same body, so there is one diff renderer in the app.

Verified: 264/264 core tests (7 new for `DiffDocument`), the real view screenshotted in a harness
built from the shipping source, and the real app on a smoke instance — working-tree scope, 19 files,
`smokeCollapseAll` at 49 ms for the lot.

## 2026-09-10 (later) — the Diff panel gives up its continuous scroll (ADR-101)

"I'm now thinking that the continuous file scrolling of the diff view might not be the best pattern.
Instead we should use the same pattern as the diff/file viewer on PRs and add a collapsable file tree
to the left and have it view one file at a time."

[[ADR-080 Diff Panel]] had considered exactly this and chosen the other branch; [[ADR-091 Pull Request Panel Tabs and Files Tree]]
then went the other way for the same question a month later. Two surfaces answering *what changed?*
in two different shapes was the real defect, so ADR-101 makes them one: `DiffBrowser` +
`DiffBrowserView` in the app target, with the PR tab and the Diff panel as thin wrappers that only
supply where the diff comes from and what to say while it is not there yet.

**The merge came first, and it was the right call to ask.** ADR-099's flat file-tree rows were sitting
unmerged on `worktree-indexed-purring-crystal`, and they are exactly the substrate this needed
(expansion in the model, full-width row targets, `FileTreeNode.rows/compress/directories`). Building
the diff tree on main's `OutlineGroup` would have shipped the hit-target bug ADR-099 had just fixed
and left two versions of the same tree to reconcile. Merged it (one conflict, in `PRFilesView`,
between their tree and ADR-100's viewer), then built on it.

**Parking someone else's work to merge.** The tree carried an unrelated, partly *staged*
notification-sounds change, and git refuses a merge with a dirty index even for files the merge does
not touch. `git stash push -- <paths>` for exactly those eleven files, merge, `git stash pop --index`,
then verified `git status --porcelain` was byte-identical to before and the restored diff matched a
patch taken beforehand. Worth doing in that order every time: the backup patch costs nothing and the
comparison is what makes "I did not lose your work" a fact rather than a hope.

**What the new shape deletes is most of what ADR-080 built.** The rail and `DiffFileSummary`; the
20,000-row line budget, `DiffPage.fileLimit`, the "Show more" footer and the row cache; per-file
collapse; and — from ADR-100's body — the in-text file headers, the click-to-collapse hit test and
the floating header. One file at a time bounds row building and highlighting by construction, so the
budget had nothing left to protect. `DiffPage` is now just the flattening, and `DiffDocument` is one
file's lines.

**One thing worth keeping in `DiffBrowser.show(_:)`**: the Diff panel reloads on every FSEvents burst,
which the PR tab never does. So the tree is rebuilt only when the *set of paths* changes, the
expansion set gains only directories that are genuinely new (a folder the reader closed stays
closed), and the selected file re-renders when its *content* changes — `rendered` holds the whole
`UnifiedDiffFile`, so a working tree moving under the reader repaints and a re-selection of an
unchanged file does not.

Verified on smoke instances: the Diff panel on working-tree scope (21 files, tree, selection via a
new `-ClinicDiffSelectFile` hook that replaces `-ClinicCollapseAllAfterLaunch`), and the PR panel's
Files tab against live PR #32 of `livewire` — 47 files, folded directory chains, first file selected.
That second one needed `-ClinicOpenPRPanelOnLaunch`, added here: the PR pane was reachable only by
clicking the footer chip, which is what drove the synthetic-click work on 2026-09-09. Seeding recipe
from [[clinic-smoke-instances]] — and note `state.json` dates are decoded with `.iso8601`, which
rejects fractional seconds, so a seeded state with microseconds silently loads as empty.

265/265 core tests; `DiffRowsTests` and `DiffDocumentTests` rewritten for the smaller types.

Follow-up the same day, from a look at the shipped panel: *"there is now a vertical divider to the
right of the turn/selection controls that bleeds into the search bar and the file title bar… another
bug is that the line numbers scroll above the file name bar."*

**Both were the same bug: an `NSRulerView` draws outside its bounds and nothing clips it.** The
"divider" was AppKit's own ruler chrome — a hairline down the *client view's* whole length, and the
client is a 128,000 pt text view — so it painted up across every header above the scroll view. The
line numbers were the same spill downward-adjusted: the topmost visible line is drawn at a *negative*
y whenever it is half scrolled (`first = floor(visible.minY / lineHeight)`), which without a clip
lands on the bar above. Fixed by doing all the drawing in `draw(_:)` without calling `super`, with
an explicit `NSBezierPath(rect: bounds).setClip()` and `clipsToBounds = true`. Worth remembering as a
rule: **a ruler view is a sibling of the clip view, so it is outside everything that clips.** It is
the same lesson as the `rect.fill()` that painted over the whole window earlier — that rect is not in
the ruler's coordinates either.

Took the headers back to the drawing board while in there (ADR-101 amended): the browser's chrome is
now a header *per column* — filter over the list, path + status + counts over the diff — with the
drag divider running the full height between them, instead of two full-width rows stacked above both
columns. That also gave the `renamed` chip somewhere to live; the tree's A/D badge cannot say it, and
it had been carried by the in-text file header this change deleted.

Verified both states of the toggle and both surfaces (Diff panel, and the PR Files tab against live
PR #32), scrolling with a guarded `CGEvent` poster — frontmost-pid and window-bounds checks from
[[clinic-smoke-instances]] — because a short file cannot reproduce a scroll bug. Deleted
`ClinicDiffShowTree` from the real defaults domain afterwards: a smoke run wrote the new key even
though its value matched the default.

Third pass the same day: *"the code can horizontally scroll to expose the padding for the line
numbers, this is kinda jarring."* True, and the arithmetic said so plainly: `textContainerInset` is
**symmetric**, and `resize()` was sizing the text view's frame with it *twice*
(`(gutterWidth + leftPadding) * 2`). The gutter's width belongs on the left only — it is what the
overlaid ruler sits on — so the second copy became a gutter-wide void past the end of the longest
line, and the reader could scroll out into it. Measured on the panel's own diff:
`columns=125, advance=7.418` gave `width=1045.2` after the fix against `1139.3` before — **94 pt of
scroll into nothing**. Now `textInset + columns × advance + trailingPadding`, with a deliberately
small 12 pt trailing margin so the longest line is not flush against the edge.

Verification worth copying: a screenshot could not settle this one, because the longest line in a
file is usually off screen, so "there is blank space on the right" looks identical whether the
content width is right or wrong. Logged `columns`, `advance` and the resulting width from `resize()`,
checked the arithmetic, then removed the probe — the rule from [[clinic-smoke-instances]] that a
screenshot proves a view renders, not that a number is right. Horizontal scrolling in the smoke
instance needed `wheel2` on the `CGEvent` scroll poster (`wheelCount: 2`), which is now in the
scratchpad tool alongside the vertical case.

Fourth pass, and the first fix made it worse: *"Its still sliding out more and now by default is not
left aligned to start with."* The width arithmetic had been right and the *shape* wrong. Four things,
in the order they matter:

- **The gutter was an overlay on top of the scrollable text**, with the text inset 106 pt to clear
  it. So the document carried a gutter-wide dead margin at its left, and scrolling sideways slid the
  code *underneath* the numbers. It is now a sibling view beside the scroll view (`DiffGutterView` in
  a `DiffBodyView` container): the code's scrollable area simply begins where the gutter ends, which
  is what an editor does and what `NSRulerView` could never give (AppKit does not inset a clip view
  for a ruler — the finding from the pass before).
- **The content width was a guess.** `columns × advance` holds only for plain ASCII; a tab, a CJK
  character or an emoji renders wider, and any line the guess underestimates extends past the
  scrollable width and *cannot be reached* — "sliding out more". Now the widest four lines (ranked by
  character count, which a monospaced font makes a good proxy) are measured with the real font and
  paragraph style. Four measurements per document, exact for any content.
- **Horizontal elasticity is off.** A sideways swipe on a diff that does not need scrolling used to
  rubber-band the code away from the numbers and spring back, which reads as a glitch in a column of
  code rather than as physics. Vertical elasticity is untouched.
- **The gutter is sized to the digits the file needs**, not a fixed 100 pt: 80 pt for two-digit line
  numbers, which is 20 pt of code back in a 380 pt panel. A fixed gutter reads as the code being
  pushed off the left edge — the likeliest thing behind "not left aligned to start with".

Lesson worth keeping: **when a fix makes it worse, the arithmetic was not the bug — the structure
was.** Two rounds went into computing the right width for a layout that should not have had the
gutter inside the scroll view at all.

Same day, closing the loop: *"Can we apply the same visual improvements to the files / editor panes.
These share similar layouts and should share or be as similar as possible for their features."*

Three panes put a list beside a detail view — Files, the PR panel's Files tab, and now the Diff panel
— and ADR-099 had already unified their *rows*. Everything around the rows had drifted: the Files
tree header had no material and a project name where the others have a filter, its detail header was
30 pt against the others' 28, its tree toggle sat mid-pane in the *detail* header, and the two seams
were different views with different clamping. Two headers of different heights side by side is
exactly what makes two columns stop reading as one pane.

`PaneChrome.swift` now holds `PaneHeader`, `TreeToggleButton`, `TreeFilterField` and
`TreeSplitHandle`, and all three browsers use them (ADR-102). The Files tree gained the inline
filter, ranked with the same `FuzzyMatcher` Quick Open uses — Quick Open stays as the keyboard path
and its button moved to the trailing actions. The toggle now lives at the pane's **top-left in both
states**, which keeps ADR-081's "it can never hide itself" and adds "it does not move when the list
opens".

Two things worth remembering:

- **A `str.replace` that does not match is a silent no-op.** The `reloadTree` I patched to cache
  `paths` for the filter was the pre-merge body; ADR-099 had rewritten it to build the tree in a
  detached task, so the edit did nothing and the filter reported `0/0` with every file present. The
  screenshot caught it; the build could not. Patch scripts now assert the anchor exists before
  replacing.
- **Driving the UI needed a click-and-type poster**, built beside the scroll one and guarded the same
  way. The first attempt typed into the *terminal*, because `screencapture -l` images start at the
  window's origin and the window sits at y=39 — window-image coordinates are not screen coordinates.
  With that fixed, "chrome" in the Files filter gives `2/174` and the two expected hits.

Cleanup afterwards: the toggle click wrote `ClinicEditorShowTree=0` into the *real* defaults domain
(`CLINIC_APP_SUPPORT` does not isolate `UserDefaults`), and `ClinicEditorTreeWidth` had moved from
293 to 230. Deleted the first (the user never set it) and restored the second.

Two follow-ups on the shared chrome (ADR-102 amended):

**The seam looked broken because it was 9 pt of layout.** `TreeSplitHandle` was a hairline centred in
a 9 pt transparent strip, so between two columns that each paint their own background sat 8 pt of the
*pane's* background — a gap with a faint line in it rather than an edge. It is now one point of
layout: a `separatorColor` line the columns meet at, with the 11 pt grab area as an overlay, which is
wider than its parent and still hit-tests (worth knowing: a SwiftUI overlay is not clipped to the
view it hangs off, so a thin control can have a fat target without taking the width).

**The Diff panel's resize was jittery because the column was not reading the drag.** The handle wrote
a live `@State`, but the column's frame read the *stored* `@AppStorage` width, which only changes on
commit — so nothing moved during the drag and the column jumped at the end. The Files panel had it
right and the port lost it. The column now reads the live value and falls back to the stored one
before the first drag.

Verified by reading the number back rather than by eye: a guarded `CGEvent` drag poster (down, twelve
moves, up — same frontmost/window guards as the scroll and type posters) moved the diff seam +60 and
`ClinicDiffTreeWidth` went 278 → 338; the Files seam +50 took `ClinicEditorTreeWidth` 213 → 263. Both
restored afterwards, along with `ClinicEditorShowTree`, which a smoke run keeps writing into the real
domain — `CLINIC_APP_SUPPORT` does not isolate `UserDefaults`, so every run that touches a pane
preference needs the check.

**Landed.** Two commits, pushed to `origin/main`:

- `f9cb056` — ADR-101 + ADR-102 (the browser and the shared chrome, plus the diff body's gutter,
  measured width and elasticity fixes).
- `eb8f23a` — the notification-sounds work (ADR-097) and the `WorktreeCreate` removal (ADR-098) that
  had been sitting uncommitted in the tree from an earlier session, committed unchanged.

`ClinicApp.swift` held hunks from both, so it was split at the hunk level (`git apply --cached` of a
filtered patch) rather than letting one commit swallow the other's work. Worth doing whenever a
shared file straddles two changes: the split is a minute's work and the history is worth more than
that. Verified before committing — 265/265 core tests and a clean app build with everything applied —
and the earlier commit was checked by inspection to hold together on its own (its `ClinicApp.swift`
references only symbols that exist at that commit).

## 2026-09-10 — File browser chrome sized to be hit (ADR-103)
User: *"The UI for the files/diff file tree (collapse/expand action, filter box, etc) are a bit too
small and difficult to see sizing wise."*

ADR-102 settled which controls the three file browsers share and where they sit; nothing had ever
sized them, so the whole chrome was still at the panel's caption scale. Wrote
[[ADR-103 File Browser Chrome Is Sized To Be Hit]] and implemented it:

- `PaneHeader` 28 → 34 pt, and `.controlSize(.small)` off both headers.
- New **`PaneIconButton`**: a 24 × 24 pt target, 14 pt glyph, hover/on fills in the same rounded
  language the rows use. Every header verb now takes it (tree toggle, Collapse All, Show Hidden,
  Quick Open, pop-out, Reveal). The old bare `Image` in a `.borderless` `Button` hit-tested as the
  glyph — the header's version of the fault ADR-099 fixed in the rows.
- Show Hidden swaps `eye`/`eye.slash` rather than only its tint.
- `TreeFilterField`: 24 pt tall, 12 pt text, focus border, `matches/total` at 11 pt — and the whole
  capsule takes the click and gives focus (a `.plain` field is only as tall as its text).
- Rows: 24 → 26 pt, name 12 → 13, chevron 9 → 10.5 in a 14 pt column, subtitle/glyph/indent up;
  selected row goes semibold at a 0.20 fill.
- `TreeSplitHandle` paints accent while hovered or dragged.
- The Diff panel's scope bar became a `PaneHeader` — it was a third bar of a third height.
- Quick Open moved to the end of the trailing group so it stops shifting when a file opens.

**Verified** by sed-ing the real `PaneChrome.swift` / `FileTreeRowView.swift` / diff accessories out
at `HEAD` and at the change into two throwaway SwiftUI apps and screenshotting them side by side
(the ADR-096 technique) — same rows, same data, before and after. Then confirmed in the real app with two smoke runs against this
worktree — the Files panel (`-ClinicOpenEditorOnLaunch` on `PaneChrome.swift`) and the Diff panel
(`-ClinicOpenDiffPanelOnLaunch -ClinicDiffScope workingTree`), the latter showing the scope bar and
the browser's two headers as one band at last. Smoke instances quit by pid-with-`clinic-smoke`-env;
the first run wrote one `NSWindow Frame main-AppWindow-1` key into the real domain, restored by hand,
and the second wrote nothing.

`screencapture` returned "could not create image from window" for ~15 minutes mid-session, for
windows it had captured minutes earlier and for plain `-R` rects too, then recovered on its own —
worth probing with `screencapture -x -R 0,0,100,100` before concluding a window is unreachable.

`swift test --package-path Packages/ClinicCore` — 265 tests pass. Build clean.

## 2026-09-10 (cont.) — Panel tabs fit the panel (ADR-104)
User: *"Can we also take a pass at improving the tabs/tab bar for the right panel?"* — and punted a
density preference to later, so ADR-103's "not doing" stands.

ADR-079 built the panel strip from `TabChip`'s metrics so both strips would read alike; the trouble is
the session tab bar spans the window and the panel strip spans a 380–520 pt column. Wrote
[[ADR-104 Panel Tabs Fit The Panel]] and implemented it:

- **`ViewThatFits`** over labelled chips → compact glyph-only chips → compact chips in a `ScrollView`.
  It falls through to the *last* candidate when none fit, which is what makes scrolling the backstop
  rather than the default. Three labelled chips need ~320 pt; six compact ones fit 320.
- **The bug the harness caught:** a chip's `maxWidth: 200` is a *cap*, but in a definite-width strip
  every chip stretches to it — three tabs measured 340 pt to `ViewThatFits` and drew 600, overflowing
  the panel. `.fixedSize(horizontal: true, vertical: false)` on the row. Invisible in the session tab
  bar, where the enclosing `ScrollView` proposes unbounded width.
- **Every chip gets a resting fill.** Before, only the selected tab was a chip and the others were
  bare glyph+label; in the compact form a glyph with no chip is just a toolbar icon.
- **`PaneIconMenu`** (ADR-103's button shape with a menu behind it) for the `+`, listing open panes as
  well as addable kinds — so it doubles as the compact strip's overflow list and never disables. The
  old one greyed itself out once all five kinds were open.
- Selected tab scrolls into view; glyphs get two sizes (`PRStyle.glyphSize.tabCompact`).
- A compact chip has no close ✕ on purpose — an ✕ over the glyph on hover puts a destructive target
  under a pointer that came to select.

**Verified** with a harness rendering the real strip source at 320/380/430/560/760 pt × 3/4/6 tabs
(this is what caught the stretch bug), then in the app at 430 pt and at the 380 pt floor.
`swift test --package-path Packages/ClinicCore` — 265 pass. Smoke runs wrote `ClinicEditorShowTree`
and `ClinicPanelWidth` into the real domain; both restored.

## 2026-09-10 (cont.) — The vault moved into the repo (ADR-105)
User: *"We've been tracking the documentation of this project in our obsidian vault. Let's move this
vault into the project so we can track it with source control."*

[[ADR-012 Process]] had pinned the vault at `~/SoftwareProjects/vaults/clinic`, so this needed
[[ADR-105 The Vault Lives In The Repo]] rather than a quiet `mv`. 104 ADRs and 1500 lines of log had
no history; now a commit can carry its own reasoning.

- `~/SoftwareProjects/vaults/clinic` → `clinic/docs`, contents unchanged, so `docs/` is the vault root
  and every wikilink still resolves. Old path removed (user's call); re-open the vault at `clinic/docs`.
- `docs/.obsidian/` gitignored — `workspace.json` alone changes on every pane you open.
- ADR-012 marked `superseded by ADR-105` with the process half left standing; Design Tree's Process
  node points at the new ADR.
- Path updates: `CLAUDE.md` (both "before changing anything" lines, plus `docs/` in Layout),
  `README.md` (a Documentation section, since the repo is public), [[Repo Layout]]'s tree.
- `project.yml` lists explicit source paths, so no target picks `docs/` up.

## 2026-09-10 (cont.) — The Images panel became a viewer (ADR-106)
User: *"The image/attachments side panel needs some UX help. When viewing images its impossible to
resize/zoom/or otherwise adjust the viewer making it difficult to inspect images"*

[[ADR-056 Session MCP Tools]] had specified the panel in one sentence ("a gallery and a lightbox")
and that is what existed: a 160 pt thumbnail grid over a fixed `.sheet` with `scaledToFit`. No zoom,
no pan, nothing resizable, no 1:1 — and `NSImage(contentsOfFile:)` called inside the view body for
every attachment on every render. Wrote [[ADR-106 The Images Panel Is A Viewer]] and implemented it:

- **List-then-detail in the shared chrome** (`PaneHeader`, `TreeToggleButton`, `TreeFilterField`,
  `TreeSplitHandle`), assembled the way `DiffBrowserView` assembles it — the fourth browser to get
  its chrome by *using* ADR-102's pieces rather than copying a header. `ImagePrefs`
  (`ClinicImagesShowList` / `ClinicImagesListWidth`), pane minimum 400 with the list and 280 without,
  `renderKey` carries the flag. ⌘⌃E generalised to "the front browser's list" (`toggleBrowserList`),
  binding identifier unchanged.
- **Zoom in device pixels per image pixel**: 100% = one file pixel on one display pixel, document
  view sized in *pixels*, `magnification = zoom / backingScale`. Fit never exceeds 100%, and re-fits
  on every `layout()` so the image follows the divider and the window. `−`/`+`/percentage menu/fit in
  a footer bar, `+ - 0 1`, double-click, ⌘/⌥-scroll about the pointer, pinch, drag-to-pan, arrows,
  ⌥↑/⌥↓ through the gallery. Nearest-neighbour past 150%.
- **Image windows** (`ImageWindowController`), one per path, opened at the image's own size — the
  ADR-081 pattern, and the actual answer to "resize the viewer".

**Four things that rendered perfectly and were wrong**, all caught in a harness built from the real
source (the [[clinic-smoke-instances]] trick), then confirmed in the app:
1. `NSScrollView.minMagnification` **defaults to 0.25**, so a fit computed at 32% was silently
   clamped to a 50%-on-Retina magnification: the image came up cropped on both axes while the readout
   said 32%. Set the limits, and *read the magnification back* instead of trusting the write.
2. `NSImage.draw` in a flipped view draws upside down — every screenshot arrived inverted.
3. **`clipsToBounds` is false by default** on a current SDK. The checkerboard painted over the matte,
   then the matte painted over the pane's headers and list — the whole panel went dark.
4. **A SwiftUI overlay over an `NSViewRepresentable` is not clickable**: the representable is a real
   `NSView` subview and AppKit's `hitTest` gives it the mouse, so the floating zoom capsule drew and
   did nothing (four clicks, no change, while a sibling list row clicked fine). It became a footer
   band — which also gives an image window the controls for free.
- **And the image moved into a `CALayer`'s contents.** Drawing it meant a 3600 × 2338 pt document
  view inside SwiftUI's layer-backed host — ~134 MB of backing store — and magnification scaled that
  rasterisation, so `imageInterpolation` could never make a zoomed screenshot crisp. Matte,
  checkerboard and outline are painted by the *scroll view* in unmagnified coordinates, so the
  squares stay a constant size on screen at any zoom.

**Verified** with a 4 × 4 hand-written PNG (hard edges prove nearest-neighbour), a 24 px icon with
transparency, a 96 px icon and a 3600 × 2338 Retina screenshot: fit, 126%, 1131%, drag-pan, the
preset menu, the pop-out window, the panel at its 400 pt and 280 pt floors, and the footer's
`ViewThatFits` dropping the file size at ~210 pt of detail column. `swift test --package-path
Packages/ClinicCore` — 265 pass. The smoke run wrote `ClinicImagesShowList` into the real defaults
domain; deleted, and `~/Library/Caches/clinic-smoke` removed.

## 2026-09-10 (cont.) — Finder's keyboard over the Images pane (ADR-107)
User: *"Can we add some keyboard shortcuts that make this more powerful, like tapping 'space bar' when
focused on an image opens a Preview style window (like finder). Enter maybe opens it into a separate
window. Cmd + C to quickly copy the image, etc"*

[[ADR-107 The Images Pane Has A Finder Keyboard]]: space → `QLPreviewPanel` (the system's own panel,
so ‹ › between images, the index sheet, Open with Preview and Escape all come free), return → the
image window, ⌘C → copy, ⌘⌫ → remove, arrows → walk the gallery, ⌘Y → Quick Look from the menu bar.

- **Quick Look is installed from `AppDelegate.beginPreviewPanelControl`** — the panel finds its
  controller by walking the responder chain, and the app delegate is the only link that is in the
  chain whichever half of the pane has focus.
- **`.onKeyPress` never delivers a command chord.** A focusable thumbnail list handled ↑↓/space/return
  and silently dropped ⌘C and ⌘⌫ — measured, by leaving a sentinel string on the clipboard and
  watching it survive. So the viewer's `NSView` is the pane's *one* keyboard (its `copy(_:)` also
  lights up Edit ▸ Copy), and clicking a row hands the keyboard to it. Arrows consequently walk the
  gallery instead of panning, superseding that half of ADR-106.
- **Focus is never taken**, since `show_image` can open the pane mid-sentence; space with the terminal
  focused still types a space (verified). ⌘Y exists precisely because ⌘⇧I → space would otherwise need
  a click in between.

**Three bugs walked into, two older than this work:**
1. `WindowState.updateNSView` re-asserts the agent surface as first responder on every re-render of
   the terminal stack (ADR-081, so focus never lands in a hidden surface) — and adding or removing an
   attachment re-renders it, so ⌘⌫ worked once and the next keystroke went to the session behind the
   panel. `TabContentView.panelHoldsKeyboard` now stops the surface taking the keyboard *out of the
   panel*. The same latent bug applied to the editor and to every browser's filter field.
2. **⌘W with an image (or file) window key closed the session tab**, putting up "Close this session?
   Claude Code is still running" — from a keystroke meant for the picture in front of you.
   `TabStore.closeFront` closes the key auxiliary window first; this is what ADR-081 already claimed.
3. Image windows shared one autosaved frame, so ADR-106's "opens at the image's own size" held for the
   first window and then handed a 96 pt icon a 1579 × 1082 frame. They cascade now.

**Verified** in a smoke instance by synthetic events (guarded on frontmost pid): row click → ↓ moves
the selection and the viewer follows → ⌘C turns a sentinel clipboard into TIFF/PNG (the agent's own
terminal footer then read "Image in clipboard") → ⌘⌫ takes the list 4 → 3 and keeps the keyboard →
space opens Quick Look with Finder's chrome → space closes it → return opens a 380 × 312 window for a
4 × 4 image → ⌘W closes just that window → space with the terminal focused opens nothing → ⌘Y opens
Quick Look with no click at all. Clipboard saved and restored around the run; smoke support dir removed;
no new defaults keys written.

## 2026-09-10 (cont.) — A design pass over the settings window (ADR-108)
User: *"The settings panel is a little unwieldy to use since it can't be re-sized. Its UI/UX leaves a
lot to be desired as well. Help me do a design / ux pass on this to improve it"*

Measured the complaint before changing anything (smoke instance, all five panes screenshotted):
`.frame(width: 560, height: 420)` on the `TabView` gave Shortcuts' ~2100 pt of content a 420 pt
viewport — **six rows of thirty-eight** — while Notifications and Diagnostics wasted half the window,
and nothing could be dragged to fix either. "General" was fourteen controls in date-added order with
no sections.

[[ADR-108 The Settings Window Is A Source List]]: a resizable source-list window; five one-word panes
(General / Sessions / Notifications / Shortcuts / Advanced) with the MCP tool switches folded into
Sessions; every caption a `Section` footer; the shortcut editor gains a filter, a pinned footer bar
and single-height rows.

**Three things worth remembering:**
1. **`LabeledContent` aligns on the first text baseline, and an `NSViewRepresentable` has none** — so
   SwiftUI used the shortcut recorder's *bottom edge* as its baseline, dropped it below the label and
   doubled every row. `.fixedSize()` and `intrinsicContentSize` do nothing about it; the fix is the
   representable's `sizeThatFits` plus an explicit `.alignmentGuide(.firstTextBaseline)`. 56 pt → 28 pt.
2. **A `Settings` scene's window cannot be zoomed or miniaturised**, whatever the style mask says.
   It reported `resizable=true`, `maxSize` unbounded — and the green button was dead. Switched to a
   `Window` scene + `.windowResizability(.contentMinSize)` + `CommandGroup(replacing: .appSettings)`
   to keep ⌘, and the app-menu item.
3. **Synthetic corner-drags do not drive NSWindow's live resize** — four rounds went into a resize
   drag that reported "dragged" and changed nothing, while a titlebar drag with the same tool moved
   the window fine. What settled it was clicking the *zoom button* (780 × 560 → 1800 × 1130). Prefer a
   button click to a drag when proving a window can resize; and prefer an in-app probe to a synthetic
   click for anything in the menu bar (the click guard rightly refuses it — `NSApp.mainMenu` answered
   `Settings…[⌘,]` directly).

**Verified**: five panes at the default size, the pane set and every section; zoom to 1800 × 1130 with
24 shortcut rows visible; the frame surviving quit → relaunch; `-ClinicPreferencesTab tools` and
`diagnostics` still resolving. `swift test --package-path Packages/ClinicCore` — 265 pass. The smoke
runs wrote `NSWindow Frame ClinicSettings`, both `NSSplitView Subview Frames …SidebarNavigationSplitView`
keys and overwrote `NSWindow Frame com_apple_SwiftUI_Settings_window` into the real defaults domain;
diffed against a snapshot taken before the work and restored key for key, and the smoke support dir
removed.

## 2026-09-10 (cont.) — Styling the settings window after System Settings (ADR-108)
User: *"This is a great start, can we update the styling to more closely match the built-in System
Settings"*

Screenshotted the real System Settings (it was already running — read-only, left alone) and matched
it rather than working from memory. Four changes, folded into [[ADR-108 The Settings Window Is A
Source List]] since nothing had shipped yet:

- **Coloured icon tiles** in the source list — white `.fill` glyph on a 20 pt rounded square with a
  `.gradient` fill. The single strongest cue; General/Notifications/Shortcuts take the colours System
  Settings gives its own General, Notifications and Keyboard.
- **An empty title bar** (`titlebarAppearsTransparent`, `titleVisibility = .hidden`, no
  `navigationTitle`) so the source list runs to the top with the traffic lights over it, and the pane
  name moves into the content as a 17 pt bold title. Shortcuts puts its filter in the same band.
- Source list 186 → **215 pt** (System Settings' is 222).
- **A 760 pt column** holding the title bar and the form together.

**Two things worth remembering:**
1. **A grouped `Form` caps and centres its own boxes past ~760 pt.** That is why a fixed-inset title
   bar above one drifts out of alignment on a wide window — the boxes move and the title does not.
   Pinning both to one column is the fix, and it holds in a zoomed window too.
2. **A `Section` footer's ideal width propagates to the scene.** One long unwrapped line of footer
   text made the `Window` scene open **1027 × 795** on a first run, ignoring `idealWidth`; the
   deferred `setContentSize` had already run by then, so it did not correct it. Bounding the column
   bounds the ideal and the window opens at 780 × 560. Suspect an unwrapped `Text` whenever a SwiftUI
   window opens wider than it was asked to.

**Verified**: all five panes at 780 × 560 against the System Settings screenshot; the title on the
boxes' left edge at 780 pt and zoomed to 1800 pt; the green button still resizing 780 × 560 →
1800 × 1130. `swift test --package-path Packages/ClinicCore` — 265 pass. Smoke defaults diffed and
restored, smoke support dir removed.

## 2026-09-10 (cont.) — Clinic's own sidebar and its own glyphs (ADR-108)
User: *"I was thinking visually that the sidebar might look more like the sidebar in the main part of
the app where it flows up and behind the window controls. Also, I'm not sure I like the visual of
those main setting icons (though they are like the system settings). Maybe we can stick more with the
glyphs we use elsewhere and put them in a container/shape that takes on the accent color."*

Both right, and the second one caught a real drift: the `.fill` symbols the System Settings tiles
wanted were **the only filled symbols in the app**. The tiles now carry Clinic's own outline glyphs
(`gear`, `terminal`, `bell`, `keyboard`, `wrench.and.screwdriver`) on an accent tint at 0.16 — the
on-state `PaneIconButton` already draws. One colour for all five; the glyph carries the meaning.
Built the solid-accent variant too and sent both side by side; solid competes with every
accent-coloured control in the pane beside it, so the tint ships.

**`.toolbar(removing: .sidebarToggle)` is what made the sidebar an inset floating panel.** A
`NavigationSplitView` only unifies its sidebar with the title bar when the window has a toolbar, and
removing the only toolbar item leaves it with none — so the sidebar became macOS 26's inset rounded
panel starting *below* the title bar, instead of the main window's flat full-height column with the
traffic lights on it. Four wrong guesses first, each plausible because the main window does them:
`titlebarAppearsTransparent`, `.windowStyle(.titleBar)`, `.navigationTitle`, and wrapping the `List`
in a `VStack` (the main window's `SidebarView` is a `VStack` around a `List`). All four removed again
after testing them one at a time — the toggle was the whole cause.

The toggle was removed in the first place on the theory that hiding the list would strand a reader
with no way back. Tested it: **the toggle follows the collapse**, sitting beside the traffic lights,
so it never could.

**Also worth remembering:** `screencapture -x -o -l` gives *exact* window pixels with no shadow
padding (checked three captures against their point sizes), so measuring alignment straight off a
screenshot is sound — the shadow-padding caveat in [[clinic-smoke-instances]] applies to captures
without `-o`.

**Verified**: all five panes at 780 × 560; the sidebar flat and full-height with the lights on it;
collapse and restore via the toggle; the pane title still on the boxes' left edge.
`swift test --package-path Packages/ClinicCore` — 265 pass.

## 2026-09-10 (cont.) — The pane's name belongs in the title bar (ADR-108)
User: *"Bug 1, on first open 'General' or the default tab doesn't display in the window menu bar.
Additionally, we should only display the section or tab name in the same bar and remove from
content"*

Both the bug and the request have one cause and one fix. The System-Settings pass had set
`window.titleVisibility = .hidden` so the window title would not collide with the pane name drawn at
the top of the content — so the title bar showed nothing, ever. Once the sidebar became a *unified*
one (the previous entry), the content's title also sat one line below the bar that should have been
carrying it, saying the same word twice.

`titleVisibility` is left alone now, `.navigationTitle(pane.title)` names the window, and no pane
draws a title of its own. `SettingsPaneTitleBar` and `SettingsPaneBody` are deleted; panes are just
their `Form` held to the column. Shortcuts' filter moved into the **toolbar** beside the pane name —
it was the only pane that needed chrome there, and a band holding one field would have been exactly
the second bar this change removes. Nine shortcut rows fit where eight did.

**Verified**: launched with no `-ClinicPreferencesTab` at all (the real default path) — title bar
reads "General" on first open, and follows the selection through clicks on Sessions and Shortcuts,
read back from `kCGWindowName`. All panes at 780 × 560 with no duplicated title.

## 2026-09-10 (cont.) — Don't paint over Liquid Glass (ADR-108)
User: *"Looks like the search bar in Shortcuts is overlapping an other one, we should use the modern
liquid glass version here"*

Exactly right, and the zoomed screenshot showed two offset capsules in the corner of the window.
**macOS 26 wraps a custom `ToolbarItem` in a Liquid Glass container of its own**, so `TreeFilterField`
— which paints its own capsule fill and border (ADR-103) — landed inside a second one. Reaching for
the house component was the wrong instinct here: the system search field *is* the glass one, and the
way to get that material right is to not draw over it. `.searchable(text:placement:.toolbar,
prompt:)` and the doubling is gone.

The one thing `TreeFilterField` carried that the system field has nowhere to put is the match count,
so it moved to the footer bar beside *Reset All* — "how much of this list am I looking at" is the one
question a filtered list cannot answer on its own.

**Also corrected a number I had been repeating:** there are **37** rebindable actions, not 38. Counted
the `ShortcutAction` cases from source rather than by eye; ADR-108 said 38 in three places and now
says 37. The live footer reading "6 of 37" is what caught it — a good argument for putting a computed
count on screen where you have to look at it.

**Verified** by synthetic click into the field and typing "new": six rows survive across File and
Session, the footer reads "6 of 37", and the field is a single capsule with the focus ring.

## 2026-09-10 (cont.) — The sidebar toolbar, sized like the nav rows (ADR-109)
User: *"Lets increase the size of the actions above the projects in the sidebar. Let's do a UI/UX
improvement pass"*

The row (Select, Collapse All, Expand All, Add Project) was ADR-077's "compact" 11 pt glyphs in
22 × 20 boxes, the smallest thing in the sidebar. It now takes the nav rows' measurements: **14 pt
glyph, 28 × 24 box, 6 pt corner, 10 pt inset**. The last of those lines Add Project up with the nav
pills and the search field.

**13 pt was the first build and it wasn't enough.** It matches the nav glyphs' *point size*, but those
are filled symbols and these are outlines, so they still looked a step lighter in the real app. Size to
visual weight, not to the number on the neighbouring view.

The pass also fixed what the screenshot showed besides size:
- **Expand All was `chevron.down`, the same glyph as every project header's disclosure chevron** a few
  points below it. Collapse All was `chevron.up.chevron.down`, the pop-up/stepper mark. They are now
  converging and diverging arrows on a line. `rectangle.compress/expand.vertical` rendered busy at
  this size.
- Select mode now shows as **latched** (accent glyph on an accent wash), not just an accent glyph.
- **The fold buttons disable when they'd do nothing**: everything already collapsed or expanded, or
  a filter typed, since folding is suspended while filtering.
- Each button uses its help text as its accessibility label, not the symbol name.

A "Projects" caption on the empty left side was reconsidered and dropped. It fails for the same reason
ADR-077 removed "Sessions": with favourites, the first section under it is Favorites.

**Verified** in a smoke instance (three seeded projects, one collapsed, empty `CLAUDE_CONFIG_DIR`):
14 pt reads at the nav glyphs' weight. Clicking Select latches it. Hovering Collapse All fills it.
Clicking Collapse All folds all four groups (read back from the smoke `state.json`), after which
Collapse All dims and Expand All stays live. The real `com.r0adkll.clinic` defaults domain was
exported before the run and matched it exactly after.

## 2026-09-10 (cont.) — A "Projects" trial, a hover that never existed, and nav tiles (ADR-110, ADR-111)
Three asks in a row: *"Let's add the "Projects" title just to see"*, *"the hover state on sessions is
not visible in dark mode (or light mode even?)"*, *"Then lets beef up the top nav items in the
sidebar"*.

**"Projects" caption: trial, not yet decided.** The toolbar now has a `.subheadline` semibold
secondary "Projects" caption, starting where the nav glyphs start. With a favourite seeded, the smoke
screenshot shows the problem ADR-109 predicted: "Favorites", in almost the same style, sits directly
under it and reads as a sub-section of Projects. Shown to the user; ADR-109's "no caption" bullet
changes only if they keep it.

**The session hover wasn't faint, it was absent.** A `.sidebar` `List` draws no hover state, and
`SessionRow.hovering` only swapped the badges for the actions. ADR-077's phrase "selection and hover
fills" had described a hover fill no one built. Fixed with a `listRowBackground` pill in `.quaternary`
(ADR-110). **Measure the system's shape, don't guess it:** a small pixel-profile tool (the first
x that differs, per scanline, across a corner) showed the selection corner at about 8 pt against the
first guess of 6. After the change both profiles agree within a pixel.

**Nav rows** now lead with the project header's 22 pt colour tile (orange / blue / purple), a 14 pt
label and a 30 pt pill with an 8 pt corner (ADR-111). Four variants were rendered in a harness; grey
tiles read as disabled next to the coloured project tiles, and a bigger bare glyph was still the
plainest row in the sidebar.

**Verified** in smoke instances, dark and then light (`-NSRequiresAquaSystemAppearance YES`), seeded
with two transcripts and a favourite. Select mode was used to get a selected row without clicking one
open, because a plain click would have run `claude --resume` on a fake session. The real defaults
domain matched its export afterwards.

## 2026-09-10 (cont.) — Nav tiles take the accent, like Settings (ADR-111 revised)
User: *"Let's try the D option for the nav rows, but make it the accent color like we did in settings"*

The per-destination colour tiles are gone. The nav rows now draw the Settings source list's tile
(`SettingsPaneIcon`, ADR-108) at the sidebar's 22 pt tile size: an accent outline glyph on a 16 %
accent wash with a 5 pt continuous corner. On the active row, whose pill is the accent, the tile turns
white on white at 22 % so it doesn't vanish. The glyphs switched to their outline forms (`storefront`,
`alarm`); that also makes the block uniform for the first time, since `server.rack.fill` doesn't exist
(ADR-095). ADR-111 was rewritten in place (renamed to *Nav Rows Wear Accent Tiles*): it was drafted
this session and never committed, and the colour-tile version is kept in its Options as the path
not taken.

This is the second time the user has turned down a per-item palette in favour of one accent (ADR-108
was the first). Default to accent-tinted tiles for any new icon container.

**Verified** in dark and light smoke instances with MCP Servers active and Marketplace hovered.
Defaults domain unchanged.

## 2026-09-10 (cont.) — "Projects" stays, and the list gets some air (ADR-109)
User: *"Add a bit more padding between the nav items and the projects bar/list. I also like the
"Projects" title so we can keep that"*

The caption trial is now a decision: ADR-109 records "Projects" as kept, reversing ADR-077's "no
caption", and notes the Favorites-under-Projects cost the user saw and accepted. The toolbar row now
has 12 pt above it instead of 4, so the Automations → Projects step goes from 30 to 38 pt
centre-to-centre, measured on smoke screenshots before and after. With the gap, the row reads as the
header of the list, not a fourth nav row. Defaults domain unchanged.

## 2026-09-10 (cont.) — Tasks: issues from every project, and sessions from issues (ADR-112..114)
User: *"Let's design and develop a "Tasks" feature, a full screen issues/task list manager through the
side bar navigation … Grill me to help build the full design"*

Four grilling rounds settled the design (35 questions). Tasks is a viewer and a launchpad, not a
tracker. It shows **issues only**, aggregated across every project, with UI word "Tasks" and model word
`WorkItem` (ADR-025 amended). A **source** (provider + host + scope) is separate from a project, and
GitHub sources come from `gh repo view` run in the project folder. The screen has three panes
(scope column | list | detail), filters are menus plus plain search, and label washes use GitHub's
own colours (the user chose them over neutral capsules). Start Session opens the composer pre-filled
with a worktree, and ⌘↩ starts one straight away. Clinic remembers each issue ↔ session link.

Where the build deviated from the grilling, and why (recorded in the ADRs):
- **Glyph `list.bullet.clipboard`, not `checklist`**: the sidebar toolbar's select-mode toggle already
  uses `checklist`, one row below.
- **Views switch with ⌃1–⌃4**: ⌘1–⌘9 are the Tabs menu's "Tab 1…9". My first grep missed them because
  they're built in a loop. This was the fallback the grilling had agreed.
- **Flat project list**: ADR-062's "project groups" are the per-project sections, so there is nothing to
  nest under.
- **List transport is paginated GraphQL, not `gh issue list`**: that command can only report a comment
  count by shipping up to 100 full comment bodies per issue (measured 73 KB for 20 issues on `cli/cli`).

Built in three commits on `feature/tasks`: the ClinicCore model and GitHub provider with fixture tests
(291 tests green), `TasksStore`, then the screen, the detail pane and the session links.

Two traps found in the smoke run:
- **The first refresh resolved nothing.** `-ClinicScreenOnLaunch tasks` shows the screen before the
  session scan has built the project list. `TasksStore.refresh` now waits for `initialScan`, and new
  projects resolve as soon as they appear.
- **The thread web view stayed blank.** The Swift 6 "nearly matches optional requirement" warning on
  `webView(_:decidePolicyFor:decisionHandler:)` means WebKit never calls the policy method. With the
  correct `@MainActor @Sendable` handler it *is* called, and ADR-090's `webView.url == nil` test then
  cancels the `loadHTMLString` load itself (the URL is already the base URL by then). Tasks allows the
  base URL explicitly. **`GitHubHTMLView` still has the mismatched signature**, so the PR panel's
  open-links-in-the-browser policy has never run. It's left as it was and reported to the user.

**Verified** in a `CLINIC_APP_SUPPORT` smoke instance against live `gh`, with four projects:
- three resolved (clinic, upload-google-play, ditto), and the non-git folder dimmed as "Not a git
  repository";
- 10 open issues, 2 assigned to the user, 1 mention;
- label washes, the thread with avatars and code blocks, and the composer pre-filled with
  `issue-265-dep0040-dep0169-deprecation-warnings`.

New smoke keys: `-ClinicScreenOnLaunch tasks`, `-ClinicTasksView`, `-ClinicTasksSelectAfterLaunch` and
`-ClinicTasksComposeOnLaunch`. The run wrote `ClinicTasksFilters` into the real defaults domain, and it
was deleted afterwards.

## 2026-09-10 (cont.) — ADR-090's link policy finally runs (ADR-115)
User: *"Lets fix the bug"*

The Tasks work found this: the PR panel's `webView(_:decidePolicyFor:decisionHandler:)` only nearly
matched WebKit's `@MainActor @Sendable` requirement, so WebKit never called it and let every navigation
through. A clicked link in a PR comment loaded inside the comment.

- **Shared policy.** Both web views now call one policy, `GitHubHTMLNavigation.decide`, with the exact
  signature.
- **Initial load.** It is recognised as an `.other` navigation to the base URL, not by `webView.url == nil`.
  That test cancels the load once the policy actually runs.
- **Anchors.** Same-document links (`#user-content-…` footnotes and heading anchors) scroll in place,
  where ADR-090 would have sent them to the browser. That departure is why this is a new ADR, not a
  silent fix.
- **No more warnings.** The build has no "nearly matches" warnings left.

**Verified** in a `CLINIC_APP_SUPPORT` + `CLAUDE_CONFIG_DIR` smoke instance with a seeded session
linked to upload-google-play#288:
- the PR's Dependabot body and its `github-actions` comment render, so the initial load passes the policy;
- the Tasks thread renders under the same code.

**Not verified:** a real click on a link. No synthetic click was run, so opening in the browser and
anchor scrolling are untested by hand. The seeded dirs were deleted afterwards. Defaults keys present
after the run (`ClinicPRShowTree`, `ClinicPanelWidth`, `ClinicTasksFilters`) were left alone: nothing
shows this run wrote them, and they may be the user's own.

## 2026-09-10 (cont.) — The PR panel speaks its service's visual language (ADR-116)
User: *"Let's take a UI/UX design improvement pass at the PR panel. We should leverage more visuals
for w/e the service is (i.e. Github, Gitlab)"*

**Mockup first.** A published mockup put today's panel beside a GitHub version and a GitLab version.
The user took all three recommendations:
- the full pass, including the service's merge box, tabs and comment boxes;
- the service glyph everywhere, not only in the panel;
- GitLab visuals ready, but no GitLab data yet.

**What was built.**
- `CodeHost` and `CheckProvider` in ClinicCore. `PullRequest` gains `labels`, `reviewRequests`,
  `commitCount`, `reviewers` and `diffstatBlocks`, and the mark gains `attentionTone`.
- `ServiceArt` in the app holds both palettes, light and dark.
- `PRPage` is rebuilt as a service strip, the forge's header, a merge box, a session-actions row,
  the forge's tab idiom and the timeline.
- `PRGlyph` puts a cut-out attention dot on the state glyph in the footer chip, the sidebar row,
  the panel tab and the Tasks linked-PR chips.
- 63 SVGs are vendored by `scripts/vendor-service-icons.sh` (Octicons, GitLab SVGs, Simple Icons,
  all pinned). 303 ClinicCore tests pass.

**Traps.**
- macOS ignores `.borderedProminent` / `.tint` on a `Menu`, so the merge split button is drawn by
  hand. The first screenshot showed it grey.
- `gh pr view` spells a GitHub App author `app/dependabot` and GraphQL spells it `dependabot`. The
  author was therefore neither labelled a bot nor given an avatar. `Author.isBot` now counts `app/`,
  and avatars match on the GraphQL spelling.
- `-AppleInterfaceStyle Light` as a launch argument doesn't change the appearance, because AppKit
  reads the global domain.

**Verified** in a `CLINIC_APP_SUPPORT` + `CLAUDE_CONFIG_DIR` smoke instance, seeded with
NVIDIA/Model-Optimizer#2382 and r0adkll/upload-google-play#288, against live `gh`, **dark
appearance only**:
- #2382 (failing, running and skipped checks, 12 comments, 2 approvals): the strip, pill and branch
  pills; the reviewer badges and diffstat; the merge box with inline Actions checks; the green split
  merge button; the tab counters and underline; the author box; and the red-dot glyph on the tab,
  footer chip and sidebar row.
- #288: the labels in their GitHub colours, the bot comment box, and no attention dot.

**Not verified:** light appearance on screen (the palette values are Primer's and Pajamas' own),
clicking the merge menu, and anything GitLab, which has no data path yet.

## 2026-09-10 (cont.) — Caffeine survives a relaunch, and can wait for agents (ADR-119)
User: *"I'm not sure the caffeine mode is always working. Also could we add a mode where it can be on
if an agent is running, maybe with some indication for it too"*.

**Diagnosis.** Clinic holds the assertion correctly: `pmset -g log` shows no idle sleep during any
span in which *Clinic caffeine mode* was held. The same log shows it ending as `ClientDied` at 19:55,
21:13 and 22:34, and each of those was a relaunch. ADR-075's *off on every launch* rule meant the Mac
went back to sleeping on its idle timer after each one. The other sleeps in the log are lid closes
(`Clamshell Sleep`), which no assertion can prevent.

**Built.**
- `CaffeineController` moved to `Caffeine.swift`. It persists `isOn` and `onlyWhileWorking` (a smoke
  instance never writes them) and holds the assertion when `isOn && (!onlyWhileWorking ||
  workingCount > 0)`.
- `workingCount` comes from a provider in `ClinicApp`: session ids of tabs in `working`, unioned
  with detached agents that are `isWorking`, re-read through `withObservationTracking`.
- `BackgroundAgent.isWorking` (ClinicCore) is `state == working` with no `waitingFor`, rather than
  `status == busy`. One new test; 304 ClinicCore tests pass.
- `CaffeineToolbarMenu`: a click toggles, the chevron opens both switches and a status line. The
  glyph is a non-template `NSImage` on a fixed 24×18 canvas.
- The status item and the View menu got the *Only While Agents Work* switch, and the status item
  shows the working count as a subtitle.

**Traps.**
- A toolbar `Menu` label drops `foregroundStyle`, so the first build drew a grey cup. This is the
  same trap as ADR-116's merge button.
- The steaming cup is 20 pt wide and the plain one 24 pt. Without the fixed canvas, the toolbar
  shifted 4 pt each time an agent started or stopped.
- A smoke window opened with `open -g` is inactive, and an inactive toolbar desaturates every item,
  the accent included. `System Events … set frontmost of (first process whose unix id is <pid>)`
  brings that one process forward; `NSRunningApplication.activate()` from a script did nothing.

**Verified** in a `CLINIC_APP_SUPPORT` + `CLAUDE_CONFIG_DIR` smoke instance with the `aaaaaaaa…`
fixture session, driving turns with `clinic-hook` against its `hook.sock`:
- With *While Agents Work* armed, there is no assertion.
- A `UserPromptSubmit` brings up *Clinic caffeine mode: an agent is working* and the accent
  steaming cup.
- A `Stop` releases the assertion and shows the accent outline cup.
- *Always* holds *Clinic caffeine mode* and shows the full cup; *off* shows the template cup.
- The live `com.r0adkll.clinic` domain gained no caffeine keys.

**Not verified:** clicking the toolbar cup and its chevron (it is the same `Menu(primaryAction:)`
pattern as Open In), the status item menu, a detached agent driving the count, and whether
`idle_prompt` clears a tab after an interrupt.

## 2026-09-10 (cont.) — Caffeine's menu: Always On or Agent Based (ADR-119 revised)
User: *"Its not very clear in the dropdown which one is selected. Also the options shown should be
Always on or Agent based"*.

**Changed.** The two independent switches (*Caffeine Mode* and *Only While Agents Work*) are now two
mutually exclusive modes, `CaffeineController.Mode` `.alwaysOn` and `.agentBased`.
- `mode` is nil while caffeine is off, so no item is checked. Choosing the checked mode turns caffeine
  off.
- The same stored keys persist, and the cup's click still toggles, back on in the last mode.
- The header over the modes says what caffeine is doing now, e.g. *Caffeine is waiting for an agent
  to work*. The toolbar menu, the menu bar item (an `NSMenuItem.sectionHeader`) and View ▸ Caffeine
  all share it.
- View ▸ Caffeine ends with *Turn Caffeine Off* / *Turn Caffeine On (mode)*, which carries the
  rebindable shortcut. That shortcut is renamed *Turn Caffeine On or Off*.

**Trap.** A SwiftUI toolbar `Menu` builds its items once per toolbar item and never refreshes them,
even when their inputs change. After choosing *Always On* from the menu, the assertion and the cup
switched, but the menu reopened with the check still on *Agent Based*. Passing the mode as a value
into the items view did not help. `.id(statusLine)` on the `Menu` did.

**Verified** in a smoke instance, with a guarded `.cghidEventTap` click (frontmost pid plus a point
inside its layer-0 window, mapped through the PNG's opaque bounding box):
- Menu screenshots of Agent Based waiting, Always On, off, and Agent Based with *1 agent working*.
- Each mode chosen from the menu, with the matching `pmset` assertion.
- Choosing the checked mode turned caffeine off, and clicking the cup brought back Always On.
- View ▸ Caffeine read through System Events (`AXMenuItemMarkChar`) had its check on the active mode.
- Turning caffeine off in the smoke instance left the live `ClinicCaffeine = 1` untouched. That value
  was written by a non-smoke run of this branch.

**Not verified:** the menu bar item's menu on screen.

## 2026-09-10 (cont.) — Task suggestions in the composer, and a chosen worktree base (ADR-117, ADR-118)
User: *"Let's pull some of the new session auto suggestions from the tasks provider(s) for the
project. Additionally, we should be able to configure the base branch that worktrees should spawn
from, with a setting to change the default branch choice"*

**Checked against the CLI first** (`claude` 2.1.268, scratch repo, `HEAD` on `feature`). Each fact
is in ADR-118:
- `-w` branches from `origin/HEAD`, not the current branch, so ADR-083's caption had been wrong since
  it shipped.
- `worktree.baseRef` is only `fresh` or `head`.
- A second `--settings` replaces the first.
- `-w <name>` adopts an existing directory at its tip.
- Adopted worktrees get no `.worktreeinclude` copy.

**What was built.**
- `WorkItemSuggestions.rank` ranks a project's open tasks: yours, then mentions and yours-filed,
  then unassigned. It leaves out anything someone else owns or that already has a session.
  `TasksStore.composerAppeared` refreshes only that project's sources, and only when they are older
  than 300 s. The composer shows a Tasks row above Recent, and a pill fills the prompt, the worktree
  name and the link (click again to unlink).
- `WorktreeBase` can be the default branch, the current branch, or a named branch.
  - `HookService` writes `hooks-worktree-{fresh,head}.json` twins.
  - A named branch goes through `GitRepository.createWorktree`: `worktree add --no-track -b
    worktree-<name>`, plus the `.worktreeinclude` copy, then `-w <name>` adopts it.
  - The composer row's caption is a base menu with *Make This the Default for `<project>`*.
    Settings → Sessions has the global default.
- 316 ClinicCore tests passed on the branch, 13 of them new: the ranking, the plan, branch parsing,
  and a real repo that builds a worktree from `develop` with an included `.env`.

**Traps.**
- A worktree-isolated session refuses compound git commands, so the scratch-repo experiments were
  run one git command per call.
- `~/Library/Caches/clinic-smoke` was live: another instance had rebound its sockets minutes before.
  This run used `clinic-nsb` instead.

**Verified** in a `CLINIC_APP_SUPPORT` smoke instance, on a shallow clone of r0adkll/upload-google-play:
- The Tasks row led with #238 and #200 (assigned to r0adkll). #269, #265 and #245, assigned to
  another maintainer, were absent.
- Clicking #238 filled the prompt and `issue-238-debug-mode-so-i-can-troubleshoot-why`, and turned
  the pill accent with a ✓.
- Send with base `origin/fix/internal-errors` created the worktree at that ref's tip (`45a454cb`),
  with no upstream, and linked the session to #238.
  - The shell line carried `-w issue-238-… --settings …/hooks-worktree-head.json`.
  - The CLI then stopped on workspace trust, expected for a never-trusted folder.
- After relaunch, #238 had left the suggestions. The base menu listed Default and Current Branch — master,
  the new local branch, Remote Branches ▸, and *Make This the Default for ugp*.
- No new keys in the live defaults domain; the smoke dir was deleted.

**Not verified:**
- A real session running inside a Clinic-created worktree: the scratch clone was untrusted. The CLI's
  adoption was checked by hand with `claude -p` instead.
- Choosing from the Remote Branches submenu, *Make This the Default*, and the Settings picker on
  screen.
- The error line under the branch field.

## 2026-09-11 — The empty screen becomes a home (ADR-120)
User: *"Let's enhance the UI/UX of the "empty" screen when no session or screen is selected.
Including some quick actions for adding projects, starting empty chats, or maybe some keyboard
shortcut suggestions. Help me design this"*

**Designed first.** Four directions went on a design canvas, drawn in the user's dark appearance with
the red accent and their real sidebar, beside a smoke-instance screenshot of the old
`ContentUnavailableView`: Launchpad, Resume, Composer, Shortcut sheet. Colours were measured from
the live window (window `#2C2B2A`, sidebar `#363636`, empty detail `#282828`). The user chose
**Resume**. A recent row **resumes** its session, and the folder drop target is **first launch
only**.

**What was built.**
- `HomeScreen.swift`: Start cards (chords read from `KeyBindings`, two by two when narrow), Needs
  you (waiting tabs in any window, then detached agents that need you), Recent (five across
  projects, `TabStore.reveal` on click), and one tip per process with *All Shortcuts…*.
- First launch (only Chats registered): a dashed drop target with *Choose Folder…*, plus New Chat,
  New Shell and *Import a Session*. The pane accepts folder drops.
- An empty roster (first scan not landed) draws nothing, so the first-launch screen never flashes.
- `ProjectFolderPicker` now backs the sidebar's add-project button too. `PreferencesView.open(_:)`
  opens Settings on a pane, or switches an open window to it.

**Verified** in `CLINIC_APP_SUPPORT` smoke instances:
- With a copy of the real `state.json`, Recent listed the five latest sessions across clinic, Chats
  and ditto, with PR marks and relative times, under the four cards and a ⇧⌘G tip.
- With an empty state and `CLAUDE_CONFIG_DIR`, the first-launch screen matched the mockup.
- The live defaults domain was unchanged, and the smoke dirs were deleted.
- `make build` and the ClinicCore (317) and GhosttyBridge (5) tests passed.

**Not verified:**
- Clicking on screen: a recent row resuming, the Needs you row (no waiting session in the smoke
  runs), a folder drop, and *All Shortcuts…* landing on the Shortcuts pane.
- The two-by-two wrap at a narrow pane.

**Follow-up, same day.** User: *"Let's center the content of this screen, and put the app logo /
title above the content too (also centered)"*. `HomeHeader` (the app icon at 72 pt, *Clinic* at
26 pt bold, then 34 pt when the user asked for a larger title) now tops both states. The Resume column is centred vertically: a `GeometryReader` gives
the scroll content a minimum height of the pane, so a short window still scrolls. *All Shortcuts…*
now uses the accent rather than the link blue. Re-verified both states in smoke instances. The
defaults domain was unchanged.

## 2026-09-11 (cont.) — The new session sheet becomes a project picker (ADR-121)

User: *"When starting a new session from the empty/new screen It is using the old new session
dialog … we could greatly improve the UI/UX of this dialog to be more aligned with other new-Stuff
UIs"*.

**Found.** The sheet (reached with no project in view: the home screen's New Session card, ⇧⌘N, the
status item) was still ADR-032's form. ADR-071 had said it would shrink to a folder picker, but it
never did. Its *Start* only opened the composer, which then asked for model, effort and worktree a
second time. The effort chosen in the sheet was thrown away.

**Built.** `NewSessionSheet` is now only a picker. It has an accent-tile header, a filter field
styled like the composer card, then Chat and projects by latest session, with real icons,
monospaced paths, and *N sessions · time*. ↑/↓/Return/Escape work, one click continues, and a
folder dropped on the sheet becomes a project. The footer has *Choose Folder…*, *Cancel* and
*Continue*. Filter matches rank name-prefix first, then name, then path. `AccentTile` and `KeyCap`
are shared from `HomeScreen.swift`. There is a new smoke key, `-ClinicNewSessionSheetOnLaunch`.

**Verified** in a `CLINIC_APP_SUPPORT` smoke instance seeded with a copy of `state.json`:
- The sheet rendered with the most recent project highlighted.
- ↓↓ moved the highlight.
- Typing filtered the list. That is how the path-match ranking problem showed up, and it is fixed.
- The defaults domain was unchanged, and the smoke dir was deleted.
- `make build` passed.

**Not verified on screen:**
- Return continuing into the composer.
- The re-ranked filter.
- Folder drop and click-to-continue.

A second round of synthetic keystrokes lost focus partway through: the smoke window was not key
when "ca" was typed, so I stopped driving input.

## 2026-09-11 (cont.) — Run configurations, designed (ADR-122)

User: *"It would be nice to have an action to "run" a project. For example, in my Campfire project
its a Kotlin multiplatform setup on Gradle that can run the android app, the desktop app (or hot
reload desktop app), or execute its iOS app. For clinic, its a macOS xcode app, etc. Can we explore
a design/feature that would allow us to run (or setup run configurations) for projects?"*

**Surveyed first.**
- **Run targets.** In Campfire and every repo under `main/`, run targets are Gradle tasks, Make
  targets, `cargo run`, npm scripts and shell scripts.
- **Checked-in run configs.** The only ones are JetBrains XML (livewire, SwatchBuckler, Campfire's
  `.idea/runConfigurations`) and one VS Code `tasks.json` (shopkeep). Livewire and shopkeep both
  have compound (two-process) runs.
- **Campfire corrections:**
  - no Compose Hot Reload plugin today;
  - Android flavors `alpha`/`beta`, so `installAlphaDebug`;
  - its iOS config is project + scheme + configuration for `app/ios/iosApp.xcodeproj`.
- **Code checks.** The bridge's `show_child_exited` carries the exit code, and
  `$SHELL -l -i -c '…; exit 3'` returned 3 under zsh and fish. `GHOSTTY_POINT_SCREEN` reaches the
  scrollback, which `visibleText` doesn't.

**Settled with the user** (four questions):
- output is a right-panel pane;
- configurations live in `.clinic/run.json`;
- all four setup paths: Claude, editor sheet, IDE import, detection;
- all three session hooks: *Fix with Claude*, MCP run tools, re-run after a turn.

**Settled by me** (in the ADR):
- runs belong to the checkout and are re-parented between panel hosts;
- ⌘R / ⌃⌘. / ⌃⌘R, because ⌘. is Stop Session;
- the trust rule: an MCP `run` only executes a command the user has run or saved from the UI;
- `run` returns at once, because of the 15 s relay timeout;
- iOS destinations are deferred to their own ADR.

No code yet; Backlog gains Milestone 9.

**Design pass, same day.** User: *"Yes, lets do a design pass now"*. A design canvas (Clinic Run
Configurations, https://claude.ai/code/artifact/e0e28790-db14-46fd-86df-41540f06164e) has eight
artboards:
- Desktop running in the Run pane;
- the Run menu;
- a failed Android build with *Fix with Claude*;
- ditto with nothing configured;
- the *Set Up with Claude* composer;
- importing livewire's six real `.run` files;
- the editor sheet;
- a states sheet.

**How it was drawn.** It reuses ADR-120's measured chrome. Metrics come from source: `PaneMetrics`
34/24, `SidePanelTabChip`, `TabChip`, `FooterToggle`, the automation sheet. I checked each artboard
as a headless-Chrome render before saving.

**ADR-122 corrected on the way:**
- Run marks now follow [[ADR-096 Session Status Indicators]]: the spinning arc for running, never
  the accent. The ADR had said "accent dot".
- ■ shows only while the *selected* configuration runs.
- The pane's status lives in the ADR-102 header band, with a failure bar under the output.

**Open:** the toolbar control, A (a named pill) or B (glyph only, like Open In).

## 2026-09-11 (cont.) — Run configurations, built (ADR-122)

User: *"I like option A, lets implement it"*. Option A is the named pill. The ADR records the
choice.

**Built:**
- **ClinicCore `Run/`:**
  - the model: `RunConfiguration` and `RunConfigurationFile`, with unknown keys round-tripped and a
    readable decode error;
  - `RunCheckout`, `RunLaunch`, `RunStatus`, `RunTrust` and `RunPrompts`;
  - a background agent wrote `RunImporter` (JetBrains XML, VS Code JSONC) and `RunDetector`
    (Make, npm, Cargo, SwiftPM, Gradle plugins, Xcode macOS schemes), plus `RunTests`.
- **App:**
  - `RunStore`, `RunViews` (the pill, the pane header, the failure bar, the placeholder and the
    shared menu items) and `RunSheets` (the editor, import and the ⌃⌘R picker);
  - the Run menu and its three chords, and *Run ▸* in the project menu;
  - four MCP tools, and the quit prompt;
  - `PanelPane.Kind.run`, the host view's header and footer around the surface, and
    `GhosttySurfaceView.screenText`.

**Found on the way:**
- **Exit codes.** On macOS libghostty runs every surface command under `/usr/bin/login`, which
  exits 0 whatever its child did, so `show_child_exited` can't report a failure. The first smoke
  run showed a failing build as *Succeeded in 1 s*. Runs now go through a `/bin/sh` wrapper that
  writes the code to a status file before it exits, trapping SIGINT with a no-op handler (not an
  ignore, which the command would inherit). The ADR's Context and Decision are corrected, and the
  bridge's `surfaceChildExited` docs now warn about this.
- **Status glyphs.** They follow ADR-096, as corrected in the design pass.
- **Background runs.** A run started by Claude, or re-run after a turn, now adds its pane without
  showing the panel or taking the keyboard.

**Verified:**
- `make build`; ClinicCore passes 375 tests (58 in `RunTests`), and GhosttyBridge's tests pass.
- Smoke instances (`CLINIC_APP_SUPPORT`, new `-ClinicRunOnLaunch`, `-ClinicRunSheetOnLaunch`,
  `-ClinicStopRunAfterLaunch`), with a throwaway demo project:
  - the pill ran, showing the arc, the clock and ■, and the pane showed its branch tag and live
    output;
  - the failing build showed ✗ *Exit 1* with the failure bar;
  - Stop left the hollow ring;
  - the editor sheet loaded the real file, and the import sheet loaded livewire's six real `.run`
    files, writing nothing;
  - the picker listed ditto's detected targets.
- No orphaned processes after quitting, and the defaults domain was unchanged. The smoke dirs are
  deleted.

**Not verified:**
- Menus opened from the toolbar or the menu bar.
- *Fix with Claude*, the MCP tools, re-run after a turn.
- Two-window hosting, the project menu's *Run ▸*, and the off-screen notification.

## 2026-09-11 (cont.) — Toolbar choices open in popovers (ADR-123)

User: *"the popup window for the run configurations when clicking the arrow in the menu bar (and
also for the caffeine and open with popups) are floating misaligned, vs having a proper caret as
part of the popup window like the notifications one. Can we fix / align these popups?"*

**Built:**
- `ToolbarSplitButton`: a button, a divider, and a chevron that opens a `.popover(arrowEdge:
  .bottom)`, which is the bell's construction.
- `PopoverMenu` rows (check column, icon, title, subtitle, trailing fact, accent highlight under
  the pointer). Caffeine, Open In and the Run pill use them.
- The Run menu is now one `runMenuEntries` list, rendered by both the popover and the menu bar's
  native Run menu.
- The `OpenInPickerRow` and the caffeine `.id` workaround are removed.

**Found on the way.** Once the controls were plain buttons, macOS 26 drew New Session through Run
as one glass capsule. Things tried:
- `ToolbarSpacer(.fixed)` did nothing, both inside `if #available` and in a macOS-26-typed toolbar
  block.
- A throwaway toolbar harness app never got a window from the sandbox, so I tested in the app
  itself.
- What worked: `.sharedBackgroundVisibility(.hidden)` and a 36 pt `.glassEffect` capsule drawn
  inside each control. That gives five separate capsules, and none empty when no tab is selected.

**Verified** in `CLINIC_APP_SUPPORT` smoke instances, using the new
`-ClinicToolbarPopoverOnLaunch run|caffeine|openIn`:
- All three popovers opened with the caret on their own chevron: Run showed its state and a
  detected `make build`, caffeine its status line and a check, Open In its app icons in colour.
- The full toolbar had five capsules with a tab open, and three on the home screen.
- `make build` passed, and the defaults domain was unchanged.

**Not verified:** clicking rows in the popovers, and hover highlights. Nothing can drive a click
here without risking the live app.

## 2026-09-11 (cont.) — Runs get a device ready (ADR-124)

User: *"one thing I noticed with AI configured Android run configurations is that it doesn't take
into consideration active device or emulator setups. If we are trying to replicate the environment
from Android Studio (for example) then it needs to boot an emulator if no device is connected to be
effective"*

**Settled with the user:** a device capsule in the toolbar, as in Android Studio, covering Android
and the iOS Simulator.

**Built:**
- **`device` field.** `"device": "android" | "ios"` on a configuration. Detection and import infer
  it from the command; the editor has a picker; the set-up prompt tells Claude to use it and not
  to boot emulators in the command.
- **ClinicCore `RunDevices.swift`.** It locates the SDK (`local.properties`, then `ANDROID_HOME`,
  then `~/Library/Android/sdk`). It parses `adb devices -l`, `-list-avds`, `emu avd name` and
  `simctl list -j`. It picks a default device, and prepares one: a detached `emulator -avd`, then
  polling for the AVD's serial and `sys.boot_completed`, or `simctl bootstatus -b` and
  `open -a Simulator`.
- **App.** `RunDeviceStore` keeps a choice per project and platform in `state.json`, and shares
  one boot between runs that need it. `Run` gains a preparing step (spinner, message, Cancel), a
  `problem` with Try Again, and a device chip in the pane header.
- **Toolbar and tools.** The device capsule and its popover sit between Run and Open In. The MCP
  tools report devices and preparing steps.

**Verified:**
- ClinicCore passes 383 tests (8 new in `RunDeviceTests`), and `make build` passed.
- On real hardware, through a throwaway opt-in test (deleted afterwards): *Pixel 10 Pro Fold* booted
  in 12 s with `ANDROID_SERIAL=emulator-5554`, and was listed as running. An iOS simulator booted
  and returned its UDID. Both were shut down after.
- That check caught the default simulator being *iPhone 16e*, because names sorted alphabetically.
  Simulators now sort newest model first.

**Not verified:** the app end to end. The display went to sleep mid-session: `screencapture`
returned black, and libghostty cannot create a surface without a display (`ghostty_surface_new
failed`), so the smoke instance never got a tab. The defaults domain was unchanged, and the smoke
dirs are deleted.

**Follow-up, same day.** User: *"Looks like there is a persistent space in the bar when a device is
configured / removed from a run configuration. There was also a space when no device was configured
initially"*.

**The rule, learned twice.** SwiftUI settles a toolbar's *items* on the first build.
- An item whose content became empty kept its width, which is the gap the user saw.
- Moving the condition up, so the item itself was conditional, was worse: an item that did not
  exist on the first build never appeared at all — the device capsule stayed missing even with an
  Android configuration selected.
- What works: **one item for everything that comes and goes** (caffeine, Run, the device capsules,
  Open In) as an `HStack`, with the glass drawn per control inside it. Items: start buttons, that
  row, the bell.

**Verified** in a smoke instance, switching the selected configuration with a new
`-ClinicSelectRunAfterLaunch <id>[,<id>…]` key:
- Android selected: the capsule reads *Pixel 10 Pro Fold*.
- Switched to Desktop: the capsule goes and the row closes up, no gap.
- Switched back: it returns.
- The home screen shows new/shell, caffeine and the bell, with nothing between them.
- `make build` passed and the defaults domain was unchanged.

## 2026-09-11 (cont.) — The icon picker browses every symbol (ADR-125)

User, after Claude wrote Campfire's configurations: *"some added icons that are not available (or
were not linked to existing) icons in the configuration editor. Can we add more options there (or
some kind of glyph browser for options that can't all fit in the UI)"*

**Two faults, one cause — Claude writes `run.json`, so the icon is whatever it reached for:**
- a real symbol outside the editor's fifteen showed as nothing selected, and picking any icon would
  have thrown it away;
- a name that is not a symbol (`android.robot`) drew an empty square in the toolbar, the menus and
  the pane.

**Built:**
- **A fallback.** `RunConfiguration.uiSymbol` draws the play glyph for a name this Mac lacks,
  everywhere an icon appears.
- **The editor** leads with the configuration's own icon, then 23 quick picks, then *Browse
  Symbols…*, and names an unknown symbol in a warning below.
- **A browser** over the system's own catalogue (`CoreGlyphs.bundle`, which Clinic can read because
  it is not sandboxed): search across names and the system's search terms (so *debug* finds
  `ladybug`), a category menu, the SF Symbols app's own order, and a field for an exact name that
  says when the name is not a symbol. 7,266 of 9,184 symbols, after dropping Apple's 605 restricted
  marks and the localized and right-to-left variants.
- **The set-up prompt** now tells Claude that `icon` must be a real SF Symbol name.

**Found on the way.** Sorting alphabetically opened the browser on a wall of digit glyphs
(`0.circle`…). `symbol_order.plist` is the order the SF Symbols app shows, and it starts with
sharing.

**Where it lives.** `SymbolCatalog` (ClinicCore) holds the parsing, ordering and search, so it is
testable; only `exists`/`resolved` (`NSImage(systemSymbolName:)`) and the browser view are in the
app. If a future macOS moves the bundle, the suggested names stand in and typing still works.

**Verified** in a smoke instance with a configuration whose icon is `android.robot`:
- the editor showed the play glyph, the quick picks and the full warning;
- the browser opened on *Search 7,266 symbols* in the system's order, with the name field showing
  `android.robot` and *This Mac has no symbol by that name*, and *Choose* refused;
- ClinicCore passes 388 tests (5 new in `SymbolCatalogTests`, one of which reads the real catalogue
  and skips itself where the bundle is absent); `make build` passed.
- The defaults domain was unchanged and the smoke dirs are deleted.

**Not verified:** typing in the search field or clicking a symbol (no synthetic input this session).
New smoke key: `-ClinicBrowseIconOnLaunch YES`.

**Follow-up, same day.** User: *"should we add a toggle (or dropdown if more than 2 options) for
filled vs. outlined?"* Yes: `SymbolCatalog.variants(of:)` builds a symbol's family — plain, filled,
and the same in a circle or a square — and `SymbolVariantControl` shows a *Filled* checkbox for two
ways, a menu for more, and nothing for one. It sits beside the icon in the editor and in the
browser's footer.

- The fill pairs come from the system's `nofill_to_fill.strings`, since a filled name is not always
  `name + ".fill"` (`video.badge.checkmark` → `video.fill.badge.checkmark`).
- `.slash` stays part of the subject, so `wifi.slash` never offers plain `wifi`.

**Verified**: `hammer` showed the menu reading *Plain* (four ways), `globe` the *Filled* checkbox,
and the browser's footer carried the same control beside the name field. ClinicCore passes 389
tests; `make build` passed; defaults unchanged and the smoke dir deleted.

**Second follow-up, same day.** User: *"the grid of symbols display all styles which feels like more
than it needs to be (my original supposition with the toggle was to change the styles displayed
here)… Now the cancel/confirm buttons are squished, so we may need to expand this dialog (or make
resizable)"*

- **The grid lists subjects now**, one cell per family: 7,266 drawings collapse to 4,184. The style
  control in the footer decides how they are all drawn and what *Choose* returns, which is what the
  toggle was for in the first place. A subject this Mac cannot draw in the chosen style keeps its
  plain form.
- **The sheet is 820 pt and resizable** (`minWidth`/`idealWidth`/`maxWidth`), so the buttons have
  room. Sheets ignore the ideal size, so the minimum is what opens.
- **Caught in the screenshot:** two identical play glyphs in the grid. `family(of:)` stripped the
  trailing `.square` from `square.and.arrow.up.on.square`, inventing a name nothing draws, so those
  cells fell back to the play glyph. An enclosure is only an enclosure when what is left is itself a
  symbol. A test over the real catalogue now asserts every family is a symbol in its own right.

**Verified**: the grid shows no fill/outline duplicates and no fallback glyphs; the footer fits the
name field, the style menu and both buttons. ClinicCore passes 390 tests; `make build` passed;
defaults unchanged and the smoke dir deleted.

**Third follow-up, same day.** User: *"Lets use a run config's symbol in the menu bar pill instead
of the run icon when its set"*

- The toolbar pill now draws the selected configuration's icon at rest, through the same `uiSymbol`
  fallback, so an unknown or absent name still shows `▶`. It is one call: `RunStatusGlyph(run:
  idleSymbol: config.uiSymbol)` — status keeps priority, so a running run is still the spinning arc
  and a finished one ✓ / ✗ / a hollow ring (ADR-096). Recorded as an amendment in ADR-125, with
  ADR-122's toolbar button pointing at it.

**Verified** in a smoke instance over a throwaway `.clinic/run.json`: the pill read `🔨 Clinic` for
a configuration with `"icon": "hammer"`, `▶ No Icon` for one without, and while the iconed one ran
it showed the arc, `0:26` and the stop button. `make build` passed; the temporary `run.json` and the
smoke dir are deleted and `com.r0adkll.clinic` is byte-identical to before the run.

**Fourth follow-up, same day.** User: *"Let's set the run placeholder text to just "Run..." and when
the user clicks on it it should just open the edit configuration dialog instead of the quick search
panel. The "setup with claude" button could use some pizzaz with an icon too"*

- The empty pill reads *▶ Run…*, and its click opens the editor sheet instead of the picker — a
  chooser with nothing to choose was the wrong answer to *I want to set this up*. The chevron still
  opens the popover, so detection, import and Claude are unchanged, and ⌃⌘R still picks.
- The editor's empty state now leads with a prominent `✨ Set Up with Claude…`; it was the one place
  the action was a plain text button with no sparkles.
- Recorded as [[ADR-126 An Unconfigured Run Pill Opens The Editor]], linked from the design tree,
  with ADR-122's toolbar line pointing at it.

**Verified** in a smoke instance over a project with no `run.json`: the pill read *▶ Run…* and the
editor sheet opened on *No configurations yet* with the sparkles button. `make build` passed; the
smoke dir is deleted and `com.r0adkll.clinic` is byte-identical to before the run.

- **Follow-up:** the empty pill is now only as wide as *Run…* reads (no fixed width; the configured
  one keeps its 196 pt so a name and clock never shuffle the toolbar). A first attempt at a fixed
  74 pt truncated it to *Ru…* in the screenshot. Recorded in ADR-126.

**Verified** live, with the smoke instance activated so its two-second `run.json` poll runs
(`pollFiles` is guarded by `NSApp.isActive`, which is why a backgrounded smoke instance never sees
the file appear): writing `.clinic/run.json` grew the pill to *🔨 Clinic* and deleting it shrank it
back, with the capsules either side re-flowing and no leftover gap — the failure mode from the
device capsule on 2026-09-11. Defaults unchanged, smoke dir and temporary `run.json` deleted.

## 2026-09-11 (cont.) — Clinic's own run configurations

*Set Up with Claude…* over this repo wrote `.clinic/run.json`: **Clinic** (default), **Build**,
**Tests**, **Core Tests**, **Build GhosttyKit** and **Release**. Nothing has a `device`; this repo
builds only the macOS app.

- **Clinic runs the executable, not `open`.** `open` returns at once, so the run would end
  *Succeeded* while the app was still starting. Running `Clinic.app/Contents/MacOS/Clinic` keeps
  the app as the run's process, so its output lands in the pane and Stop quits it.
- **The dev instance gets `CLINIC_APP_SUPPORT=$HOME/Library/Caches/clinic-dev`**, set inside the
  command so fish expands `$HOME` (`env` values are passed literally). A run always happens inside
  a live Clinic, and a second instance on the default folder takes over its `hook.sock` and
  `mcp.sock`. Preferences are still shared ([[clinic-smoke-instances]] in auto-memory).
- **Build and Clinic call `xcodebuild -quiet`, not `make build`.** `make build`'s `| tail -20`
  hides the errors and exits 0 on a failed build, so a chain like `make build && …` would launch
  the stale app.

**Verified without building**: `xcodebuild -list` shows the `Clinic` scheme, `make -n` resolved
every target, the executable sits at `Contents/MacOS/Clinic`, fish parses each command (`fish -n`),
and all six icons exist on this Mac (`NSImage(systemSymbolName:)`). None of the configurations was
run.

## 2026-09-11 (cont.) — The PR panel refreshes on events

User: *"It would be nice if the PR panel felt more responsive. Like in my recent example, I had the
agent push some changes but had to manually refresh the PR panel to see the updates. Also with the
checks, it feels like we should poll or poll more frequently if viewing the panel while checks are in
progress."*

ADR-053's one rule — five minutes for every open PR of every open tab — was the whole refresh story,
and reading a PR while an agent works on it is not what it was written for. Recorded as
[[ADR-127 The PR Panel Refreshes On Events Not On A Timer]], linked from the design tree, with
ADR-053's refresh bullet pointing at it.

- **A push is now a file-system event.** One `FSEventsWatcher` per open pane's repository, over its
  `git rev-parse --git-common-dir` — the main repo's `.git` even from a linked worktree, because that
  is where `refs/remotes` lives. Filtered to `refs/remotes/…` and `packed-refs`; `FETCH_HEAD` is
  excluded (a plain fetch writes it with nothing moved).
- **The end of a turn is a hook.** `TabStore` bumps that session's PRs on `Stop`, after the transcript
  re-read so a turn that *opened* the PR is covered by the same signal that discovers it. A bump is
  two reads eight seconds apart, because GitHub creates a commit's check runs asynchronously.
- **The cadence follows the screen** (`PullRequestRefresh`, pure, in ClinicCore): 15s on screen with a
  result still coming — `mergeable`/`mergeStateStatus` `UNKNOWN` counts, that being what GitHub says
  right after a push — 60s on screen and settled, 300s behind another pane or with Clinic in the
  background, never once merged. Coming back to a pane re-reads anything older than 20s.
- **Fast reads are cheap.** The rendered-HTML call (ADR-090) left every refresh: the rendering in hand
  is re-applied before the PR reaches the screen, and re-fetched only when a body changed or its
  signed image URLs near expiry. This also kills the flash the old order caused — store the PR without
  HTML, fetch the HTML, swap — which is what made a faster cadence impossible before.
- **The Files tab tracks `headRefOid`**, new in the `gh pr view` fields: a moved head re-reads the diff
  in place (old files stay up until the new ones land) and the tree is keyed on the commit, so a push
  that edits the same files again still rebuilds. It previously never reloaded at all, ⟳ included.
- ⟳ spins for the reader's own press only and carries *updated N ago*; the Checks tab prints its age
  and, while something runs, *Rechecking every 15s* — guarded on `NSApp.isActive`, since the store is
  on its slow tier when Clinic is in the background.

**Verified** in a smoke instance (`clinic-prr`, its own App Support and `CLAUDE_CONFIG_DIR`, seeded
with a `pr-link` to a live open PR with four running checks — swiftlang/swift#92204, read-only):
- reads at 20:48:26 / :42 / :59, `html=false` each time — the 15s tier, no GraphQL on a fast read;
- the live Clinic took focus back at ~20:49:0x and the reads stopped dead, with the Checks line
  dropping to a plain *Updated 20 seconds ago* — the backoff and the honesty guard, both on screen;
- `git update-ref refs/remotes/origin/clinic-refresh-probe HEAD` in this repo (with the app in the
  *background*) logged `refs moved … bumping 1 pr(s)` at 20:50:08.664 and a read at :09.648 — under a
  second from write to read — with the second look at :22. The probe ref was deleted afterwards.

406 ClinicCore tests pass (14 new for the policy, 2 for the push signal over real git — init, push to
a bare remote, assert the watcher emits a path `isRefUpdate` accepts — and the worktree common dir);
`make build` passes. Smoke dir and probe ref removed; `ClinicPRShowTree` is at its default `1`.

## 2026-09-11 (cont.) — Watching a pull request

User: *"Thinking about notifications. It would be nice if the user has a toggle on the PR panel to
enable "Watching" and to send notifications when an inflight PR fails or succeeds."*

The thing ADR-127 listed as *not now*, done the same day. Recorded as
[[ADR-128 Watching A Pull Request]], linked from the design tree, with ADR-127's deferral pointing at it.

- **A bell in the service strip**, filled and in Clinic's accent while watching (Clinic's accent, not
  the service's — being told is a thing Clinic does for you, ADR-116). Hidden on a merged or closed
  pull request. The flag persists in `ClinicState.watchedPullRequests` and is dropped automatically
  when the PR settles.
- **A watch aims the cadence**: never the five-minute background tier; 30s off screen while a result
  is still coming, and its own pane on screen still wins with 15s.
- **`PullRequestWatch` (pure, ClinicCore) decides what is news.** `verdict` reduces a rollup to passed
  or failed — cancelled and neutral are neither, because the merge box does not call them failing
  either. `completion` adds the three silences: the first read of a PR announces nothing (else every
  relaunch replays last week's green build), only a run seen *in flight* completes, and only on the
  commit that was being watched. A re-run therefore announces again, which is right.
- **It knocks through `TabStore.notify`**, so it obeys the session's mute, is a card while Clinic is
  active and a system notification when it is not. The entry wears the PR glyph in green or red and
  reads *«title» / #7 · build failed*; clicking it opens that PR's pane (the ref rides in the entry and
  in the system notification's `userInfo`).
- **Reads are now coalesced per pull request.** Opening a pane asked twice — the footer chip's
  `ensureLoaded` and the page's own `attach` — which paid for `gh` twice and could split a check
  transition across two concurrent reads so neither saw it end. Confirmed: one read per open now.

**Verified** in a smoke instance against a **stubbed `gh`** on `PATH` (`--env PATH=<fakebin>:…` plus
`--env SHELL=/nonexistent-shell` to defeat ADR-086's login-shell PATH), answering `auth status`,
`api user` and `pr view` with one pull request whose single check runs for 40 seconds and then ends:
- clicking the bell wrote `watchedPullRequests` into the smoke `state.json` and triggered an
  immediate read; on the next launch the bell came up filled;
- green run: `pr watch … #7 · Check passed` at 21:35:35, one read after the flip, with the app in the
  background — reads 30s apart, the watched tier;
- red run (stub flipped to `FAILURE`): `pr watch … #7 · build failed`, and the notification panel
  showed the row with a red PR glyph.

A first attempt looked like a bug — the transition was read and nothing announced. It was not: the
click enabling the watch landed *after* the stub's flip, so that read was the PR's first with a
verdict, which the rules deliberately keep quiet. A temporary `PROBE` log line settled it and was
removed.

418 ClinicCore tests pass (12 new); `make build` passes. Smoke dir, stub `gh` and its scratch files
deleted; `com.r0adkll.clinic` has no new keys (`ClinicPRShowTree` is at its default `1`).

## 2026-09-11 (cont.) — A merge in flight says so

User: *"On the PR panel when clicking merge on a PR there is no loading indication and it seems like
it did take until it updates and reflects the merge state. Can we better show the processing time
when using this action?"*

Recorded as [[ADR-129 A Merge In Flight Says So]], linked from the design tree.

- `PRStore.perform` now takes an `Acting` — which control was pressed and the verb for it — and holds
  it across **both** the `gh` write and the read that follows (ADR-127), because the merge is done
  when the panel can show what it produced, not when `gh` returns. A `@State` flag in `PRPage` could
  not have spanned that, the store being what redraws the page.
- The merge button *is* the indicator: same place, same size, same green, with a white spinner and the
  method in the progressive — *Squashing…* / *Rebasing…* / *Merging…*, one tense on from the title
  that was pressed. Its chevron goes while it runs.
- Every other footer action is disabled for the duration, and the one running shows its own verb
  (*Marking ready…*, *Enabling…*, *Disabling…*). `perform` refuses a second write per pull request
  itself, so the rule does not live in the buttons.
- No optimistic state: nothing claims *Merged* before GitHub says so. Failures still print under the
  page as before.

**Verified** in a smoke instance (`clinic-mrg`, its own App Support and `CLAUDE_CONFIG_DIR`, seeded
with a `pr-link` to a fake `octocat/example#7`) against a **stubbed `gh`** on `PATH` whose
`pr merge` sleeps six seconds and then flips `pr view` to `MERGED`. Guarded `.cghidEventTap` clicks:
merge button, then the alert's *Squash and merge*.
- t+2s and t+5s: the footer read *⟳ Squashing…* in green with *Enable auto-merge* dimmed;
- t+10s: the merge box was *Merged into main / from merge-progress*, the footer gone with the PR
  settled, and the header pill purple *Merged*.

`make build` passes. Smoke dirs, stub `gh` and its scratch files deleted; `com.r0adkll.clinic` has no
new keys (`ClinicPRShowTree` still at its default `1`).

## 2026-09-11 (cont.) — ⇧-click closes a tab

User: *"It would be a nice shortcut that Shift + clicking on tabs just 'closes' them (though for
sessions we'll need to reconcile states or prompt to confirm. For the side panel we should just close
them. Then on the side panel if we close the last open one it should hide the side panel. Additionally,
shift clicking the toolbar of the sidepanel should hide it."*

Recorded as [[ADR-130 Shift-Click Closes A Tab]], linked from the design tree.

- ⇧-click on a chip closes it in **both** strips. A session tab goes through `TabStore.close`, so
  ADR-037's prompt still runs for a tab with Claude in it — the modifier is a shortcut to the ✕, not
  a way past what the ✕ would have asked. A panel pane closes outright.
- This gives ADR-104's **compact** panel chip the pointer close it deliberately lacked: a modifier
  puts nothing destructive under a pointer that came to select, which was the objection to a hover ✕.
- `SidePanel.close` now clears `isVisible` when the last pane goes (over ADR-079). `SidePanelEmptyState`
  stays and is still reachable by *showing* an empty panel — it is now only ever asked for.
- ⇧-click on the panel's tab strip hides the panel (`TabStore.hidePanel`, deliberately not the
  toggle: the strip only exists while the panel shows). Plain clicks on the bar still do nothing.
- Modifiers read with `NSEvent.modifierFlags` inside `.onTapGesture` — the codebase's existing idiom —
  rather than `TapGesture().modifiers(.shift)`, which would put the ordinary click in a priority race.
- Tooltips carry it: both ✕ helps gain "or ⇧-click the tab", the compact chip's tooltip becomes
  "*name* — ⇧-click to close", and the hide button says "or ⇧-click its tab bar".
- Stops at the sidebar, where ⇧-click is range selection (ADR-074).

**Verified** twice. A `swiftc` harness with the chip-inside-a-strip structure copied from the source,
logging every tap: plain click selects, ⇧-click on either chip closes, ⇧-click on the bar hides, plain
click on the bar ignored — which also proves the strip's gesture does not steal its chips' clicks.
Then a smoke instance (`clinic-shft`, own App Support, shell tab via `-ClinicOpenShellOnLaunch`,
guarded `.cghidEventTap` clicks with `.maskShift`): ⇧-click on the strip hid the panel with its
Terminal pane still open (footer chip outlined); ⇧-click on the lone chip closed the pane *and* hid the
panel (footer chip plain); with two panes, ⇧-click on one left the panel showing the other; ⇧-click on
the shell tab closed it to the home screen.

`make build` passes. Smoke dir deleted; `defaults read com.r0adkll.clinic` is byte-identical before
and after the run.

## 2026-09-12 — the Grill pane

User: *"When using the grilling or grill-me skills, which I love, the question / answer format leaves a
lot to be desired… rounds can be surfaced to the harness UI in a way where I can easily just accept the
proposed answer to a question, or enter an answer of my own, answer with multiple choice, navigate
through them with a keyboard."*

Designed, not yet built. Recorded as [[ADR-131 The Grill Pane Answers A Round]], linked from the design
tree. Four forks put to the user and settled: the parser is a **fallback** as well as the tool, the pane
**never** takes focus when a round arrives, it is called **Grill**, and a question carries
title/body/recommendation/**choices** (no design tree in the schema).

- The shape that decided everything else: `ask_round` **posts and returns**; the answers go back as the
  user's next message via `sendPaste` + Return. A blocking tool was rejected on ADR-056's 15 s
  `tools/call` timeout *and* on shape — the session would sit busy while the user thinks, `⎋` would
  abort the round, and the interview would live in a tool call instead of the JSONL that ADR-059
  replays. The agent still prints the round as prose, so the terminal stays the record and the pane is
  only the interface.
- Grounded in the source before writing any of it down: `MCPToolService.call` already opens a pane from
  a tool (`show_image` → `.attachments`) and notifies via `tabs?.notify(…, kind: .needsInput)`;
  `GhosttySurfaceView.sendPaste` is bracketed-paste and `sendPastedLine` is proven by `RunStore`;
  `TranscriptTurns` already yields `.assistant(text, date)`, so the fallback parser needs no new reader;
  `Stop` is an installed hook (ADR-027), so turn-end is its trigger; `zoomPanel` (⌘⌥⇧J) already covers a
  long round, so no new focus mode; `cmd+shift+k` is free in `ShortcutAction.defaultChord`.
- The keyboard is **two modes** — this is the first pane that has to accept typing, so ADR-107's flat
  keymap cannot carry it. ADR-107's measured constraints still bind: bare keys in one `NSView`'s
  `keyDown`, `⌘⏎`/`⌘C` as menu key equivalents enabled only while the pane is in front, and
  `panelHoldsKeyboard` to stop the agent surface reclaiming focus on re-render.
- Flagged in the ADR rather than glossed: this is the first thing in Clinic that *composes* text for the
  agent surface, which is the edge of what ADR-055 left standing — the next feature that wants to send
  prose has to argue for itself rather than cite this one.

Follow-up the same day: *"How does this actually hook into the grill skill(s)? Do we need to modify /
replace them?"* — worth the elaboration, because the ADR's first pass had the weakest layer on record as
the escalation. Rewrote that section:

- **Nothing is modified.** `grilling` governs content and process (tree, frontier, numbering,
  recommendations, wait for answers); Clinic governs presentation and return path. Orthogonal, so there
  is no instruction to override.
- **The channel already ships and is verified, not assumed.** `clinic-hook`'s `initialize` already
  returns an `instructions` string (`Sources/clinic-hook/main.swift:110`) that already carries
  *behavioural* direction about `notify_user` and `set_session_title` — and a Clinic-hosted session,
  asked what it could see, held that sentence byte-identical under `# MCP Server Instructions / ##
  clinic`. One sentence about `ask_round` joins it. This **demotes `--append-system-prompt`**: same
  effect, but layer 2 is already shipping and needs no change to ADR-016's launch shape.
- One real cost found: the shim answers `initialize` from a **hardcoded** string, while ADR-056 does not
  list a disabled tool — so instructions naming a switched-off `ask_round` would lie. The shim must ask
  Clinic for its instructions, falling back to the static string.
- Two hook-ins rejected in writing: forking the skill into a `clinic-skills` marketplace plugin (legal
  under ADR-084's amendment, but it forks a skill the user likes and `/grill-me` keeps pointing at the
  unadapted one — kept as the escape hatch), and a `UserPromptSubmit` injection, which **cannot work as
  installed**: ADR-015 chose `async: true` so the helper never delays the CLI, and an async hook's
  stdout is never awaited, so making it inject means putting a socket round trip on every prompt the
  user submits.

No code written, no `make build` run — the ADR is the deliverable. Next: ClinicCore models + the answer
composer (pure, unit-testable), then the tool handler, then the pane and its responder.

## 2026-09-12 (cont.) — the Grill pane, built

[[ADR-131 The Grill Pane Answers A Round]] implemented and marked accepted. Its Corrections and
Verification sections carry the detail; what is worth remembering here:

- **`ClinicCore/Grill/`** holds the models, the tolerant `ask_round` argument decoder and
  `GrillAnswerComposer` — the answer block and the Markdown export are pure functions, because the
  agent is their only reader and a screenshot cannot check them. 32 tests, 450 in the suite.
- The decoder is **tolerant about shape, strict about substance**: `question`/`details`/`options`,
  plain-string choices and a lone question object all decode; a round with nothing answerable is an
  error, because an empty pane is worse than something the agent can retry.
- **Three bugs found by running it**, all in the Corrections section: a click that did not bring the
  keyboard (ADR-107's `focusViewer()` trap in a new place — `j` typed a `j` into the agent's prompt),
  nested `ForEach`es colliding on `Q1` so round 4's header sat over round 3's questions, and the
  discovery that two rounds could be open at once. The last one added a fourth outcome,
  **superseded**, and moved the invariant into `ClinicState.postGrillRound` where a test can see it.
- **`⌘C` had to be given up**: ADR-107 earned Edit ▸ Copy by owning an `NSView`; this pane's Navigate
  keyboard is a SwiftUI `.focusable()`, which has no `copy(_:)` hook, and a Panel item taking `⌘C`
  would shadow the terminal's. Copy a round with **⌘⌃C** or the header button.
- Verified against a **shell, never a live agent turn** — the smoke instance resumes a real session, so
  its `claude` was ended before pressing Send rather than posting a real message to the user's
  transcript.

Not built yet, deliberately: the `Stop`-hook transcript parser (ADR-131's safety net). It goes last so
that a real grill can first say how often the model reaches for the tool on its own — which decides
whether the parser is a rare rescue or the main path.

## 2026-09-12 (cont.) — a real grill, and the pane becomes a wizard

Ran the Grill pane on itself: four rounds, 23 questions, about what ADR-131 had deferred or left
inconsistent. Recorded as [[ADR-132 The Grill Pane Is A Wizard]], superseding **ADR-131's pane shape
only** — its transport, tool, schema, supersede rule and corrections all stand.

**The count, which was the point of running it.** 23 questions, 21 accepted recommendations, 2
overrides — and both overrides came back as choice ids, so nothing needed re-parsing. Zero malformed
payloads, zero rounds lost, the tool reached for unprompted every round. The schema risk flagged before
building ("if the model fills `choices` unreliably the pane is much less fun") did not materialise.
**Adoption stays unmeasured**: I built the tool, so my reaching for it proves nothing about a fresh
session. The parser was dropped in round 1 regardless, so that is now a confidence question, not a
decision.

**What the grill changed**, none of which I would have reached alone:

- *"Show one question at a time"* — an override, and the expensive one. It retired the card scroll, the
  flat row list, the body fold and the always-present Send, and opened a branch of questions the scroll
  never had to answer (strip, review step, where Send lives, what Accept all does with you).
- Two ADR-131 claims turned out to be **false and were caught by having to defend them**: the home
  screen's *what needs you* never knew about rounds (claimed in Consequences, never built), and "the
  terminal is the record" was only half true — checking the JSONL showed the `tool_use` input already
  carries every body, so the prose is for human scrollback only. The terminal copy is now abbreviated,
  which is why round 4's write-up is a third the size of round 1's.

**Three bugs found by driving it, not reading it** (two in ADR-132's Corrections):

- `⏎` contradicted the hint printed directly above it on a multi-select — the rule was *recommendation
  or type*, with no case for "this question already has an answer, move on".
- Picking a round from the rounds menu undid itself: `reset()` cleared `replayingRoundId` and also ran
  from the `onChange` that fires when the round changes, so the selection cancelled itself in a loop.
- Drafts were keyed by question id alone. Every round has a `Q1`, so a superseded round's half-written
  paragraph would have leaked into the next round's first question. Keyed by round **and** question now.

**A process note worth keeping**: the smoke driver's "guarded clicks" were a comment, not code, and a
keystroke reached another app mid-run. It now refuses to post anything unless the smoke Clinic is
frontmost. Also worth remembering — `-ClinicOpenSessionOnLaunch` *resumes* a real session, so its
`claude` must be ended before testing Send, or the pane posts a real message into the user's transcript.

`make build` clean, 450 ClinicCore tests pass. Smoke dir removed; `com.r0adkll.clinic` gained no keys.

## 2026-09-12 (cont.) — history is a list, and a sample round

User: *"For historical rounds, how do you navigate through the questions? For history should we stick to
this wizard style? It would probably make more sense to display historical rounds as a list. Also it
would be nice if I had an easy way to create a mock round of questions for testing."*

The first question had an embarrassing answer, found by reading the code rather than guessing: **a
historical round was unnavigable.** ADR-132 said a round you cannot answer is shown read-only, and the
implementation did that by disabling the wizard — `ProgressStrip` got `.disabled(!actionable)`, the key
handler `guard isActionable else { return .ignored }`, and the footer lost Back/Next. Six questions
stored, one reachable. Recorded as [[ADR-133 History Is A List, And A Sample Round]].

- **History is a list**, not a disabled wizard. Every argument for one-question-at-a-time is an argument
  about *answering*; what is left over is reading, which wants everything visible. Rows carry the id,
  title and `answerPhrase`, and open in place for the body, recommendation and picked choices. `j`/`k`
  move, `⏎`/`Space` open — `Space` gets a meaning back, which ADR-132 had deliberately left unbound.
- Review and history are now near-twins and **share `GrillAnswerRow`**; they differ only in what
  pressing a row does (review jumps back to change, history opens to read).
- **A sample round** (`GrillRound.sample()`, Panel ▸ Post a Sample Round, and a button on the empty
  state) posts through the same `postGrillRound` the tool uses, so it exercises what it demonstrates.
  One question of every shape: recommendation-only, single-select, multi-select, freeform.
- That forced a third change nobody asked for: an unanswered sample would sit in the home screen's
  *what needs you* forever, because **a round could only ever close by being sent or superseded**. So an
  open round gains **Discard**, which removes it — "discarded" means gone, and the questions are still
  in the terminal. It is the first thing in this pane that destroys state, so it has a plain name, sits
  in the footer, and has no shortcut.

**Verified, but not with pixels.** `screencapture` failed and the log gave the real reason —
*"The user declined TCCs for application, window, display capture"*: **Screen Recording permission for
Claude Code had been declined**, which also explains System Settings jumping forward. Worth recording
honestly: synthetic Escape keypresses were being posted around that moment (dismissing a Clinic dialog,
then Mission Control) and one of them may have landed on that prompt.

So this was driven through the **accessibility tree** instead — a small tool that reads the window's
labels and presses named controls. Deterministic rather than blind, and better suited to this change
than screenshots were, because ADR-133 is about *which questions are reachable*:

- the wizard's own shape read back from the tree (pips `1 2 3 4` + review, `Accept`/`Skip`, footer
  `Back | Next | Accept all | Discard` with no Send);
- **Panel ▸ Post a Sample Round** put all four shapes in the state file through the real path;
- **Discard** removed the round with no empty entry left, and the empty state's button posted another;
- Accept all → Skip → Skip → review → **Send 4 answers** recorded four answers and marked it sent;
- **the fix**: all four question titles on screen at once, where exactly one used to be reachable; a
  row revealed its own body and no other's, and collapsed again;
- the history keyboard observed by *which row opens*: `j`+`⏎` → Q2, `j j`+`⏎` → Q4, `k k k`+Space → Q1.

**Technique worth keeping**: AX-driving beats coordinate clicking for anything with a name — it cannot
land on the wrong control, it needs no screenshot to aim, and a missing item fails loudly instead of
clicking whatever is underneath. Only appearance still needs pixels.

`make build` clean, 455 tests pass (five new).

## 2026-09-12 (cont.) — the keymap was firing inside the reader's sentences

User: *"The keyboard shortcuts interfere with direct text input… Also, if a question was skipped should
we make it visually distinct in the bar? Also, if we navigate back to an answered question its hard to
see in the timeline bar which one is selected."* All three real, recorded as
[[ADR-134 The Answer Field Owns The Keyboard]].

- **The serious one**: ADR-132 claimed the answer field being an `NSTextView` separated the two modes by
  itself — the field takes AppKit's first responder, SwiftUI's focus goes false, `.onKeyPress` stops.
  **It does not.** The two focus systems do not talk, so `navigating` stayed true and `navigate()` —
  which had *no mode check at all* — kept answering keys while the reader typed. `s` skipped the very
  question being answered. The mode was in the model the whole time and was never consulted. One guard.
- **Skipped now reads apart from answered** (three pip fills: faint grey / solid grey / solid accent),
  and **current is a halo outside the disc** — it used to be an accent ring drawn on an accent fill,
  which is why selecting an answered question looked like nothing happened.

**Arrows: six attempts, none worked, all reverted.** `.onKeyPress` on the scroll view, on its container,
and with the four keys named explicitly; an `NSView` in `background` (never reached — `keyDown` walks
*up* from the first responder); a guarded local `NSEvent` monitor; and `.focusable(false)` on the scroll
view after the AX tree showed the focused element was an **`AXScrollArea`**. Focus moved to the
container and arrows still did nothing. The real cause: this pane's keyboard is SwiftUI-focus-based
while AppKit's first responder is elsewhere, and arrows resolve in AppKit first. Getting them needs the
pane to own a real `NSView` responder — ADR-107's pattern for the Images pane — which is a refactor, not
a bug fix. `j`/`k` work and are what the header now advertises.

**Worth remembering about this session's technique**: pips carry their state in an accessibility label
(`"Q3 — skipped"`), added for VoiceOver and immediately worth it — with Screen Recording still declined
for Claude Code, that label is the only reason the strip could be verified at all. Putting state into
accessibility labels makes UI checkable without pixels, and is the thing to do by default.

`make build` clean, 455 tests pass. Appearance (the three fills, the halo) still unseen.

## 2026-09-12 (cont.) — the arrow keys were arriving all along

Did the responder refactor ADR-134 asked for. It worked, and it immediately proved ADR-134's diagnosis
wrong. Recorded as [[ADR-135 The Grill Pane Owns Its Keyboard]], which supersedes ADR-134's arrows
section; the rest of ADR-134 stands.

**The actual bug was one line of mine, not a platform limit:**

```swift
guard press.modifiers.subtracting(.shift).isEmpty else { return .ignored }
```

**An arrow key carries `.function` and `.numericPad`.** That guard threw every arrow away before
anything read which key it was. It had sat at the top of this keymap since ADR-131 — which is why the
`.upArrow`/`.downArrow` cases below it had never once fired — and I then reproduced it faithfully in the
AppKit rewrite, so attempts 4–6 failed for the same reason as 1–3.

**Six experiments against the wrong hypothesis, each failure read as confirmation.** Not one of them
logged what actually arrived. A single print in `keyDown` would have ended it at the first attempt.
Worth keeping as a rule: *"the platform will not deliver this event" needs the event proved absent, and
"my handler did nothing" is not that proof.*

The refactor is kept even though it was not needed for the arrows, because it fixes the thing ADR-134
*did* get right: the pane's keyboard was SwiftUI `@FocusState` while the answer field's was AppKit's
first responder, and the two never talk — which is how the keymap came to fire inside the reader's
sentences. `model.hasKeyboard` is now set from `becomeFirstResponder`/`resignFirstResponder`, so there
is one source of truth instead of a mode guard papering over two. Same shape as ADR-107's Images pane.

Two smaller traps on the way, both in the new responder:
- a background `NSView` never receives `keyDown` unless something calls `makeFirstResponder` — the chain
  walks *up from* the first responder, so a view nobody focused is not on it (ADR-134's attempt 4);
- `updateNSView` refused to take focus whenever an `NSTextView` held it, a guard protecting typing that
  fired on exactly the case it existed for — after `⎋` the field still held first responder, so the
  pane never got its keyboard back. The protection belongs in the `wants` condition, which already
  requires Navigate mode.

Verified through the accessibility tree: all four arrows navigate all three keyboards (wizard, review,
history); typing *"skip just 1 second"* still changes nothing; `⎋` hands the keyboard back and `↓` moves
again; `⇥` commits; `⌘⏎` still sends from a question. `make build` clean, 455 tests pass. Appearance
(pip fills, halo) still unseen — Screen Recording is still declined for Claude Code.

## 2026-09-12 (cont.) — a typed answer now counts as one

User: *"its not obvious (or seems to even work) that typing in an answer to a question 'accepts' it or
answers it. Also, we could improve the UI of this input box…"* Recorded as
[[ADR-136 Typing An Answer Is Answering]].

**The pane was contradicting itself**, which is worth stating exactly. A typed answer sat in
`GrillPaneModel.drafts` until something committed it, and only `⇥` ever did — `⎋` and clicking away
left it uncommitted. Meanwhile the strip, the badge and the header count read `round.answers` (so the
question looked untouched) while the footer's *Send n of m* **and Send itself** read `withDrafts(round)`
(so it was counted and sent). The reader typed a paragraph, the pane said nothing had been answered,
and it went to the agent anyway.

The cause was a good rule applied in the wrong place: ADR-131 kept drafts out of `ClinicState` because
writing the state file per keystroke would be absurd — an argument about **persistence** that was
allowed to become an argument about **display**. Now one round is computed for display with drafts
folded in and everything visible reads it; persistence still waits until the reader leaves the field.

Also: `⎋` commits (it means *done, stay here*, against `⇥`'s *done, move on*); the placeholder names the
key that opens the box (*Press e to write your own answer*); the focused box shows *⇥ next · ⎋ done*
under it; the border moved out of `NSScrollView.lineBorder` into SwiftUI so it can go accent on focus;
and **Skip left the box's side** — it was reading as a peer of typing when it is the third of the three
answers, so it sits below now as *Skip · s*.

**A near-miss worth remembering**: restructuring `QuestionStep` cut by position between two markers and
took `ReviewStep`, `HistoryList`, `GrillAnswerRow` and `ReadOnlyBanner` with it. The build caught it, but
`GrillPane.swift` is still untracked — there was no history to restore from, only rewriting by hand.
**Cut by the boundaries of the thing being replaced, not by span**, and especially in files git has
never seen. Committing this work would remove the hazard entirely.

`make build` clean, 455 tests pass. Appearance still unseen — Screen Recording remains declined.

## 2026-09-12 (cont.) — the new border ate every click

User: *"On the test/sample grill is it expected that the input box won't let me type into it?"* No — a
bug, and one introduced by the change meant to make the box look more typeable.

ADR-136 moved the field's border out of `NSScrollView.lineBorder` into a SwiftUI `.overlay` so it could
go accent on focus. **An overlay sits above the `NSViewRepresentable`, and a shape hit-tests**, so every
click into the box landed on the border and the `NSTextView` never became first responder. One
`.allowsHitTesting(false)` — which the placeholder overlay three lines below already had, and the border
did not. Recorded as a Correction in [[ADR-136 Typing An Answer Is Answering]].

**Why verification missed it, which is the useful part**: every check in that ADR reached the field with
`e`, because the keyboard is what the pane is for and what I was testing. The pointer path was never
tried. *Verify the way a reader would do it, not the way the harness makes convenient* — and for a text
box that means clicking it.

Two things that made the re-test honest rather than another guess:
- the answer box was located by reading its **frame from the accessibility tree** (`AXTextArea`, 644×56)
  instead of estimating coordinates — the first attempt clicked at a guessed point that turned out to be
  inside the terminal, which would have "confirmed" the bug was still there;
- the first `Post a Sample Round` silently did nothing because it raced the app's startup; pressing it
  with output visible showed `pressed` vs nothing. **Redirecting a driver's output to /dev/null hides
  exactly the failures worth seeing.**

`make build` clean, 455 tests pass. Clicking, `e`, `⎋`, arrows and digits all re-verified.

## 2026-09-12 (cont.) — history reads like a record, and I could finally see it

User: *"Let's do a UI/UX pass on the Round history part of the pane."* Asked what specifically:
**"Too cramped, visually noisy"** — and they restored Screen Recording, so this is the first change to
this pane made **with the pane on screen**. Recorded as [[ADR-137 History Reads Like A Record]].

- The kind of answer is a **badge** (Accepted / Chosen / Yours / Skipped / **No answer**), and the second
  line keeps only the distinctive part. Rows were rendering `answerPhrase` — prose written for the agent
  — so every accepted row began "accepted your recommendation:" and four rows read as one block of grey.
- **A skipped question and an unanswered one were identical**, both rendering "skipped, you decide.",
  because an unanswered question *is* sent as skipped. Right for the agent, wrong for a record. Found by
  looking at it; the accessibility tree had been reporting the same string for both all along.
- Rows with nothing to add are one line, so the list has rhythm; a round header says what became of it,
  when, and its shape by kind; the wizard's *n of m* goes once a round cannot be answered.
- Walking the list now reads it: the focused row expands, `⏎`/`Space` pin one open.

**Three bugs only a screenshot could have caught**, all fixed after seeing them: a just-sent round read
*"Sent in 0 seconds"*; an expanded row printed its recommendation twice (summary *and* detail); the
detail sat against the focus ring with no bottom padding.

**And one that was not the pane at all**: two runs recorded every answer as unanswered because a **TCC
dialog was sitting over the window eating keystrokes**. A screenshot showed it instantly; the
accessibility tree had shown a plausible-looking focused text area and no hint of the modal. Worth
keeping: *the AX tree tells you what the app thinks; only a screenshot tells you what is in front of it.*

## 2026-09-12 (cont.) — the answer box was never given a size

User: *"I did find some weird input/focus bugs when trying to answer those questions."* In the round
they were answering, Q1 came back as the single character **`f`**. Recorded as
[[ADR-138 The Answer Box Was Never Given A Size]].

**Reproduced exactly**: click the box, type `hello`, and `llo` lands — the `h` goes nowhere, the **`e`
is read as the keymap's "write your own answer"** and opens the field mid-word, and the rest types. The
reader's letters are being read as shortcuts because the click never put the keyboard in the box. That
is the `f`.

**The cause, fixed**: `GrillAnswerField` built its `NSTextView` with a bare `GrillTextView()` and gave
it **no frame, no resizable flags, no autoresizing mask and no text-container size**. Such a view is
effectively zero-sized: keys still reach it (a first responder receives them wherever it is), the mouse
cannot (nothing under the pointer), and **typed text did not render at all**. Every check until today
went through the accessibility tree, which happily reported a text area with the right frame and the
right value while nothing was drawn.

Also fixed: ADR-135's keyboard claim was not one-shot — `wantsKeyboard` stayed true until the pane's
responder gained focus, so every re-render re-claimed the keyboard, including the re-render caused by a
click that had just put it elsewhere. And it called `makeFirstResponder` from inside `updateNSView`,
mutating observed state mid-update.

**Still open, and the ADR says so**: clicking the box is *still* unreliable. Narrowed — sibling controls
take clicks every time; a `simultaneousGesture` on the box never fires, so SwiftUI is not hit-testing
that subtree either; removing the key-catcher entirely changes nothing; the overlays already carry
`allowsHitTesting(false)`. Six hypotheses tried and discarded in one sitting. The non-firing gesture was
removed rather than shipped.

**Two process lessons, both mine:**
- A fresh smoke instance shows a **TCC dialog that is app-modal and eats every click and keystroke**.
  Three runs were misread as product bugs before a screenshot showed it. *Screenshot before believing a
  driver result.*
- `Logger.info` is **not persisted** to the log store, so `log show` returned nothing until the trace
  was raised to `.error`. Instrumenting early — which I failed to do for the arrow keys too — is what
  finally produced the `llo` evidence.

## 2026-09-12 (cont.) — a round takes the keyboard

User: *"One change to make from a previous decision is that the grill panel should take focus when
shown."* Recorded as [[ADR-139 A Round Takes The Keyboard]], which supersedes that part of ADR-131.

Worth noting because it reverses a decision **the user themselves chose** in the very first round:
asked "when a round arrives while you're mid-sentence, should the pane take the keyboard?", they picked
*"Never on arrival"*. Two rounds of real use later they want the opposite, and they are right — the
friction is paid every single round, while the sentence-eating it avoided was hypothetical. A decision
made before using a thing is a guess, however well argued; this is the argument that beat it.

The two cases turned out to be less alike than ADR-131 assumed, which is the part worth keeping:
`show_image` is the agent *showing* something while the reader may want to keep typing; `ask_round` is
the agent **stopping and waiting** — it ends its turn immediately after, so there is no work in flight
for a half-typed message to belong to.

One line: the tool handler calls `toggleGrill` instead of `showPane`, so the pane opens exactly the way
the reader's own ⌘⇧K opens it. Verified with the terminal deliberately holding focus first (the case
the old rule protected): focus moved from the terminal to the pane, and ↓ then ⏎ answered a question
with no click in between. `show_image` still leaves the keyboard alone, so ADR-107 is untouched.

## 2026-09-12 (cont.) — collapsing history rows had two masters

User: *"the collapsing logic on the round history panel for its questions is very buggy, clicking to
collapse some questions collapses different, and expanding will also collapse."* Reproduced exactly,
fixed, recorded as [[ADR-140 One Row Open At A Time]].

**First, a thing to notice about this session**: HEAD was `edd797f (ADR-139)` while my last commit was
`bf4b960 (ADR-136)` — ADRs 137, 138 and 139 landed **outside this conversation**, and `GrillKeyboard`
had been refactored under me. Reading the file rather than trusting memory is what caught it; the
signature in my head (`wants:onKey:onFocusChange:`) no longer existed. *Check HEAD against your own last
commit before reasoning about code you think you wrote.*

**The bug.** ADR-137 gave a row two sources of openness — transient from focus ("walking the list reads
it") and sticky from pinning with `⏎`. Two keys drive those two mechanisms, so the keyboard is coherent.
**The pointer has one gesture**, and the row's action drove both at once (`historyFocus = index` then
`pinHistory(question)`), so clicking a row collapsed the previously focused one, and clicking the row
you were already on toggled a pin that focus still held open — which looks like nothing happening.
Whether a row stayed open depended on how many times you had clicked it.

Now `historyOpenId: String?` is the single source: moving the focus opens what it lands on, and `⏎`,
`Space` or clicking the row you are on toggles it. Pinning is gone — ADR-137 made the *collapsed* row
carry the answer, so two open bodies buy very little.

**Process, twice in one turn**: I again redirected the driver's output to `/dev/null` and so missed that
`Post a Sample Round` had silently done nothing, and my compact rewrite of the menu tool had dropped the
`AXEnabled` check I wrote earlier — so a disabled item reported `pressed`. Both are the same failure:
**a tool that cannot fail loudly will waste a debugging cycle.** The menu tool now refuses a disabled
item, and the round is posted in a poll loop that waits for the session tab rather than guessing at a
sleep.

`make build` clean, 455 tests pass. Appearance still unseen — Screen Recording remains declined.

## 2026-09-12 (cont.) — the title is the round picker

User: *"I don't think we need the 'Sent' banner at the top of round history. Another UX improvement
would be to make the whole round/title a dropdown instead of the history icon when in this view."*
Recorded as [[ADR-141 The Title Is The Round Picker]].

- ADR-137's `HistoryHeader` block is **deleted** — outcome, age and counts-by-kind above the rows. The
  counts stopped earning their place once every row carried its own answer, and *Sent* is what happens
  to nearly every round.
- The **title is the menu** now, with a chevron; the clock glyph is gone. The control that changes which
  round you are looking at is the thing that says which round you are looking at. It is a menu whenever
  the session has more than one round — in the wizard too, not only in history — because chrome that
  changes shape with the mode is worse than one control in one place.
- **"Sent" goes, "not sent" stays.** Deleting the header would have left nothing saying why a round is
  read-only, and for a **superseded** round that means *your answers were never sent* — a surprise, not
  a formality. `ReadOnlyBanner` (orphaned by ADR-137, still sitting in the file unreferenced) comes back
  for `superseded` and `answeredElsewhere` only. The rule worth keeping: **say nothing about the
  ordinary, say plainly what would surprise.**

**A scripting trap worth remembering**: deleting a struct by slicing between two anchors assumed the
struct came first; it came *after*, so the slice was empty, `s.count("")` blew the assertion, and — by
luck — the script died before writing, so nothing was half-applied. Slice deletions want an assert that
the boundaries are in the expected order, which this one now has. Checking `grep -c` for each intended
edit afterwards is what revealed nothing had applied at all.

`make build` clean, 455 tests pass. Appearance still unseen.

## 2026-09-12 (cont.) — the pane was closing rounds nobody had answered

User: *"Often when doing grilling sessions background agent work is kicked off and subsequent sets of
questions or new rounds come in while you might be answering another round of questions. Currently, the
pane detects this and 'closes' the pane as sent even though it never was."* Two causes, both mine from
ADR-131. Recorded as [[ADR-142 Only The Reader Closes A Round]].

1. **`UserPromptSubmit` → answered-elsewhere.** Wired to *any* prompt in the session. The comment
   preserved the faulty step: *"Send marks the round sent synchronously … so a round still open here was
   not ours."* True — and it does **not** follow that the reader answered it. A background agent, an
   automation, `/model`, a run's *Fix with Claude*, the PR panel's send-to-session, or typing anything
   unrelated all closed the round being worked on and claimed the reader had answered it.
2. **Supersede.** ADR-132 made a new round close the ones before it because *"the footer acts on one
   round"*. **ADR-141's title picker dissolved that premise** — the footer already acts on the round on
   screen — and nobody went back to check. A decision outliving its reason is worth watching for: when
   a later ADR removes a constraint, the things justified by that constraint are now unjustified.

Now: a round closes only on Send or Discard; several may be open; and a newly posted round does not take
the view from a round the reader has begun (any answer or draft).

**A subtle thing the first attempt got wrong**: the stay-put guard read `current`, which with no explicit
choice falls through to "newest open" — so by the time the handler ran it *already named the new round*
and the guard always passed. It needs `onChange`'s **old** value to know what was on screen before, and
then has to pin the view explicitly or the fallback drifts back on the next render.

Also: three ClinicCore tests asserted the supersede behaviour. They failed, correctly, and were rewritten
rather than deleted — a test that encodes a removed decision should be *restated*, since the new rule
deserves the same coverage the old one had.

`make build` clean, 456 tests pass. Appearance still unseen.

## 2026-09-12 (cont.) — polishing the round picker turned up a third stale assumption

User: *"The round dropdown in the topbar on the grill panel could use some polish."* Recorded as
[[ADR-143 The Round Picker Says Which Round]] — and the first thing reading it found was not polish:

```swift
model.viewingRoundId = round.isOpen ? nil : round.id
```

Written under ADR-141, when exactly one round could be open, so "open" and "what the view falls back to"
were the same thing. **ADR-142 made several rounds open and did not revisit this line**, so picking an
older open round set the id to nil and the view fell through to the *newest* open one — the reader
landed on a round they had not chosen. Now: always `round.id`.

**That is three times in this feature.** ADR-141 dissolved ADR-132's reason for superseding and nobody
rechecked; ADR-142 invalidated this line and nobody rechecked. Worth treating as a standing rule:
*when an ADR removes a constraint, grep for the code written under it — it is not wrong yet, it is
unjustified, and unjustified code goes stale silently.*

The polish itself, all of it traceable to the picker having been designed for few, singular rounds:
items now carry a checkmark for the round on screen, an outcome glyph, the round's **name** (from a
shared `name(_:)`, so header and menu cannot disagree, and falling back to the topic rather than every
unnumbered round reading *Questions*), and **progress** for an open one (*not started* / *3 of 6
answered* / *ready to send*). Waiting rounds sit above a divider, history below. The label lost
`.fixedSize()` — which had been overriding its own `lineLimit` and `truncationMode`, letting a long
topic widen the header until the mode hint and counter had nowhere to go — and gained the hover fill
every other control in that header already had.

`make build` clean, 456 tests pass. The checkmark, the hover and the truncation are pixels and remain
unseen: Screen Recording is still declined for Claude Code, which is now the standing limit on every
visual request in this feature.

## 2026-09-12 (cont.) — the picker becomes a pill, after three wrong fixes

User: *"Could we add a little more decoration (like a box/pill) around the round title and chevron drop
down. I also feel like we could use a smaller dropdown glyph and it could be located to the right of the
text."* Recorded as [[ADR-144 The Round Picker Is A Pill]].

The third note was the tell. The chevron **was** already right of the text — but ADR-143 put
`.frame(maxWidth: 220)` on the *padded stack* with `.background` applied after it, so the control was
220 pt wide whatever the title said, the content sat in its left end, and the hover fill stretched well
past the chevron. A cap meant to truncate a long title was stretching a short one.

**The fix took four attempts and three of them were wrong**, each written down confidently before being
measured:

| Attempt | Long title measured |
|---|---|
| `maxWidth` on the padded stack (the bug) | 220 pt regardless |
| `maxWidth` on the `Text` | 449 pt |
| exact `.frame(width:)` on the `Text` | 449 pt |
| …plus `.fixedSize()` on the `Menu` | 606 pt |
| truncating the **string** | 237 pt, and 105 pt short |

`maxWidth` clamps only against a *proposed* width; a `Menu` sizes its label by the label's **ideal**, so
an unspecified proposal passes the ideal through — and a fixed frame under it is not honoured either.
**You cannot argue with a `Menu` about its label's size from inside it; bound the content instead.**
Same shape as ADR-107's `.onKeyPress` finding: the framework has a path it will not be talked out of.

Also: `.fixedSize()` was blamed and removed, wrongly. On its own it hugs; it only produced a slab because
the frame beneath it made the ideal 220. It is back and correct.

**The habit to fix**: I reasoned about SwiftUI layout three times and measured once. The measurement —
reading the control's frame from the accessibility tree — took seconds. *Put a number on a layout claim
before writing it down.*

`make build` clean, 456 tests pass. The capsule, its fills and the 7 pt chevron are still unseen:
Screen Recording remains declined.

## 2026-09-13 — code review of the Grill pane, and what it found

Ran `/code-review 449d3bd..77e72a4 high` over the ten commits that went to main. **Five of six findings
were real**; I verified each in the source before touching anything.

- **Skipping did not clear the draft.** `accept` and `pick` both cleared it; `skip` did not, and the
  draft fold overwrote the skip — in the pips, the badge, the review *and* in what was sent. A reader
  who typed, changed their mind and pressed `s` sent the text anyway.
- **`⏎` on a multi-select that also carried a recommendation wiped the ticks**, because the branch
  tested `recommendation != nil` first — while the choice list's own hint says to press ⏎ when done.
  "Already answered" now wins over "has a recommendation".
- **`⌘⌃C` copied the newest round, not the one on screen** (`rounds.last` vs the pane's `current`). The
  header's copy button was right, so the two disagreed. The rule now lives in one place,
  `GrillPaneModel.currentRound(in:)`, shared by both.
- **`grillWantsKeyboard` was one app-wide flag**, so a round arriving in one window made *every* open
  Grill pane grab focus. It now names the tab it was meant for.
- **Accept all navigated off the raw round**, sending the reader back to a question the pips, counter
  and review all already called answered. It uses the drafts-folded round now.

**The sixth was wrong**, and worth recording as a caution about review output: it claimed `toggleGrill`
cannot reveal a hidden panel because `showPane` only sets `isVisible` when it *creates* a pane. But
`SidePanel.select` — which the existing-pane branch calls — sets `isVisible = true` itself. The reviewer
read one function and not the one it called. *Verify findings in the source; a confident report is still
a report.*

**A harness failure worth remembering.** I could not reproduce the skip bug through synthetic input:
`e` sometimes did not focus the answer field, so "use a socket" was interpreted as *keys* (`s` skipping,
`e` opening the field mid-word), and `drive activate` between a click and typing resets first responder.
Rather than keep fighting it, the draft fold moved into `ClinicCore` as
`GrillRound.applying(drafts:)` — a pure function with four tests, including the exact shape of the bug.
**When the UI harness cannot create a precondition, move the rule somewhere a test can reach it.**

`make build` clean, 460 tests pass (four new).

## 2026-09-13 (cont.) — the answer box wrote into the wrong question

User: *"The inputs for this panel are still broken. I can't type in any text input box for any question,
sometimes when navigating over to the 4th panel and then back some letters make it into the 4th panel,
even though i'm on the second."*

**One line, both symptoms.** `GrillAnswerField.makeCoordinator()` runs once per *view identity*, and the
wizard draws every question in the same structural position — so SwiftUI reuses the representable as the
reader moves between questions. The coordinator captured `$text` in its initialiser and kept writing
into the draft of whichever question it was first bound to.

So typing on Q2 went into Q4's draft; the resulting state change ran `updateNSView`, which saw
`view.string != text` and reset the box to Q2's empty draft — wiping the keystroke just after it
arrived. Hence "letters land in the 4th" *and* "I can't type at all". The binding is now assigned in
`updateNSView` and never captured.

**I had seen this twice and blamed my tools.** While verifying ADR-143 and again during the review
fixes, synthetic typing did not land and stray characters appeared in Q4. I wrote *"my synthetic input
muddled that"* and moved on — twice. The rig was reporting the defect accurately.
**When the harness misbehaves the same way twice, suspect the program before the rig.** It also cost the
review fix real time: I could not reproduce the skip-versus-draft precondition precisely *because* of
this bug, and concluded the harness could not create it.

Verified by the reported sequence: walk to Q4, back to Q2, click the box, type — Q2 fills and Q4 stays
empty; then type on Q4 and both keep their own text (`Q2: "typed on Q2"`, `Q4: "typed on Q4"`).

`make build` clean, 460 tests pass.

## 2026-09-13 — Android Studio died on a worktree, and it was Clinic's fault

User: *"Attempting to open my Campfire project (at a worktree) results in Android Studio crashing."*

**The worktree was a red herring.** Four crash reports, one stack: Skia's Metal backend →
`_MTLDebugValidateRenderPassDescriptorAndTrackAttachments` → `__assert_rtn` → `abort`, on
`AWT-EventQueue-0`, three to five seconds after launch. `MetalTools` and `GPUToolsCapture` in the frames,
four `Xcode.app` dylibs in the loaded images. Android Studio was running under **Metal API validation**,
and the validation layer — not Studio, not Skia, not the project — is what called `abort()`.

The validation layer was ours. Clinic was running from Xcode, so its environment holds
`DYLD_INSERT_LIBRARIES` (main-thread checker, view debugger), `DYLD_*_PATH` into DerivedData, and
`METAL_DEVICE_WRAPPER_TYPE=1`. Shells libghostty spawns inherit Clinic's environment — [[ADR-016 Launch
Shape]] wants that — and so does anything those shells launch. Read from inside this very session, my own
`fish` carried `METAL_DEVICE_WRAPPER_TYPE=1`. [[ADR-145 Clinic's Terminals Do Not Inherit Xcode's
Debugger]] unsets the whole injection set at `applicationDidFinishLaunching`, beside the Claude scrub that
has been doing the same job for `CLAUDECODE` since ADR-016.

**The same defect twice, found two different ways.** `scrubInheritedClaudeEnvironment` exists because
Clinic mis-*read* an inherited variable. This one hid for so long because Clinic never reads `METAL_*` or
`DYLD_*` — it only passes them on, to programs that do. *A variable you never read is still a variable you
export.* The first list should have been written as a rule, not as three names.

**`ps eww` is not the check.** It prints a process's environment as it was at `exec`; `unsetenv` rewrites
`environ` on the heap and leaves that copy alone. My first verification "failed" and said the fix did
nothing. What actually matters — and what I measured instead — is what a *child* inherits: a smoke
instance of the fixed build, launched with the injection set via `open -n --env` and
`-ClinicOpenShellOnLaunch YES`, spawned a shell carrying `CLINIC=1` and no `DYLD_`, `METAL_`, `MTL_`,
`__XCODE` or `__XPC_DYLD` variable at all. The old build's shell, same machine, same minute, carried seven.

I did not pin down which hop launched the crashed Studio, and said so in the ADR rather than assert the
shell chain: `/usr/bin/login` is setuid and drops `DYLD_*`, yet Studio had them, so **Open In**
([[ADR-078 Open In Targets and Quick Action]]) via `NSWorkspace.open` — LaunchServices reviving `DYLD_*`
from `__XPC_DYLD_*` across the launchd handoff — fits better and matches `launchd` as Studio's parent.
Every route starts at Clinic, so the scrub goes at the source.

`make build` clean, 460 tests pass. Smoke instance and its App Support removed. **Confirmed by the user**
on a Clinic restarted onto this build: the Campfire worktree opens in Android Studio and stays open.

## 2026-09-13 — The wrong Android Studio, and what Open In should let you say

User: *"it looks like the Android Studio being picked up is the preview version, and not the main one.
Should we add a settings panel to configure these available apps? Also can we make them configurable per
project?"*

**The first half was a defect, not a missing preference.** Both installs answer to
`com.google.android.studio`, and `urlForApplication(withBundleIdentifier:)` returns exactly one — Launch
Services prefers the Preview. No UI could have fixed that, because the registry was keyed by bundle id
and *could not represent two installs*. [[ADR-146 Two Installs Of One App Are Two Targets]] moves to the
plural lookup, keys targets by path, and names them from the `.app` file name — because `CFBundleName` is
"Android Studio" for **both**, so the bundle's own name would have drawn the list twice with one label.

*Fix the model before designing UI on top of it.* Had the Settings pane come first, it would have
inherited a list that silently dropped half the answer and looked like a preference problem forever.

[[ADR-147 Open In Is Configured And Per-Project]] then answers the two questions the user actually asked,
and keeps them apart: **which apps exist** is a fact about this Mac (a Settings pane that *adds to*
discovery — add by path, hide, set the default), **which app to use** is a fact about the project (the
toolbar picker writes `openInByProject`, with a *Use Default (…)* row to clear it, the ADR-118 shape). The
pick is personal state, not `.clinic/` — a run configuration is the team's, but the editor you open a
checkout in is yours, and naming an app a teammate lacks is worse than saying nothing.

Verified through the accessibility tree, since Screen Recording is still declined: the pane lists all
seven targets with their locations, and a pick round-tripped — *Android Studio Preview* changed the
toolbar button, wrote `{"/Users/r0adkll": "/Applications/Android Studio Preview.app"}` to `state.json`,
and *Use Default (Android Studio)* reverted both. **The ADR-146 migration also ran against real
preferences** and turned the stored bundle id into the release build's path, which is the outcome the
user wanted.

Two notes for next time. A smoke instance gets its own `CLINIC_APP_SUPPORT` but **shares `UserDefaults`
with the live app** — harmless here (the migration is what the real app would do anyway), but a smoke run
that toggles a preference would silently edit the user's. And `make build` reports two SwiftLint failures
in the vendored CodeEdit packages; they predate this work and are not mine.

`make build` clean, 460 tests pass. Smoke instances and their App Support removed.

## 2026-09-14 — The PR panel did not crash, it gave up laying itself out

User report: opening the PR panel on the `desktop-distribution-prep` session (Campfire
`r0adkll/Campfire#1103`, branch `desktop-publication`) and scrolling down killed the app, consistently.

**There was no crash report, and that was the first finding.** Nothing in `DiagnosticReports`, ever, for
Clinic. The app was not dying on a signal — AppKit was raising an uncaught `NSGenericException`:

> The window has been marked as needing another Update Constraints in Window pass, but it has already
> had more Update Constraints in Window passes than there are views in the window.

*When there is no `.ips`, the app was not killed — it threw.* `/usr/bin/log show` with a per-PID
predicate is the tool; the distinct-PID list is what showed the restarts and gave the dying process to
read backwards from. `limit: 346, count: 352` — 352 constraint passes against 346 views.

**Then two wrong fixes, both from reading the backtrace as if it named a cause.** It does not. The trace
(`LazyLayoutViewCache.updateItemPhase` → `NSHostingView.requestUpdate` → `setNeedsUpdateConstraints`)
shows the *symptom* — a lazy container reacting — and is byte-identical whatever drives the oscillation.
Clinic's own frames appear nowhere in it except `main`.

- **Attempt 1** blamed [[ADR-090 GitHub-Rendered Bodies]]'s self-sizing web views: `ResizeObserver` →
  `@State height` → `.frame(height:)` resizing the observed element. Removed the height animation, hid
  scrollbar gutters on `table`/`pre`, added `html { overflow-y: hidden }`, widened the settle epsilon.
  No effect.
- **Attempt 2** read the `_NSConstraintBasedLayoutHostingView` in the cascade as an `NSTableView` row and
  suspected the sidebar `List`. Also wrong.

**Instrumenting settled it in one reproduction**, and should have been the first move. A temporary
`prloop` logger over web view creation, teardown and every height report, plus `onAppear`/`onDisappear`
probes on the conversation items and the sidebar rows. `notice` was raised to `error` first, because the
only Clinic entries that survive in the log store are error-level and a wasted reproduction is a wasted
round trip.

It read out clean. Four bodies made once, heights settled immediately and never moved again
(`24->2116`, `24->200`, `24->80`, `24->39`, then nothing but `drop`) — **17 seconds before the crash**.
The sidebar logged four appearances and no churn. Both suspects exonerated by their own silence. What
did churn: at the instant `body=7900` took **2116pt**, all three comments went `CONV-`; on the next
scroll they returned and then flip-flopped appear/disappear **every ~7ms** until the window gave up.

**A `LazyVStack` cannot settle on a visible range when one item is twice the viewport.** Realising the
2116pt body lengthens the content, which pushes it out of the visible band, which unrealises it, which
shortens the content, which pulls it back in. There is no fixed point, and each flip re-enters
`NSHostingView.layout`. The conversation is now a plain `VStack`. Laziness bought little here regardless
— every body in view is realised anyway, and ADR-090 already accepts that a wide-open thread is one web
view per comment. The checks tab keeps its `LazyVStack`: its rows are small, and the failure needs an
item taller than the viewport.

Both failed attempts were reverted in full rather than left in as incidental hygiene — an unverified
change sitting in a diff reads as a fix, and neither had evidence behind it.

*Read a backtrace for where the loop closes, not for what opened it.* Three reproductions went to
theories that a five-minute probe would have killed outright.

Recorded as [[ADR-148 The Conversation Is Not Lazy]], which amends ADR-090's laziness clause and is linked
from the design tree. `xcodebuild` Debug clean. **User confirmed on screen: the panel opens and scrolls
without dying.**

## 2026-09-14 — The home screen was frozen by the view next to it

User: *"Small visual bug I noticed. On the empty screen, when I collapse the sidebar the empty content is
no longer centered."*

It would not reproduce. A freshly launched window, collapsed by the toolbar button, by dragging the
divider to the edge, at 1800 pt, at 1100 pt, in full screen — the column measured dead centre every time,
to the pixel. The missing precondition was a tab: **launch, ⌘T, ⌘W, then collapse**, and the column sits
180 pt left of centre and stays there through a window resize.

Geometry printed on screen, one readout per container, placed the boundary in one build.
`HomeScreen`'s own `.frame(maxWidth: .infinity)` tracked the pane correctly (1436 @ x=364 open,
1800 @ x=0 collapsed). Everything *below* that frame kept the width it was first handed — 1800 while the
pane was 1436, 1436 while the pane was 1800. Not stale by one change: frozen.

Three fixes inside `HomeScreen` all failed, and that was the useful part. `onGeometryChange` instead of
the `GeometryReader` changed nothing, so the reader was a symptom. `ViewThatFits`, drawing no scroll view
when the column fits, changed nothing, so the `ScrollView` was not it either. Sizing the column from a
measured pane produced a measure→resize→measure loop with the window thrashing on screen. **A frozen
SwiftUI layout is frozen by a sibling, not by itself.**

The sibling is `TerminalStack`, the `NSViewRepresentable` in the same `ZStack`. Once it has hosted a tab
content view and been emptied again, it stops the stack's other children being re-proposed a width.
`sizeThatFits` returning the proposal made it worse (a representable is handed the *window's* width
there, so the column went 180 pt the other way); `.frame(maxWidth: .infinity)` on it did nothing, since
the stack was already told to fill — what matters is what it does to its siblings.

The fix is one `if`: mount the stack only while this window has a live tab. With none there is nothing to
keep mounted; the invariant ADR-019 and ADR-072 protect is that a *live tab's* surface survives being
switched away from. Content views belong to their `Tab`, so the next ⌘T re-parents rather than recreates,
and a tab moved between windows still lands wherever `sync` calls `addSubview` first. `HomeScreen` is
untouched.

Verified by measuring rendered pixels rather than by eye: content centre equals pane centre in both
states across repeated toggles, a shell opens and fills the pane, and one reopened after every tab was
closed works. Recorded as [[ADR-149 An Empty Terminal Stack Freezes The Pane]], linked from the design
tree. `xcodebuild` Debug clean.

## 2026-09-14 — Caffeine lets the display sleep, on purpose

User: *"When I have it enabled I wouldn't expect my devices screen to sleep, but it does."*

Not a bug, and worth writing down because the code reads like an omission. `CaffeineController.apply`
takes exactly one assertion — `beginActivity([.idleSystemSleepDisabled])`, i.e. `PreventUserIdleSystemSleep` —
which keeps the *Mac* up on its idle timer and says nothing about the panel. `NSActivityOptions` has no
display member at all; `PreventUserIdleDisplaySleep` is only reachable through
`IOPMAssertionCreateWithName`, which Clinic never calls. [[ADR-075 Caffeine Mode]] said so from the start
("the display may still sleep"), but a reader who arrives at `Caffeine.swift` first sees one option where
they expected two.

Walked the rest of the mechanism to be sure nothing else was leaking: the reason string *is* the state
(nil off, `Clinic caffeine mode` always-on, `…: an agent is working` agent-based), the activity is only
ended and rebegun when that string changes, and the name is what `pmset -g assertions` prints, so the
holding mode is visible from outside. Agent Based counts a session once across its tab (`state == .working`)
and its detached agent (`isWorking`), per [[ADR-119 Caffeine Persists And Can Wait For Agents]].

**The user reviewed the behaviour and chose to keep it**: the machine stays awake behind a dark screen and
the agent keeps working, which is the point; burning the display all night is not. So a display assertion
is *declined*, not deferred — if it is ever wanted it belongs on its own toggle and its own ADR superseding
part of ADR-075, never folded into the existing switch. No code changed.

Then, same session: *"I do like the single glyph design for the menu bar caffeine indicator, but I don't
find its states and agent-only modes super intuitive."*

The diagnosis is that ADR-119's table put **two independent facts on one axis**: which mode is set, and
whether the assertion is held right now. Off and *Agent Based, waiting* were literally the same glyph
separated by tint — and waiting is where an agent-based day mostly sits, so caffeine looked off while it
was on. `.fill` meanwhile meant "on" in one mode and nothing in the other.

Split them: **shape is the mode** (steam marks the agent mode), **weight is right now**. Renamed the
modes *Always* and *While Agents Work*, since both then finish "keep the Mac awake…" where *Agent Based*
named a mechanism.

**The useful part was rendering the candidates instead of reasoning about them**, twice over.

The first build made weight an alpha: solid at full strength while holding, outline at 0.55 while armed.
Rendering three candidate rows side by side at 4× caught that fill *alone* could not carry it — the waves
are most of the steaming glyph and identical in both variants, so `cup.and.heat.waves` beside
`cup.and.heat.waves.fill` read as one cup.

Then the user, seeing it live: *"The glyph switch is really throwing me."* The real fault was upstream of
the alpha. Shape meant the *live* mode, so off was always the plain cup — and in the agent mode one click
changed shape **and** colour at once, which reads as the icon being swapped rather than a state changing.
Fix: shape belongs to the mode and persists through off (`onlyWhileWorking` already persists), so the
click moves colour alone. That freed the holding channel, and **motion took it**: a working cup fills and
pulses (0.9 s easeInOut, 1 → 0.4, the shape of Apple's `.pulse`, which can't be used directly because
`glyph` draws into a plain canvas and the image stops being a symbol image). Opacity goes back to full
strength everywhere, so a waiting cup no longer looks half-disabled.

Lesson worth keeping: **when a single click changes two channels at once, the icon reads as replaced, not
changed.** Pick one channel for the thing the click controls, and let identity stay put.

Also checked the metrics rather than assuming: all four symbols fit the fixed 24×18 canvas, and every
agent-mode glyph is 20 pt wide, so nothing that mode does shifts the toolbar. A smoke instance has no
agent to count, so the working cup could not be photographed at all — added
**`-ClinicCaffeineFakeWorking <n>`**, gated on `ClinicPaths.isSmokeInstance` because UserDefaults is
shared with the live app (ADR-038). With it every state in the table was shot in the real toolbar,
the pulse included, as a burst of frames 220 ms apart showing the cup breathe.

Two smaller things landed with it: each mode's row now wears its own cup (toolbar popover and the status
item's NSMenu), so the glyph is learned where the choice is made; and the popover carries the note *"The
display sleeps on its own schedule either way."* — the question that opened this session, answered where
it is asked instead of in an ADR. The waiting status line was shortened to fit one line, because the
status item draws the same string in an NSMenu header, which truncates rather than wraps.

Recorded as [[ADR-150 The Caffeine Cup Says Mode And Grip]], which partly supersedes ADR-119; linked from
the design tree. `xcodebuild` Debug clean.

Then: *"What options do we have for styling/coloring the pillbox in the menu bar?"* — the glass capsule
ADR-123 puts around each split toolbar control. Read the API surface out of the SDK rather than from
memory: `Glass` is `.regular`/`.clear`/`.identity` plus `.tint(Color?)` and `.interactive(Bool)`, and
`glassEffect(_:in:)` takes no `isEnabled:`, so a conditional capsule branches the modifier.

The user chose a wash that tracks **the assertion, not the switch**: lit only while the Mac is actually
being held awake. Then four treatments, all rendered in the real toolbar:

- **`Glass.tint`** — swept 0.16 → 1.0. **It changes brightness, not hue.** At 0.16 the capsule reads as
  *less* present than plain glass; even at 1.0 it is a lighter grey pill, never an accent one. Worth
  remembering: on dark glass, tint is a "selected" look, not a colour.
- **Accent ring** — reads as a focus ring, and circles the chevron too.
- **Accent overlay** — dulls every glyph it covers; the chevron went pink.
- **Accent wash behind the content, above the glass** (`.background` before `.glassEffect`) — the
  capsule takes the colour, the cup and chevron stay crisp. **Chosen**, at ADR-111's 16 %; a second
  sweep showed 50 % starts washing out the accent cup, which is exactly the problem ADR-111 solves by
  turning its glyph white.

**The layering is the whole lesson**: over the content dulls it, under the glass is frosted away, between
them is the only place a wash works.

Recorded as [[ADR-151 The Caffeine Capsule Lights While It Holds]], linked from the design tree.
`xcodebuild` Debug clean.

Light appearance was the one thing the harness could not check — `-AppleInterfaceStyle Light` does not
switch a smoke instance, and the system setting was left alone — so it went into the ADR as an open item
rather than an assumption. **The user then confirmed both appearances on screen**, and 16 % holds for
both: one constant, no appearance-dependent pair. The harness limitation is worth remembering; the open
item is closed.

## 2026-09-14 — Clinic gets its own theme and accent

*"Lets add some 'Appearance' settings that lets the user override the accent color and theme modes
(light/dark/system)."* The theme was the easy half: `NSApp.appearance` moves every window, sheet and
control at once, and the terminal now follows too — `Appearance` observes `effectiveAppearance` and calls
`ghostty_app_set_color_scheme`, and `TabStore` answers libghostty's soft `reload_config` by handing back
the current config so a `theme = light:…,dark:…` re-evaluates (nothing had ever answered that action).

The accent took three rounds, each settled by a screenshot rather than the docs:

1. **The documented routes don't do it.** `swiftc` harnesses first: a per-app `AppleAccentColor` default
   *does* colour `controlAccentColor` — but only at launch; posting `AppleColorPreferencesChangedNotification`
   changes nothing in-process. `Color.accentColor` ignores `.tint()`. It *did* follow the deprecated
   `.accentColor()` under `ImageRenderer`, so that went on every root.
2. **`ImageRenderer` lied.** In the real app, with `.accentColor()` + `.tint()` on both scenes, the tiles
   stayed red while the segmented picker went purple — and the purple was the launch default the previous
   smoke run had written, not the modifier. Moving the modifiers inside the `NavigationSplitView` columns
   changed nothing. `Color.accentColor` in a real window follows only what AppKit read at launch.
3. **So the accent is a Clinic colour.** `Color.accent` — a `@MainActor` static reading `Appearance.shared`,
   tracked by Observation — replaced 105 `Color.accentColor` and five shorthand `.accentColor` sites;
   `.tint` stays on every hosting root (both scenes, the file and image windows, and the panel's four
   `NSHostingView`s via `inject`) for the controls that read it; the three `controlAccentColor` AppKit sites
   read `Appearance.shared.nsAccentColor`. A launch with a custom teal turned every tile, link, the picker
   and the caffeine cup teal at once; *Blue* pressed via the accessibility API turned them all blue live.

AppKit-drawn switches, checkboxes and selection fills still read `controlAccentColor`, so a named accent
also writes `AppleAccentColor` into Clinic's domain (custom → nearest of the eight) and the pane's footer
says those catch up at the next launch, only while that is true. One wrinkle that fell out: once the app
has written that key, `controlAccentColor` no longer *is* the Mac's accent, so the System swatch reads the
global domain instead.

Smoke lessons: a smoke instance with a non-system accent writes `AppleAccentColor` into the **real**
`com.r0adkll.clinic` domain on start — deleted `ClinicAccent`, `ClinicTheme`, `AppleAccentColor` afterwards
and checked the domain. Screen Recording was back, so screenshots worked; the AX tool found the smoke
process by its `CLINIC_APP_SUPPORT` value (`clinic-appr`, its own dir), not by `clinic-smoke`, whose
sockets belonged to an earlier session.

Recorded as [[ADR-152 Clinic Has Its Own Theme And Accent]], linked from the design tree. `xcodebuild`
Debug clean (one pre-existing warning in `EditorPanel.swift`); `swift test` — 460 pass.

Follow-up: *"the theme options should just be the options under the header and not double state
'Theme'"* — the segmented picker's row label is hidden (`labelsHidden()`, an accessibility label kept),
so the control fills the row under the section header alone, the same rule ADR-108 applied to the pane
title. And a cleanup lesson: the first `defaults delete` after killing the smoke instance lost the race
with the dying process flushing its defaults, so the next run came up blue. Kill, wait, then delete.

Then: *"looks like the sidebar item highlights are still the system accent"* — the AppKit selection fill,
which the ADR had written off as read-once-at-launch. Wrong: AppKit re-reads the app's `AppleAccentColor`
on the distributed **`AppleAquaColorVariantChanged`**. The first harness had posted
`AppleColorPreferencesChangedNotification` (nothing); a second posted all three names System Settings sends
and worked; five variants isolated the one that matters — not the wait, not `synchronize()`, not the
"color preferences" name. `controlAccentColor`, `selectedContentBackgroundColor` and
`keyboardFocusIndicatorColor` all follow, graphite and removal included. `applyAccentDefault` now posts it,
the "next launch" footer is gone (a custom colour's footer names the nearest standard accent instead), and
the user's live sidebar selection went blue without a relaunch. Two smoke-run notes: the notification is
system-wide, so a smoke instance's accent lands on the live app's switches immediately; and the AX tool
matched the *window title* "Appearance" before the sidebar row, so `select` now matches static text only.

## 2026-09-14 — Release readiness survey for 0.1.0
Planning only, no code. Took stock of what [[ADR-010 Distribution]] still owes before the first tag:
the Developer ID Application certificate, the filled `Local.xcconfig` and the `clinic-notary` profile are
all in place, `scripts/release.sh` produces a notarized, stapled `Clinic-<version>.zip`, and the debug
bundle carries no `shell-integration` files. Still open: no tag, no GitHub Release (which
`UpdateCheck` polls via `releases/latest`, so a *pre-release* would never be announced), `CURRENT_PROJECT_VERSION`
never moves, the README still says "Pre-0.1", the tap `r0adkll/homebrew-tap` has `Formula/` entries
(cargo-dist pushes them with `HOMEBREW_TAP_TOKEN`) but no `Casks/`, and the "Before tagging 0.1.0"
backlog items (hand verification, throwaway-session cleanup) are unticked. Builds are arm64-only, so the
cask needs `depends_on arch: :arm64` and `macos: ">= :sequoia"`. Proposed shape: a `scripts/publish.sh`
that runs after `make release` to tag, create the GitHub Release with the zip, and bump
`Casks/clinic.rb` in the tap by sha256 — local for 0.1.0, CI on a tag later once the cert is exportable
as a secret. To be recorded as a release-process ADR once agreed.

## 2026-09-14 — Semver, and a release that updates the tap
*"We should go ahead and move our versioning and versioning schema to semver, starting with 0.1.0. Then we
need to make it a part of the release process to update the tap repo with our Clinic's cask."*

The version now lives in one checked-in `Version.xcconfig` (`MARKETING_VERSION = 0.1.0`,
`CURRENT_PROJECT_VERSION = 1`, `#include? "Local.xcconfig"` for the team id); `project.yml` bases both
configurations on it. `scripts/version.sh` reads and validates semver for `release.sh` (which now passes
the commit count as the build number and refuses a bundle whose version disagrees or that carries
`shell-integration` files) and the new `scripts/publish.sh` / `make publish`: tag `v<version>`, GitHub
Release with the zip (`--prerelease` for a `-suffix`; the tag is the bare version, no `v`, per the user), and `Casks/clinic.rb` rewritten and pushed to
`r0adkll/homebrew-tap` as `clinic <version>` — skipped for a prerelease, since `releases/latest` skips
those too. Recorded as [[ADR-153 Versions Are Semver And A Release Updates The Tap]]; README gained an
Install section.

The find: every build so far reported **1.0**. `Info.plist` is *written* by XcodeGen from the `info:`
block, whose defaults are `1.0` / `1`; my first fix edited the plist and `make project` put 1.0 back.
The keys now go in `project.yml` as `$(MARKETING_VERSION)` / `$(CURRENT_PROJECT_VERSION)`, and a Debug
build reads 0.1.0. Had that shipped, `UpdateCheck` would have called v0.1.0 older than the running app.

Cask lint (`brew style`) wanted no platform in `desc`, `depends_on macos: :sequoia` (Homebrew 7 parses a
bare symbol as `>=`), and `launchctl` before `quit`. Not run: `make release` / `make publish` — those
happen when 0.1.0 is cut.

Follow-ups: asked whether CI could build, attach and update the tap on a GitHub-created release. It
can — six secrets (the Developer ID .p12 and its password, Apple ID, app-specific password, team id,
the tap token the other repos already carry), manual signing, a temporary keychain with Apple's
Developer ID G2 intermediate, a `release: published` trigger with a Ditto-style tag/version guard, and a
window where `releases/latest` has no zip yet. *"Lets stick with the local release flow for now."*
And the tag is the bare version — `0.1.0`, not `v0.1.0` — so `version.sh`, the cask URL and ADR-153
say so; `UpdateCheck` already tolerates either.

Then: *"could we make 'make publish' be interactive like we do for the release script in Campfire"* — read
`primary/Campfire/scripts/release` and rewrote `scripts/publish.sh` as `scripts/publish`, Python in the same
shape: five numbered steps (preflight, build via `release.sh`, smoke test, notes, publish), a spinner over
quiet subprocesses logging to `build/publish/`, `Abort` with the fix in the message, `--yes`, `--dry-run`,
plus `--reuse-build`, `--skip-smoke`, `--notes FILE`. The smoke step launches the notarized app with
`open -n -W` and `select`s on stdin, so either the app quitting or Enter moves on, then asks whether it
passed. A running Clinic makes the default an isolated `CLINIC_APP_SUPPORT` instance (the sockets lesson).
Found while testing: `pgrep -f` sees nothing from the sandboxed shell while `ps -axo comm=` lists the
Debug Clinic, so detection uses `ps`. Dry run stops at this session's dirty tree, as it should; the rest
was exercised by loading the script as a module. ADR-153 rewritten around the guided flow.

## 2026-09-14 — 0.1.0 is out; the release is titled by its version
`make publish` cut **0.1.0** end to end: build, notarize, smoke test, tag `0.1.0`, the GitHub Release with
`Clinic-0.1.0.zip`, and `Casks/clinic.rb` pushed to the tap. *"It worked!"* Two notes from looking at it on
GitHub: the release title should be just the version — *"0.1.0"*, not *"Clinic 0.1.0"* — and the body
should not repeat it, since GitHub already shows the name above the body. `scripts/publish` now titles
the release with the bare version and the notes start with the content; the live 0.1.0 release was
edited to match (`gh release edit 0.1.0 --title 0.1.0`, body with the heading removed).

## 2026-09-14 — Tasks screen "empty on first open": not reproduced
*"I noticed when testing that the Tasks screen will not load anything on its first open and tasks don't
appear until I navigate away and then back."* Read `TasksStore` / `TasksScreen` end to end, then drove a
smoke instance seeded with a copy of the real `state.json` and `work-items/` through every route to the
screen: `-ClinicScreenOnLaunch tasks`, sidebar click from Home, sidebar click with the cache deleted (cold),
the installed 0.1.0 release build under a launchd-like environment (`env -i … open`), composer → Tasks,
and a live chat tab → Tasks. Every one drew cached items at once and showed *Updated just now* within
three seconds. Nothing in the last two hours of the `tasks` log category either, so no fetch failed.

What the disk says about the live (Xcode-launched, 20:35) process: only `github-…-clinic.json` was written
after launch, by this session's composer at 20:44:51 (`composerAppeared`). A completed Tasks refresh
rewrites every source file and `resolutions.json`; those are all from 20:33, i.e. from the release build
that ran 20:32–20:35. So either the symptom was seen in that earlier process (whose refresh *did* complete
in ~2 s, which would make it a view-update failure I could not trigger) or the live process's first
refresh never reached `resolveProjects` — and no `gh` child is still alive under it, so it is not a hung
subprocess. Left open; the next occurrence needs `log stream --predicate 'subsystem == "com.r0adkll.clinic"
AND category == "tasks"'` running, and the store should log its phases at info level so that stream says
something.

Two small things found on the way, not changed: `TasksStore.retry()` clears `availability` but
`GitHubService` still answers from its 60 s cache, so Retry within a minute cannot succeed; and the
unavailable view replaces the whole content area even when cached items are loaded (the footer still
says *6 sources · 36 open* behind it).

Smoke-instance lesson (in memory too): `open --env PATH=/usr/bin:/bin:/usr/sbin:/sbin …` from this fish
session also passes `__NIX_DARWIN_SET_ENVIRONMENT_DONE=1` and `__fish_nixos_env_preinit_sourced=1`, so the
ADR-086 `fish -l -c 'printenv PATH'` probe skips nix init and never finds `~/.nix-profile/bin/gh`. That
"Can't find the gh CLI" run was an artifact; a real Finder or Xcode launch carries neither variable. Use
`env -i HOME=… SHELL=… PATH=… /usr/bin/open …` for a faithful bare launch.

## 2026-09-14 — Project icons follow their files (ADR-154)
*"When you add a new project and say generate or add a new project icon it won't update immediately …
Is there a way we can watch for that file?"* Yes: `ProjectIconCache` only ever reloaded on its own
*Use* / *Remove Generated Icon*, so an icon written by anything else waited for a relaunch. Added
`PathWatcher` to ClinicCore — kqueue vnode sources on a fixed set of paths, anchored on the nearest
existing ancestor when a path is missing, re-armed on every event so descriptors never trail an old
inode — and had the cache watch the four candidate files of every sidebar project, reloading only those
whose existence/size/mtime stamp changed. `SessionStore.rebuildProjects` feeds it the roster.

Verified in a smoke instance (`CLINIC_APP_SUPPORT=~/Library/Caches/clinic-icw`, one scratch project in
`projectsAddedAt`): creating `.clinic/icon.svg` in a repo with no `.clinic/`, overwriting it in place,
and deleting it each logged `icons: icon files changed, reloading` within ~300 ms; the bare `mkdir
.clinic` did not, which is the stamp filter working. Four `PathWatcherTests` cover anchor climbing, a
missing file appearing then being rewritten, a missing intermediate directory, and deletion.
## 2026-09-14 — The model pickers offer Fable
*"I've noticed that we don't surface the Fable models in our model pickers."* Four hand-written alias
lists — footer chip, composer, Settings, automation editor — all said *sonnet, opus, haiku*; the CLI
(2.1.272) accepts `fable` too (`--help` names it first, `/model` lists `fable` and `fable[1m]`). Now one
list, `ModelAlias.all` = *fable, opus, sonnet, haiku*, read by all four, and the composer's alias-or-custom
check reads it as well. `[1m]` variants stay behind *Custom…*. Recorded as [[ADR-155 The Model Pickers
Offer Every CLI Alias]], superseding ADR-064's list. Seen, not changed: the Settings *Default model*
preference is written and never read. Worktree setup for the build: the gitignored `GhosttyKit.xcframework`
and `Local.xcconfig` had to come from the main checkout (linked and copied).
## 2026-09-15 — The Checks tab's empty state sits in the middle
*"The PR check's panel empty content is not centered."* `PRPage.checks` built the "No checks reported"
`ContentUnavailableView` as the last child of the pane's leading-aligned `LazyVStack`, so it hugged the
left edge and sat just under the freshness line rather than in the pane. A `ContentUnavailableView`
centres itself in whatever it is given, and inside that stack it was given its own ideal size. Split the
two cases: with no checks the pane is a plain `VStack` of the freshness line over the view at
`maxWidth/maxHeight: .infinity`; with checks it is the scroller as before. The freshness line stays in
the empty case — when nothing is reported, when we last looked *is* the news. No ADR change; ADR-091 and
ADR-116 say what the tab contains, not how an empty one is laid out.
## 2026-09-16 — Exploring a Card format for sidebar sessions
*"Let's consider the current state/rendering of sessions in the sidebar the 'Compact' … explore a design of a
larger 'Card' format"* with sub-agents, runs, PRs and other live children. Exploration only, no code and no
ADR yet. Mockup published as an artifact (Compact / Cards / Automatic, card anatomy, child sources, open
questions). Found on disk with CLI 2.1.273: subagents write `<session>/subagents/agent-<id>.jsonl` plus a
`.meta.json` (`agentType`, `description`, `toolUseId`, `spawnDepth`); background Bash returns
`toolUseResult.backgroundTaskId` and ends with a `queue-operation` carrying `<task-notification>…<status>`;
idle sessions carry a `system`/`away_summary` recap. The binary contains `SubagentStart`/`SubagentStop`
(and `TaskCreated`/`TaskCompleted`) hook events, none of which ADR-027 installs.
## 2026-09-16 — Sessions can be cards
*"This looks great, let's implement it"*, after the mockup above. Recorded as [[ADR-156 Sessions Can Be Cards]].
Probed with CLI 2.1.273 first: every `Agent` launches async (`status: async_launched`, `agentId`, turns in
`<session>/subagents/agent-<id>.jsonl` + `.meta.json`); background `Bash` returns `backgroundTaskId`; `Monitor`
returns `taskId`; all three end with a `<task-notification>` (`tool-use-id`, `task-id`, `status`) written as a
`queue-operation`, a `queued_command` attachment and/or a user record with `origin.kind: task-notification`;
`away_summary` is the recap; a `model` attachment carries the marketing name. The mockup proposed installing
`SubagentStart`/`SubagentStop`, but the transcript already carries the same facts (and reaches detached agents),
so ADR-027 is unchanged. Built: `SessionActivity` + `TranscriptFollower` + `ModelName` (ClinicCore, with tests),
`SessionSummary.recap`, `ClinicState.spawnedBy` (written by `start_session`), `GhosttySurfaceView.foregroundJobName`,
`SessionActivityStore`, `SessionCard`/`SessionCardSlot`, a shared `SessionLeadingGlyph`/`SessionBadges`/
`SessionHoverActions`, View ▸ Session Rows and a toolbar menu. Smoke instance (isolated app support +
`CLAUDE_CONFIG_DIR`, synthetic transcript, rows selected and children pressed through the AX API) found an
unframed `SpinningArc` filling the row and a closed session's open round not raising its glyph; both fixed and
re-shot. Not checked: orange/red on a *key* window's accent selection. `ClinicSessionRowStyle` was not written to
the real domain.
## 2026-09-16 — The status line reports context
*"Can the claude code session not report its context %?"* It can: the `statusLine` command's stdin (schema in the
2.1.273 binary) has `context_window.used_percentage` and `context_window_size`, plus live `model.display_name` and
`effort.level`; ADR-156 had only looked at the transcript. Clinic's `--settings` outranks the user's `statusLine`
(here Orca's `claude-statusline.sh`); the user said to clobber it, since Clinic replicates what Orca does. Recorded
as [[ADR-157 The Status Line Reports Context]]. Built: `HookSettings` registers `statusLine` → `clinic-hook
statusline <sock>` (stamps `hook_event_name: StatusLine`, forwards, prints nothing); `StatusLineReport` on
`HookEvent` (+ decoding and settings tests); `Tab.statusLine`; the card prefers the report's percentage, model and
effort. Checked against the real CLI by running `claude --model haiku --settings …` in a Python pty (`script` fails
without a controlling tty; `--no-session-persistence` is print-only) with the helper aimed at a throwaway socket:
`used_percentage` null before the reply, 16 after, window 200000, no status line drawn. The run left one short
discovered transcript under the clinic project.
## 2026-09-16 — Card meta line and padding
*"extra padding at the bottom … long branch names will push the context % offscreen … use the progress bar like
from the design artifact instead."* Recorded as [[ADR-158 The Card's Meta Line Gives Way And Draws A Gauge]].
Reproduced in a smoke instance (a 63-char branch, only a PR child, a status line payload written straight to the
smoke `hook.sock`). The padding was the children's hairline: a bare `Rectangle` as a sibling is greedy, so it ran
~18 pt past the last child and also cut a two-line recap to one. Now a `background` of the stack. The overflow was
the branch holding `layoutPriority(1)`; now the branch and path truncate first, model/effort at 1, the gauge fixed
at 2. "42% context" became `ContextGauge` (26×4 capsule + "42%", tooltip names the window); the fallback reads
"84k tokens". Re-shot at full resolution after both fixes.
## 2026-09-16 — How Clinic presents itself
Tested the cards with two rounds of four Haiku subagents drafting taglines, then *"Grill me about these tag lines
and a potential product site"* (four rounds through the Grill pane, every recommendation accepted) and *"Let's do
it."* Recorded as [[ADR-159 How Clinic Presents Itself]]. README rewritten (tagline, subheading, dark/light
`<picture>`, brew line, five bullets, Credits for Collins); cask desc in `scripts/publish` → "Session manager for
Claude Code". `make screenshots` (`scripts/screenshots/`): `fixtures.py` stages three invented git repos, transcripts
and state; the app runs as a copy re-identified `com.r0adkll.clinic.screenshots` so no preference reaches the live
app; the real CLI resumes the transcript with a pre-approved placeholder key and `ANTHROPIC_BASE_URL` on a closed
port; `hooks.py` sends working/permission/status-line states; `social-preview.swift` composes 1280×640. New smoke
args: multi-id `-ClinicOpenSessionOnLaunch`, `-ClinicShowPaneOnLaunch`, `-ClinicWindowContentSize`,
`-ClinicSkipNotificationPermission`. Iterations each fixed by a re-shoot: inactive window (dropped `-g`); a staged
background shell made the resumed CLI retry a turn ("Connection refused"); header scrolled off with more history;
the 8 s notification card; the social crop read buffer rows bottom-up and the icon tile vanished on its own colour.
Found and fixed a Diff pane bug: the first file change of a new turn refreshed the turn list but decided to skip
the diff beforehand. The SwiftLint build plugin's nested `sandbox-exec` fails from this tool's unsandboxed shell yet
the build still succeeds, so the script checks for `** BUILD SUCCEEDED **`. Then, with the user's go-ahead: GitHub About set to
"All your Claude Code sessions, in good hands" and topics claude-code, macos, ghostty, swiftui, ai-agents (`gh repo edit`,
read back). The cask desc waits for the next `make publish`; the user uploads the social preview by hand.
Also this session: the log entries for 09-16 were each written *over* the one before instead of beside it (an
insert that dropped the tail); rebuilt from their text before committing.
## 2026-09-16 — README header centred, with the icon
*"putting the icon at the top, the app name under it, then the tagline … The first three should be horizontally
centered."* `<p align="center">` icon (128 pt, `.github/assets/icon.png`, now copied by `make screenshots`),
`<h1 align="center">Clinic`, and the tagline with the subheading under a `<br>`. Recorded as an addition to
[[ADR-159 How Clinic Presents Itself]]; the order it set is unchanged.
## 2026-09-16 — Composer drafts and saved prompts
*"save any typed text in the new session screen as a draft if we close it (per project) and maybe a way to save
prompts as drafts that we could pull from again."* Recorded as [[ADR-160 Composer Drafts Persist And Prompts Can Be
Saved]]. Chose the defaults without a grill: ✕ now closes (it said *Discard (⌘W)* while ⌘W kept the text), Discard
Draft sits in the footer, saved prompts are text only and scoped to one project or every project. `ComposerLibrary`
+ `ComposerLibraryStore` in ClinicCore (8 tests), `composer.json` beside `state.json` so typing never rewrites state
or redraws the sidebar. Smoke instance in `~/Library/Caches/clinic-drafts`, driven through the accessibility API with
`-ClinicDraftPromptOnLaunch`: draft on disk, bookmark saved it, ✕ + kill + relaunch restored the text, Discard Draft
emptied `drafts` and kept the saved prompt. Defaults domain unchanged; the smoke dir was deleted.
## 2026-09-16 — Draft mark and saved prompt editor
*"Let's do #1, #2 (For this lets just do something on the new session screen and skip a settings pane)"*, from
ADR-160's not-in-v1 list. Recorded as [[ADR-161 Drafts Show In The Sidebar And Saved Prompts Are Edited In The
Composer]]. Pencil mark on the project header, *Continue Draft* / *Discard Draft* in the project menu and the empty
project's placeholder row; a *Saved Prompts* popover (title, text, scope, delete, drag to reorder per section).
`movePrompts` is hand-written because `move(fromOffsets:toOffset:)` is SwiftUI's. Smoke instance seeded with a
`state.json` + `composer.json`, driven through AX: mark, popover, delete, scope and Discard Draft verified on disk.
Setting a title through `AXValue` updated the field but never reached the SwiftUI binding, so title editing is
covered only by the unit test. Defaults domain unchanged; smoke dirs deleted.
## 2026-09-16 — Spinner bobbing on session cards
*"Now on the session in progress the rotating indicator is bouncing up and down"*. `SpinningArc` and `PulsingDot`
used `.animation(_:value:)`, which puts the repeating animation on everything that changes in the same update as
`onAppear`. On a card that includes the row's layout still settling, so the glyph's position animated forever too. Both
now use the scoped `.animation(_:body:)` form, so only the rotation (or scale and opacity) repeats. Builds; not
checked by eye in a smoke instance.
## 2026-09-16 — PR panel session actions disabled on a finished session
*"in my most recent campfire session the new PR had merge conflicts, and the action to fix them was on the panel
but disabled"*. The actions were gated on `tab.state == .idle`, but ~60 s after `Stop` the CLI sends `idle_prompt`,
which ADR-026 maps to `waitingForInput`. Claude is still at its prompt then, so any session looked at a minute after
it finished (the usual case for a PR that later conflicts) had every "type into the session" control disabled. The
state machine is unchanged; `SessionStateMachine.waitingOn` / `acceptsPrompt` (3 tests) record which notification
the tab is waiting on, and `Tab.isAtPrompt` accepts `idle` or `waitingForInput` on `idle_prompt`, not a dialog. The
same gate now covers the PR actions, model and effort chips, Background (menu, close sheet, quit), *Fix with Claude*
and `sendSlashCommand`. The sidebar's attention colours still read the raw state. Builds and tests pass; not checked
in a running instance against a real `idle_prompt`.
## 2026-09-16 — Usage panel stops asking for the Keychain
*"The usage panel is repeatedly asking me for my login to update. Is there anyway we can reduce / avoid this?"*
Recorded as [[ADR-162 Plan Usage Comes From The Status Line First]]. From the 2.1.273 binary: the CLI reads and writes
`Claude Code-credentials` with `security` (`add-generic-password -U`). The status line's `rate_limits` carries only
`five_hour` / `seven_day` (plus `spend_limit` behind a gateway), built from `anthropic-ratelimit-unified-*` headers.
The per-model "Fable" window exists only in the endpoint's `limits[]`. Orca (stablyai/orca) forwards `rate_limits`
from its status line and reads the token by running `security`. `/usr/bin/security find-generic-password -w` from a
shell returned at once with no dialog (only the JSON's keys were printed). Built: `StatusLineReport` decodes the
windows, `LiveRateLimits` + `UsageSnapshot.combining` (1 new test, 1 extended), TabStore forwards every report to
`UsageService`, the token is read via `security` and held until expiry, the poll is 15 min, and the panel and the
Preferences toggle work before connecting. 496 core tests pass, app builds. Not checked in a running instance: this
session runs in the live app, so relaunching it is left to the user.
## 2026-09-17 — GitHub stacked pull requests
*"Is it possible to support Githubs new PR Stacks feature in our UI?"*, then *"Lets do it"*. Recorded as [[ADR-163 A
Pull Request Knows Its Stack]]. Research findings:
- Stacks went into public preview on 2026-07-30.
- GraphQL `PullRequest.stack` / `stackEntry` are read-only. `gh pr view --json` has no stack field.
- The legacy merge (what `gh pr merge` calls) cannot merge a stack. Only `PUT …/pulls/{n}/merge-async` can,
  polled with `GET …/merge-async/{uuid}`. It is in the default API version.
- Auto-merge is unsupported for stacked PRs.
- The query was checked live on `cli/cli` stack #14457 and `github/gh-stack` #476. A server without the field
  fails the whole query with `undefinedField`.

Built:
- `PullRequestStack` (parse, `Entry.mark`, `landsWith`, `ordered`) and `AsyncMergeResult`.
- `GitHubService.stack` (a host without the field is remembered for the launch), `mergeStacked` with the
  testable `settle` loop, and `PullRequestRefresh.needsStack`.
- `PullRequestStatus` gains its stack lines, lower-layer blockers and `canAutoMerge`.
- `PRStore` caches stacks and `mergeStacked` re-reads every layer. `PRStackMap` sits above the merge box.
- Footer chips and card rows are ordered by stack position. Open `.pr` panes outside the session's list are
  polled too.

30 new tests, 523 core tests pass, app builds. Smoke instance (`~/Library/Caches/clinic-stk`, deleted) against
live `cli/cli` #14450 and #14452: map, status lines, disabled merge and ordering all as the ADR says. Not
driven: clicking a layer, and a real stacked merge. Defaults domain unchanged.
## 2026-09-17 — The merge box follows the repository's settings
*"the PR merge options don't respect the repository settings … our panel should respect whatever setting is
set. Also … we should make the "merge" button clearer"* for stacked PRs. Recorded as [[ADR-164 The Merge Box
Offers What The Repository Allows]].

Research: GraphQL `Repository.{mergeCommit,squashMerge,rebaseMerge,autoMerge}Allowed` and
`viewerDefaultMergeMethod` answer for a READ viewer (`cli/cli`). GitHub's stack docs say stacks support every
method but do not give the stacked button's wording.

Built:
- `RepositoryMergeOptions` (parse, `method(preferred:)`, `.unrestricted`).
- `GitHubService.mergeOptions` and `PullRequestRefresh.needsMergeOptions` (600 s).
- `PRStore` caches the options per repository and forgets them after a failed merge.
- `PullRequestStatus.offersAutoMerge`, and `CodeHost.mergeTitle(_:count:)`.
- `MergeSplitButton` lists only the allowed methods and drops its caret for one. The auto-merge button is
  hidden in a stack or a repository without auto-merge.
- A footer on Settings' *Merge with*.

9 new tests plus CodeHost expectations, 532 core tests pass, app builds. Smoke instance (`~/Library/Caches/clinic-mrg`,
opened with `-ClinicOpenSessionOnLaunch` and `-ClinicOpenPRPageOnLaunch`, no clicks) against `cli/cli` #14452 and
`r0adkll/upload-google-play` #288: both as the ADR says. It wrote `ClinicPanelWidth` and the sidebar split frames into
the real domain; both were written back and the domain diffed identical to the export taken before.

## 2026-09-17 — Git Pull says what arrived
*"The git pull dialog leaves a-lot to be desired."* Recorded as [[ADR-165 Git Pull Says What Arrived]].

Before: a warning `NSAlert` of git's raw stdout, even on success, with no progress while git ran, and
`GitError`'s description on failure.

Built:
- `GitRepository.pullReport` with `GitPullReport`, `GitPullFailure.classify` and `GitPullError`, replacing `pull()`.
- `PullSheet` with running, up-to-date, pulled and refused states.
- *Open Shell Here*, *Try Again*, and *Check Out main* for a deleted upstream.
- `-ClinicPullOnLaunch`.

12 new tests (classifier samples, plus real bare-remote clones for each outcome). 544 core tests pass and the
app builds. Smoke instance (`~/Library/Caches/clinic-pl`, deleted) against scratch repos in five states: all
render as the ADR says. The defaults domain diffed identical to the export taken before the run. Not driven:
clicking the buttons.

## 2026-09-18 — Sessions no longer stick on `working` (ADR-166, ADR-167)
User: the hooks "kinda disconnect" and sessions stay `working` while idle; look at orca and Collins. Then: "Lets do it".

Research is in [[Session State Reliability]]. The facts that decided the design were measured, not read: the real
CLI (2.1.276) in a pty with every hook forwarded to a logging socket and every OSC recorded. The timeline is the
table in [[ADR-166 Session State Has More Than One Witness]]. What it showed: Esc fires no hook but clears OSC 9;4
in 60 ms; `/clear` changes the `session_id`, which marked the tab `exited` and dropped every later hook;
`PreToolUse` arrives *before* `PermissionRequest`, so an approved permission stayed orange; a background task's
wake-up does fire `UserPromptSubmit`, so that suspected gap was not real.

Built:
- `TerminalWitness` (ClinicCore): OSC 9;4 ends a turn after 3 s and starts one after 1.5 s, a spinner title ends
  `waitingForPermission`, a transcript `turn_duration` or interrupt record ends a state that began before it.
- `TabStore`: one `transition` for hooks and witnesses, `/clear` re-keys the tab, `tab(routing:)` for the MCP shim's
  old id, dropped hooks and corrections logged at `notice`.
- Reducer: `SessionStart(compact)` and `SessionEnd(clear)` change nothing.
- `SocketClaim` and `HookServer` (ADR-167): a second instance takes `hook-<pid>.sock` and its own settings files, the
  server re-binds a lost path, `stop` unlinks only its own inode, 1 s receive timeout, backlog 256.
  `MCPServer` sets `SO_NOSIGPIPE`.
- `clinic-hook` retries the connect for six seconds (150 ms for `PreToolUse` and `SessionEnd`).
- `HookSettings` forces `terminalProgressBarEnabled` and raises the hook timeout to 15.
- Seams: `-ClinicSessionOnLaunch`, `-ClinicSessionPrompt`, `-ClinicSessionModel`, `-ClinicInterruptAfter`.

20 new tests; 564 core tests pass and the app builds. Smoke instances on `~/Library/Caches/clinic-sw` (deleted):
an interrupted session with no `Stop` in its hook trace went `idle` 3 s later, logged as "terminal progress moved …
no hook did"; a second instance on the same directory came up on `hook-65022.sock` and took nothing from the first;
the next launch swept a killed instance's files. The smoke runs wrote the window and split frames into the real
defaults domain; both were written back. They left one short transcript under the clinic project.
Not driven in the app: `/clear`, the permission title, the transcript witness.

## 2026-09-18 — Projects can be cloned from a git URL (ADR-168)
User: "It would be nice if we could import projects from git (ssh/https) urls".

Every Add Project ended in one folder picker, so a repository not on this Mac meant a trip to a terminal. Now
there is a Clone sheet in the manner of ADR-165's Pull sheet.

Built:
- `GitRemoteURL` (ClinicCore): parses https, ssh, git and scp-like URLs, `git clone …` lines, bare
  `host/owner/repo` and browser addresses; refuses leading `-`, `ext::`, `file://`. `sshProbeCommand` only for
  plain-word users and hosts, because it is typed into a shell.
- `GitClone` (ClinicCore): `run` with streamed `GitCloneProgress`, cancellation by `SIGTERM`, `GitCloneFailure`
  classifier, `destination(at:)`, `commonParent(of:)`. `GitProcess.environment` is now shared.
- `CloneSheet` with form, cloning, done and refused states; `CloneRouting` presents it.
- `AddProjectMenu` in the sidebar and a menu card on the home screen (*Add Folder…*, *Clone from URL…*), a link
  on first launch, *Clone…* in the New Session sheet, two File menu items, and web-address drops.
- `-ClinicCloneOnLaunch`, `-ClinicCloneStartOnLaunch`, `-ClinicCloneDirectory`.

16 new tests (parser, progress, classifier, destination, and real clones from a local bare remote, including
cancel). 580 core tests pass and the app builds. The fixture commit needs `commit.gpgsign=false`: without it
the test waited 60 s on the signing prompt and failed. Smoke instance on `~/Library/Caches/clinic-cl` (deleted):
real HTTPS and SSH clones from github.com, a missing repository, *Edit…*, *already a project*, both menus.
`ClinicCloneDirectory` was written to the real defaults domain and deleted; the domain diffed identical
afterwards. Not driven: *Stop* in the app, the New Session hand-off, the drops, a host key refusal.

## 2026-09-19 — Preparing 0.2.0 (ADR-153)
User: "I want to prepare the next release for Clinic, 0.2.0", then "Lets do the version bump, hook string fix,
and log entry".

Took stock first. 18 first-parent commits since the `0.1.0` tag (ADR-154 to ADR-168), tree clean, CI green on
`0378d60`. `scripts/publish --dry-run --yes` passed `main`, `gh`, the Developer ID certificate and the
`clinic-notary` profile, and stopped only at "tag 0.1.0 already exists". The tap's README regenerates itself
from the cask by its own workflow, so a release need not touch it.

Done:
- `Version.xcconfig`: `MARKETING_VERSION` 0.1.0 → **0.2.0**.
- `clinic-hook` said `"version": "0.1.0"` in its MCP `serverInfo`, a second copy of the version that ADR-153
  exists to prevent. It now reads `CFBundleShortVersionString` from `Bundle.main`: the shim is embedded in
  `Clinic.app/Contents/MacOS`, so `Bundle.main` is the app. No build settings changed. Run loose from a build
  folder there is no plist and it says `0.0.0`.

Verified: `make build` succeeds and the Debug plist reads 0.2.0. An `initialize` request piped to the embedded
shim, with a socket path that does not exist so the live app was not involved, answered
`serverInfo.version` `0.2.0`; the loose binary answered `0.0.0`.

Not done, for the user at the keyboard: `make publish` (build, notarize, smoke test, notes, tag, Release,
cask). Worth doing in the smoke test: the paths the last two entries left undriven (*Stop* during a clone,
the New Session hand-off, URL drops, `/clear`, the transcript witness). The README hero images date from
2026-09-16 and predate the Pull, Clone and merge box work; `make screenshots` re-shoots them. The backlog's
"Before tagging 0.1.0" section is stale.

### Later the same day — publish can be told the version (ADR-169)
User, mid-session: "it would be nice if we had a script or make command to update and publish to a specific
version, automatically making the edits and committing them b4 cutting the release".

`scripts/publish` takes an optional `VERSION` and `make publish VERSION=0.3.0 ARGS="--dry-run"` passes it
through. The bump is the last act of preflight, so nothing is committed on a machine that could not release:
the one line in `Version.xcconfig` is rewritten, re-read, and committed alone as
`Bump the version to <version> (ADR-169)`, which goes to origin with the tag. Preflight now also refuses a
version that does not come after the last tag in semver order, fetches before it looks at tags, and the
generated notes skip the bump subject. README, the design tree and the comment in `Version.xcconfig` say so.

Verified by module load (ordering, refusals), dry runs through `make` in the repo, and a real bump in a
throwaway clone with `step_preflight` called directly so no build ran; details in the ADR. Not run: a whole
release through the argument. 0.2.0 is already bumped, so cutting it is plain `make publish`.

## 2026-09-24 — The Diff panel follows the last change (ADR-170)
User: the Diff panel "almost never" shows a turn's diff, and the other scopes don't reliably show diffs either.

Read against the recorded snapshots for this repo (58 sessions, 294 turns) and the unified log:
- "Latest turn" was the newest turn, and 136 of 294 turns changed nothing (questions, *commit and push*). The
  default view was blank in 29 of 53 sessions. The menu's `+n −n` never loaded, because `.onTapGesture` on a
  `Menu` does not fire.
- Branch is always empty on `main`, and Working tree is empty after every commit.
- The panel's live snapshots and the hook snapshots raced for the scratch `index.lock`. The actor is re-entrant at
  the git `await`. Twenty concurrent pairs failed 20 times out of 20 in a shell reproduction. The losing hook
  snapshot meant a turn that was never opened or closed.
- In linked worktrees the alternates pointed at `<root>/.git/objects`, which is a file path there. The log shows
  `unable to normalize alternate object path` for the Campfire worktrees and `fatal: bad object` from Working tree.
- The panel refreshed only on repo FSEvents, so a new or closed turn went unseen, and it did not rebind when
  `/clear` re-keyed the tab.

Built: *Latest changes* (the newest turn with a diff), eager turn stats with *no changes* marked, *Latest commit*
on the default branch, `SnapshotStore.liveTree` with a task chain every live snapshot goes through,
`GitRepository.diff(from:toWorktree:)` removed, stale `index.lock` recovery, alternates resolved via `gitdir:`/`commondir`,
`SnapshotService.revision` driving panel reloads, and the panel bound on directory + session id.

Verified: `make build` succeeds, and all 583 ClinicCore tests pass, 3 of them new (concurrent snapshots, stale
lock, linked worktree). Replaying the recorded history, the new default is blank in 4 of 53 sessions, all four
sessions that never changed a file. Not run: a smoke instance driving the panel through a live turn.

## 2026-09-25 — The turn picker lists what changed (ADR-171)
User: the turn drop-down "still shows a ton of junk that doesn't display anything".

In the recorded turns, the junk was empty turns (half of most sessions) and turns the harness started, which
were labelled `<task-notification>` or `<agent-message from=…>` even when they held the only changes. The turn
`Menu` is now a scrolling popover of `PopoverMenuRow`s. It lists turns with changes plus the running one, with
a second line of `#n · +a −d · files · age`. A checkbox reveals the hidden empty turns, greyed out.
`TurnSnapshot.origin` and the new optional `detail` (a background task's `<summary>`) give those turns labels
in words.

Verified: 26 snapshot tests pass, 2 of them new (labels, filtering). `make build` succeeds. The popover's
real rows were rendered in a throwaway harness with turns shaped like the recorded ones and screenshotted: they
size to their content, and the empty turns collapse to one checkbox line. Not run: the popover inside the live
app.
Later: the counts in the second line take the header's green and red (dropped on the highlighted row), via `PopoverMenuRow.styledSubtitle`; checked in the harness.

## 2026-09-26 — The empty panel offers views with reasons (ADR-172)
User: "Let's do a UX improvement pass on the empty right panel".

The empty state was a stock `ContentUnavailableView` over bare buttons. It is now a small home: a header,
rows of views that each show what they would open here (folder, branch, image count, waiting questions,
the last in orange) with a live key cap, then the session's PRs (titled, newest first, ⌘⇧P on the
newest) and runs, then a Hide / Zoom footer. The panel's hosting roots now get `KeyBindings`, and the
new `-ClinicShowEmptyPanelOnLaunch` key opens the panel empty.

Verified: `make build` succeeds, and a smoke instance with a shell tab showed the layout centred in the
panel. The real defaults domain was unchanged. Not run: a session tab with PRs, runs or Grill rounds.
Later: the header takes back the empty-state icon and becomes a centred column, with the title at 20 pt and the footer centred to match (user asked). Checked in a smoke instance screenshot; the defaults were unchanged.

## 2026-09-26 — Clinic's chords outrank Ghostty's defaults (ADR-173)
User: the zoom chord shown on the empty panel "doesn't do anything and I think an OS default is catching it".

The terminal took it: libghostty's default `super+alt+shift+j=write_screen_file:open` opened a dump of the
screen. Five more Clinic chords (⇧⌘P, ⌘K, ⌘J, ⇧⌘G, ⇧⌘Z) were Ghostty defaults too. `GhosttyConfig` now
unbinds Clinic's current chords by trigger right after Ghostty's defaults and before the user's files, and a
rebind reloads the config into every open surface. ⌘K in a terminal is now Jump to Session, not clear.

Verified: GhosttyBridge tests pass (7), one of them asking a live surface about the six chords before and after
the reload, one showing a later user binding wins. `make build` succeeds. Not run: the chord in the live app.

## 2026-09-28 — The Images pane plays media (ADR-174)
User: make the images tab "more media orientated", with GIFs and video files.

The tab is now **Media**. Animated GIF, APNG, WebP and HEIC sequences play on the existing zoom canvas,
driven by `ImageAnimation`, a frame-at-a-time player with play/pause, frame stepping and a counter in the
footer. Videos play in an `AVPlayerView` subclass with AVKit's own controls. Their facts and thumbnails load
asynchronously into `ImageGallery`. `show_image` keeps its name and now accepts movies. Space and ← / →
control playback for anything that moves, and ⌘Y stays Quick Look.

Verified: `make build` has no warnings in the changed files, and ClinicCore's 585 tests pass. The file-reading
code, run verbatim against generated GIF/APNG/PNG/MP4 files, gave the right frame counts, lengths and a
video thumbnail. In a smoke instance, rows showed badges and a GIF went from frame 7/20 to 16/20 between
screenshots. The only preference that changed was AVKit's own duration key, which I restored. Not run: the
keyboard, and a video window resizing to its video.

## 2026-09-29 — Duplicate a run configuration (ADR-175)
User: the run configuration editor should be able to duplicate the selected configuration.

The editor's list gains a Duplicate button after `−` (⌘D) and a row context menu with Duplicate and Delete.
The copy lands after the original as *‹name› Copy*, selected, with every field kept, and saves under an id
of its own because it is marked new.

Verified: `make build` succeeds. Not run: the sheet in a smoke instance.

## 2026-10-02 — Claude Mods surveyed for Clinic (no code change)
User: Anthropic released Claude Mods; what could Clinic do with them?

Read the mods overview and the API declarations bundled with CLI 2.1.287. A mod is a plugin of in-process
function hooks, loadable for one session with `--plugin-dir`, so Clinic could ship one in its bundle without
writing to `~/.claude` (ADR-018 holds). Candidates reported to the user, none decided:

- Replace the eleven async command hooks and the `statusLine` forwarder (ADR-015, ADR-027, ADR-157) with one
  mod: `turn.complete` carries `reason` (answer / aborted / refusal / error), `session.end` says `clear`,
  `tool.check` names the permission verdict, and `$.session.usage()` gives the status line's figures without
  taking the user's status line.
- Mirror every `AskUserQuestion` into the Grill pane and answer it as the tool's result, not a pasted message.
- Answer permission asks from Clinic (`tool.check`), and let Clinic queue prompts with `$.prompt.submit`.
- `/clinic` commands that act with no turn; a Mods kind in the marketplace with `claude plugin validate`'s
  hooks and calls shown before install; an installable plugin for sessions started outside Clinic (ADR-047).

Constraints: needs CLI 2.1.287+, the API is early access, `disableAllHooks` and organisation policy stop a
mod, so the settings hooks stay as the fallback. `$.http.fetch` takes a Unix `socketPath` but speaks HTTP,
which `HookServer` does not. Each adoption needs an ADR superseding the one it changes. Nothing was built or run.

## 2026-10-02 — Clinic Dev is a separate app (ADR-176)
User: do the mods work on a branch, and first make it safe to run a separate Clinic from Clinic without
touching the "production" configuration.

Branch `mods-integration`. The app's name, bundle id and data directory are now three build settings with
the released values as defaults. `make dev` (`scripts/dev`) overrides them to build *Clinic Dev* into
`build/dev`, quits a running one and launches it with a bare environment. `ClinicPaths.directoryName` reads
the data directory from Info.plist and replaces every hardcoded `"Clinic"` path. Clinic Dev refuses the wake
agent, `clinic-wake` reads its own bundle's identity, and the Dock icon wears a DEV band.

Verified: Clinic Dev ran beside the live app with its own sockets, hook settings and preferences, and a haiku
session in it delivered its hooks. The live app's files were unchanged. `make build` still yields the stock
identity, and 586 ClinicCore tests pass. Not seen: the Dock band. Next: the transport and status line mod.

## 2026-10-02 — Run configurations run Clinic Dev (ADR-176)
User: land the Clinic Dev change on `main`, rebase the mods branch on it, and update the project's `run.json`
for dev builds.

`main` fast-forwarded to the ADR-176 commit. `scripts/dev attached` builds, then runs Clinic Dev as a child of
the calling shell. `.clinic/run.json` now defaults to *Clinic Dev* with that command, adds *Build Clinic Dev*
and *Reset Clinic Dev*, renames the stock build *Build Clinic*, and drops the smoke-instance *Clinic* entry.

Verified: attached mode started the app clean and ending the process ended the app. Not run: the Run pill.

## 2026-10-02 — Showing the sidebar crashed a fresh install (ADR-178)
User: the dev app crashed and behaved oddly.

No crash report was written; `/usr/bin/log show` had it. Hide Sidebar then Show Sidebar, with any tab open
and the usage panel unconnected, sent the window into a constraint loop that ended in `NSGenericException`.
The unconnected panel's paragraph was fixed vertically with no line limit, so at the animation's zero width
it asked for an unbounded height. It now has `.lineLimit(6)`. Fresh preferences are what exposed it: the
real app's panel is connected. Neither the mod nor the flavor was involved.

Verified in Clinic Dev with a shell tab and with a live session: two rounds of hide and show survive. Driven
by small `swiftc` accessibility tools that press a button by name. One mistake on the way: a loose match on
"Sidebar" pressed a recent-session row and resumed session 83204988 in Clinic Dev; no prompt was sent, and
the process ended with the app.

## 2026-10-04 — The mods effort is abandoned (ADR-179, ADR-180)
User: *"I'm not really seeing the 'Mods' value here and this ultimately seems to just complicate the
product"*, then: abandon it and clean up the branch.

Agreed. The branch `mods-integration` built a session mod (its ADR-177), the question dialog in the Grill
pane (its ADR-179) and permission answers (ADR-180), all verified. Only the last needed no mod, so it is
ported to `main` with the `to_model` decoder fix, the attention log line, the Return smoke key and the card's
*Has a question for you*. The two research notes written during the dev session come across too. ADR-179 on
`main` records the decision and why. The branch is deleted after tagging its tip `archive/mods-integration`.
Clinic Dev's data directory loses the mod copy and the mod settings files the branch build left there.

## 2026-10-04 — Sessions have parents, and a child reports back (ADR-181, ADR-182)
User: can Clinic nest a fork under the session it came from, and let a session start another session (in
another project too) that reports its result back? Then: *"Grill me more about this new feature set"*, four
rounds, and: create a worktree/branch, write the ADR, start implementing.

Facts first: a fork's transcript holds no reference to its parent (probed in an isolated config dir), so
lineage is Clinic's record; the CLI lists peer sessions by name and lets one message another; it has
`--append-system-prompt`; Clinic's hooks cannot block a Stop. The grill settled the tree (fork and spawn
only, under the parent in the parent's project, true tree, subtree ordering, fold with a count, archive the
subtree, kind glyph, Go to Parent, Lineage in Details) and the protocol. The user rejected delivering on
`Stop` — *"near impossible to determine when the result is ready"* — so the child calls `report_to_parent`;
Clinic pastes it when the parent can take a prompt, holds and notifies otherwise, reminds a child that stops
without reporting, and `start_session` gains `fork`, `report` and `wait`.

Branch `session-lineage` (worktree). Built: `SessionTree` and `parents` in ClinicCore (replacing
`spawnedBy`, which decodes into it), the sidebar tree with `RowLineage`, `SessionReportService`, the two
tools, the brief, the shim's open-ended tool call, the New Child Session composer, and the Details log.

Verified: the tree by screenshot in an isolated Clinic Dev with a lineage patched into the fixtures; the
protocol end to end with two haiku sessions in Clinic Dev — `start_session(wait: true)`, the brief on the
child's command line, `report_to_parent("pong")`, the parent's wait resolved with the headed report. 606
ClinicCore tests pass. One obstacle: libghostty cannot create a surface while the display is asleep
(`CVDisplayLink … display count (0)`), so the e2e script wraps itself in `caffeinate -d -u`. Not verified:
held delivery and its notification, the reminder, the toggle, Deliver Now, the composer by eye, `fork: true`.
Next: try those in Clinic Dev, then land on `main`.

## 2026-10-06 — Diff viewer review (no code changed)
User: *"The diff viewer is still not working well. Sometimes the views display completely different code or
doesn't feel very intuitive at all. Can we perform an in-depth code review and suggest improvements both
architecturally and UI/UX."* A review only; nothing was fixed. Read: `DiffPanelModel`, `DiffPanel`,
`DiffBrowser`, `DiffTextView`, `DiffSyntaxHighlighter`, `SnapshotService`, and ClinicCore's `UnifiedDiff`,
`DiffRows`, `DiffDocument`, `SnapshotStore`, `TurnSnapshot`, `GitRepository`, `FSEventsWatcher`, against
ADR-080, 100, 101, 170, 171.

**Why the panel shows the wrong code.** Found by reading unless marked *measured*.
- **The file watcher never restarts.** `SidePanel.syncWatchers` stops it whenever the Diff pane is not the
  one on screen; `DiffPanelModel.bind` returns early when the repo root is unchanged, and the watcher is only
  built past that return (`DiffPanelModel.swift:125-136`). After the first hide or pane switch the panel
  refreshes only at turn boundaries, so a running turn, Session and Working tree show old content.
- **Loads are not ordered.** `reload()` awaits `loadDiff()` directly, from three callers (`.task`, the
  `revision` change, the watcher), while a scope or turn change starts its own task and cancels only its own
  kind (`DiffPanelModel.swift:162-204`). Each reads `scope` when it starts and assigns `files` when it ends.
  A slow pass for the old scope can land after the new one: one scope's header over another scope's diff.
- **Branch does not follow a commit.** A file event reloads the commit list but skips the diff when
  `followsWorktree` is false (`:156`, `:183`), so *Latest commit* names the new commit over the old one's diff.
- **A turn is a tree pair, so it holds whatever moved the tree.** *Measured* on the recorded snapshots (32
  repos, 107 sessions, 882 turns): the largest turns are branch switches, e.g. 264 files in 39 s for *"PR stack
  merged… switch back"*. Two turns in this repo carried 15 files that another session wrote at the same time.
  39 of 783 consecutive turn pairs have a change between them that belongs to no turn.
- **CRLF files collapse.** *Measured.* `UnifiedDiff.parse` splits on the `Character` `"\n"`, and `"\r\n"` is
  one `Character` that is not equal to it. A CRLF hunk parses as one line, `+0 −0`, and the text view then
  draws it as many lines under one line number.
- **Line separators inside a line shift the gutter.** *Measured* in a TextKit 2 harness built like the
  coordinator: U+2028 and form feed each add a visual line, so every tint and number below is off by one per
  occurrence. Plain, CJK, emoji and tab lines measured exact at 8,000 lines, so the arithmetic geometry holds.
- **Tracked files that match `.gitignore` read as deleted** in Working tree → All. *Measured.* The snapshot is
  `git add -A` into an empty scratch index, without the `read-tree HEAD` ADR-080 specifies. None of the
  repos in use today has such a file.
- Non-ASCII paths print as octal escapes (`core.quotepath` is not turned off and `unquote` does not decode).

**Why it does not feel right.**
- Highlighting landing calls `rebuild()`, which scrolls to the top (`DiffTextView.swift:419-443`); so does a
  live edit to the file being read. Tokens should be applied in place and a same-path reload should keep the line.
- *Latest changes* swaps turn and file under the reader with no notice; a file that leaves the diff drops the
  selection onto `files[0]`. Every background reload replaces the totals with a spinner; an error clears the tree.
- Binary files say *0 bytes changed*; a pure rename, a mode change and an empty file render a blank body.
- The highlighter joins every hunk of a file into one snippet per side (`sides(of:)`), not one per hunk as
  ADR-080 says, so an unbalanced hunk mis-colours the ones after it.
- No keys for next file or next change, no find, no word-level emphasis, no context expansion, no line that
  says which two states are being compared, and no way to open the file at a line.

**Proposed shape** (not decided; each needs an ADR): every scope resolves to a `(base, head)` tree pair in
ClinicCore, loaded by one serial latest-wins loader keyed on that pair, so an unchanged pair costs nothing and
cannot re-render; the watcher's life belongs to the model; turns record `HEAD` at both ends so a branch switch
is labelled rather than shown as work; the parser splits on bytes and gets fixtures for CRLF, renames, binary
and quoted paths; highlighting reads whole blobs by sha. None of `DiffPanelModel` or `DiffBrowser` is under
test today, since the app target has no tests.

## 2026-10-06 — The Diff panel is rebuilt around tree pairs (ADR-183 to ADR-188)
User, after the review above: *"We should only take existing ADRs as input but should aim to improve this
experience and write new ADRs. Lets start on these."* All seven recommendations were built, in six ADRs.

**ClinicCore.**
- `DiffTarget` / `DiffPair` / `DiffResolution` (new `Git/DiffTarget.swift`): every scope resolves to two
  trees in `SnapshotStore.resolve`. Staged and Unstaged read the index as a tree from a copy, written into
  the scratch store. The store caches parsed diffs and numstat by pair (ADR-183).
- `UnifiedDiff.parse` splits on the scalar `\n` and keeps a CRLF ending off the line's text; path unquoting
  decodes octal bytes; every git runs with `core.quotepath=off`; `DiffDocument.displayText` swaps
  line-breaking characters for stand-ins; the snapshot adds tracked-but-ignored files (ADR-184).
- `TurnSnapshot` and `SessionSnapshots` record commit and branch. A turn whose checkout moved resolves to
  its own work, with the start's uncommitted paths carried onto the commit it landed on.
  `sessionsOverlapping` counts other sessions writing during a turn (ADR-185).
- `DiffDocument` gains emphasis ranges, `changeStarts` and `line(matching:of:)`; `UnifiedDiffFile` gains
  `body`, `contentKey`, `renamedFrom`, `modeChange` (ADR-186, ADR-188).

**App.**
- `DiffPanelModel` is one serial loop (`request` / `drain`) with a selection epoch, owns its watcher and
  restarts it on `bind`, skips a pass when the checkout has not moved, and holds *Latest changes* back from
  an engaged reader (ADR-183, ADR-187).
- `DiffTextView` recolours in place, keeps the reader's line across a refresh by old-side line number, and
  takes ⌘F / ⌘G. The highlighter parses each side whole when the trees can be read (ADR-186).
- `DiffBrowser` and its view: `fresh` refreshes only, a file that left the diff stays on screen marked, next
  and previous change and file, a viewed mark, Show Whole File, and a state for each kind of file with no
  lines. `DiffPanel` gains the comparison line, the notices under it and counts per scope. Five rebindable
  actions in the Panel menu (ADR-187, ADR-188).

**Verified.** `swift test --package-path Packages/ClinicCore`: 637 pass, 31 of them new
(`DiffHardeningTests`, `DiffTargetTests`). In Clinic Dev against scratch repositories, read through the
accessibility API and screenshots: live refresh after the panel was hidden and shown; Branch following a
commit made outside; the reader's line kept when two lines were written above it (153 to 155, same code);
CRLF and U+2028 files line for line; binary, mode-only, rename-only and empty files; whole-file view and
next change; the viewed mark; scope counts; a comment coloured correctly inside a hunk that starts mid
comment; a one-word edit emphasised. Turn boundaries were driven with synthetic hook events
(`clinic-hook` fed JSON on stdin for the tab's session id), with the edits and a `git checkout` made
between them: the panel held on turn 1 and offered turn 2, then showed turn 2 as one file with the move
named, and three files under *Show everything*.

**Not verified.** ⌘F in the app (a TextKit 2 harness showed the find bar working and the view staying on
TextKit 2). The five chords by keyboard: the actions were pressed as buttons. The pull request Files tab was
built against the new browser and not opened. The overlap notice on screen: its count is unit-tested.

**Found on the way.** A real haiku session was the first plan for the turn test. A project
`.claude/settings.json` that pre-approves tools makes the CLI's trust dialog default to *No, exit*, so
`-ClinicEnterAfter` closed the session. The synthetic hooks replaced it and are cheaper.

Not committed: the working tree holds the change for review.

## 2026-10-08 — The file viewers draw pictures (ADR-189)

User: *"The various file viewers (Files tab, diff tab, etc) don't render media (such as png and images as
well as SVGs)"*. The Files pane refused a PNG as *Not a UTF-8 text file* and showed an SVG as XML; the Diff
panel said a binary file had changed and nothing more.

**Core.** `GitRepository.data(of:in:scratch:)` reads a blob's bytes (`text` now sits on it);
`SnapshotStore.data`. One new test reads a PNG on both sides of a working-tree pair.

**App.** `MediaPreview.swift`: `MediaFile` decides by `UTType` (image, PDF, movie); `ImageFile.open`
decodes a file for the Files pane and rasterises a vector image to at least 1024 pixels on its long edge
(`ImageFacts.raster`); `MediaFileView` is the Media pane's `ImageDetailView` over the open file;
`DiffMediaCache` writes each side's blob to `~/Library/Caches/<bundle id>/DiffMedia/<sha256>.<ext>` so the
players can read it; `DiffMediaView` shows Before and After, stacked under 640 pt. `EditorModel` keeps an
SVG's text so it can still be edited, behind a source toggle shared with the Diff panel's file bar. A binary
file's bar drops `+0 −0` and its tree row reads *M*. A pull request's diff has no trees, so it keeps
ADR-188's words.

**Verified.** `swift test --package-path Packages/ClinicCore` (DiffTargetTests, 18 pass). Clinic Dev against
a scratch repository under `~/Library/Caches/clinic-media-repo`, launched with `-ClinicOpenEditorOnLaunch`
/ `-ClinicOpenFileOnLaunch` / `-ClinicOpenSecondFileAfterLaunch` and `-ClinicOpenDiffPanelOnLaunch
-ClinicDiffScope workingTree -ClinicDiffSelectFile`, read from screenshots: the PNG and the SVG in the Files
pane with facts and the SVG's source toggle; Before/After for a changed PNG and a changed SVG; one side for
an added PNG; *M* on the changed binary's row. The blob cache held five files afterwards, one per distinct
blob. Not exercised: pressing the source toggle, a video side, the side-by-side layout, a file window.

**Found on the way.** `-ClinicDiffScope` takes the enum's raw value (`workingTree`), not the picker's word.


## 2026-10-08 — Clinic answers the worktree exit dialog (ADR-190)

User: *"When closing a session (or attempting to archive) Claude will prompt what to do with the worktree in
the terminal and sometimes I miss it."* Then: default to Keep, make the answer a setting, and look at the
worktree before the closing action so Clinic can ask up front and press that answer.

**Probe.** `claude -w` in a scratch repository under the session scratchpad, driven through a Python pty
with a `SessionEnd` hook that logs the time. The CLI's *Exiting worktree session* dialog shows before
`SessionEnd`; the hook fires 0.3 s after the answer. A bare `2` removed the worktree and its branch. So the
graceful close's five-second fallback was killing the CLI mid-dialog, archive bailed on the pending close,
and Stop left the dialog waiting. Accepting trust for the scratch path added a project entry to `~/.claude.json`.

**Core.** `Git/WorktreeExit.swift`: `WorktreeExitAnswer` (keep / remove / ask, `ClinicWorktreeExitAnswer`),
`WorktreeExitDialog.isShowing(in:)` over whitespace-stripped screen text, `WorktreeExitFacts` (root
finder, counts, summary sentence) and `GitRepository.worktreeExitFacts(at:)`. `WorktreeExitTests`: six
tests, one over a real worktree.

**App.** `TabStore`: `close` routes a running worktree session to `closeWorktreeSession`, which reads the
facts, shows `confirmCloseWorktreeTab` (what the worktree holds, what the setting does, a Keep/Remove popup
under *Ask*, Background kept), then `closeGracefully`; `stop` starts `watchWorktreeExit`, which presses
`1`/`2` as a key event when the dialog shows; the fallback restarts after an answer and never fires over an
unanswered dialog; `stopSession` asks under *Ask* and is what the menu and rows call; `closeAndWait` for
archive. `SessionActions.archive` awaits each close and skips the ADR-065 offer for a decided worktree.
Settings → Sessions gains a *Worktrees* section with the new picker beside the archive one.

**Verified.** `swift test --filter WorktreeExitTests` (6 pass); `make build`. Clinic Dev with a new smoke
key, `-ClinicNewSessionOnLaunch <scratch repo> -ClinicNewSessionWorktreeOnLaunch wt190 -ClinicStopAfterLaunch
30`, a file written into the worktree from outside before the stop: the log read *worktree exit dialog:
pressing keep* and the worktree and `worktree-wt190` stayed; with `ClinicWorktreeExitAnswer remove` written
to the Dev defaults, *pressing remove* and both were gone. So the dialog is matched off a real Ghostty
surface and a bare digit answers it there too. Not exercised: the close sheet and its popup (an `NSAlert`,
read from the code), archive awaiting the close, the quit path.

## 2026-10-10 — The Files pane renders Markdown, and terminal file links open there (ADR-191, ADR-192)

User: a toggle to see Markdown rendered (source only, side by side, rendered only) *or* an Obsidian-like
WYSIWYG editor; and ⌘-clicked files in the CLI opening in the Files tab rather than the default app.

**Choice.** The three views, not WYSIWYG: CodeEditSourceEditor's highlight providers only colour text and
cannot hide syntax or size lines, and a web rich-text editor would rewrite the Markdown it saves. Recorded
in ADR-191 as declined, open to a separate decision. Preview is the default, remembered globally.

**Probe.** The CLI binary (2.1.296) builds file hyperlinks with `pathToFileURL(...).href`, so the links are
OSC 8 `file:///…` with no line. Ghostty's own path detection can add relative paths and `:line`.

**Core.** `Editor/FileLink.swift` (URL → path and line, relative to the shell, `:line:column`, the
`README.md:12`-is-a-scheme case) and `Editor/MarkdownDocument.swift` (front matter split with its lines
kept blank; wiki-link resolution). `FileLinkTests`, `MarkdownDocumentTests`: ten tests.

**App.** swift-cmark 0.9.0 added to `project.yml` and ADR-058's table. `MarkdownRenderer` (cmark-gfm with
table, strikethrough, autolink, tagfilter, tasklist, footnotes, source positions, unsafe HTML behind the
CSP). `MarkdownPreview.swift`: the mode picker, `MarkdownEditorView` (`AnyLayout`, side by side at 640 pt),
the web view (content swapped in place by `callAsyncJavaScript`; heading slugs, alerts, wiki links, anchors
and the line-follow in the page script), `LocalFileScheme` for pictures. `EditorPanel`: `markdownMode`,
`jump`, `openWikiLink`, `CodeViewBridge`, *Open with Default App*. `TabStore.openInFiles` before
`NSWorkspace.open`; Settings → Sessions → Terminal; Panel → Cycle Markdown View (⌘⌃P).

**Found while verifying.** Local pictures drew broken under `loadHTMLString` with a `file:` base, so the
scheme handler. The jump never ran from `controllerDidAppear` inside SwiftUI, so the bridge polls after
`prepareCoordinator`. The cursor then landed without scrolling, because `scrollSelectionToVisible` needs a
drawn selection rect, so the bridge scrolls the clip view itself. That left the gutter drawing stale
numbers over the header until the bridge redrew the editor's views and the split clipped its editor.

**Verified.** `make test` (654 pass). Clinic Dev: README with local pictures; a GFM test file in wide Split
and in Preview (table alignment, tasks, alert, `<details>`, inert `<script>`, wiki links, front matter);
an on-disk insert showing in place; the new `-ClinicOpenLinkAfterLaunch` seam opening ADR-081 at `#L60` in
narrow Split with the editor on line 60 and the preview following. Not exercised: clicks inside the preview,
a real ⌘-click on a cell, the menu chord, the setting off, light appearance, file windows.

## 2026-10-10 — The preview highlights, finds and draws; run links and outside files follow (ADR-193, ADR-194)

User asked what blocked the limitations left by ADR-191 and ADR-192, then: *"let's pack it into the same
PR."* (There was no PR: the first part had landed on `main` as `b1d9f18`.)

**Built.** `MarkdownCodeHighlighter` (cmark AST walk, tree-sitter grammars and queries from CodeEditLanguages
in a query cache of its own, `CaptureBucket` classes coloured from `EditorThemes.current`). `PreviewFinder`,
`PreviewWebView` (⌘F/⌘G only with focus inside) and `PreviewFindBar`, plus a header find button. mermaid
12.0.0 vendored in `Sources/Clinic/Vendor/Mermaid` and served by `AppAssetScheme` (`clinic-app:`, which is
also in `script-src`), drawn in the page script with a per-source cache. `RunStore` hands links to
`openInFiles(_:from:cwd:)` with the run's working directory. `EditorModel.watchOutside()` watches an
outside file's folder.

**Found while verifying.** The seeded find did nothing until the bar searched on appearing. The outside
watcher never fired: `standardizingPath` and `resolvingSymlinksInPath` both drop `/private`, and FSEvents
reports it. Logging showed `/tmp/…` against `/private/tmp/…`. A run starting during one smoke was a
mis-click by the user, not the change.

**Verified.** `make test` (654 pass). Clinic Dev against a Markdown file in the scratchpad: highlighted
Swift, Bash and TypeScript; a plain unknown fence; a drawn flowchart and a broken one with its error; the
seeded find selecting its match; a section appended on disk appearing in place. Not exercised: typing in
the find bar, ⌘F/⌘G in the page, a link in a run's pane, light appearance.


## 2026-10-10 — The footer's effort chip reads the status line (ADR-195)

User: *"Looks like the model's effort never really renders in our footer bar"*

**Cause.** `EffortMenu` read only `Tab.effort`, which is set by a launch with `--effort` or by the chip
itself. A session on the CLI's default said *Effort* forever. The status line has carried the resolved
level all along (`effort.level` in 2.1.296, present whenever the model takes effort), and only the card
read it.

**Built.** `Tab.liveEffort` (status line, else `Tab.effort`), read by the footer chip and the card.

**Verified.** Clinic Dev, a session in this repo with no prompt: Sonnet 5.5's chip read *Medium*.
*Low* picked through the accessibility API typed `/effort low`, the banner said *with low effort*,
and the chip read *Low*.

**Side effect.** The CLI saves `/effort` as the default: the run wrote `modelSettings.claude-sonnet-5-5.effortLevel:
"low"` into `~/.claude/settings.json`. No earlier `/effort` on Sonnet appears in any transcript, so the
entry was most likely new. Removing it was refused by the auto-mode classifier and left to the user.
Next time, verify an effort switch with `CLINIC_DEV_CLAUDE_CONFIG_DIR` set. The run also left a short
transcript (`a96ffd2b…`) under the clinic project.

## 2026-10-10 — The footer's model chip reads the status line too (ADR-196)

User accepted the offer to give the model chip the same fix.

**Built.** `ModelMenu` names the model from the status line's `display_name` and copies or pre-fills its
`id`, falling back to `Tab.model`. `Tab.model` and what a child inherits are unchanged.

**Verified.** `make test` (654 pass). Clinic Dev built and launched a session, but its window then left the
window list and the accessibility tree, and screen capture failed even for a plain rect. The chip was not
read. No `/model` was sent, so the user's settings were not touched.

## 2026-10-11 — Background tabs stop taking the keyboard and ⌘⏎ (ADR-197)

User: *"If one session starts a grilling session and I hit cmd+enter in another session it commits the grill
session with defaults denying me choice … if an internal notification comes in while in a new chat or other
window it takes my focus away which is jarring."*

**Cause.** Hidden tabs keep their panes mounted, and three things in them acted as if on screen: the Grill's
Send bound ⌘⏎ window-wide (so the New Session screen's ⌘⏎ could send another tab's round, unanswered questions
going out as *"skipped, you decide"*); `TabStore.focusPanel`, reached by every agent-opened pane (`ask_round`,
`show_image`), made a background tab's hidden terminal first responder; and the arriving round's `GrillKeyView`
claimed first responder from a hidden view. The notification card itself takes no focus.

**Built.** `TabStore.isOnScreen(tab)`. `focusPanel` moves the keyboard only for that tab; the Grill's ⌘⏎ is bound
only then; `grillKeyboardRequests` is a set and a request waits until its tab is on screen; `GrillKeyView` refuses
to claim while hidden.

**Verified.** `make build` and the Clinic Dev build are clean. Not driven live: this session is not trusted for
accessibility (`AXIsProcessTrusted() == false`), and synthetic input was ruled out with the user at the machine.
Clinic Dev was launched with one session, then stopped; its `state.json` was restored and the run's `mcp/` file
and scratch directories were removed. Manual steps are in the ADR. The user then tried it in Clinic Dev and confirmed it worked.

## 2026-10-11 — Several terminals in the panel (ADR-198)

User: *"1-per panel on session's right-side panels can be too limiting … my main case is wanting to spool up
multiple terminal panels in a session."* They chose terminals only (Files anticipated), a new shell when
`run_in_terminal` finds the shell busy, and no splits, since larger panel and session work is planned.

**Built.** `PanelPane.Kind.allowsSeveral` (terminal only), `ordinal`, `shellTitle`; `SidePanel` remembers the
order in which panes were fronted, so `pane(kind)` is the most recent; `occludeShells`. `TabStore.addPane` /
`newTerminal` (⌘⇧J, Panel ▸ New Terminal, `+` ▸ New Terminal), `paneTitle(_ pane:)`, `idleShell` for
`run_in_terminal`. `Tab.panelSurface` replaced by `panelSurfaces` / `shellPane(for:)`; shell exit closes its
own pane. The session card shows a row per busy shell. Seam: `-ClinicSeveralTerminalsOnLaunch YES`.

**Verified.** `make test` (654 pass), Clinic Dev build clean, and the seam run in Clinic Dev logged fronting,
occlusion, name reuse, title collisions and idle/busy routing as intended (table in the ADR). The strip was
not looked at: screen capture is declined and the process is not trusted for accessibility.

## 2026-10-14 — OpenPeon sound packs, phase 1 (ADR-199)

User: *"Let's build a direct integration with this, https://openpeon.com/, into Clinic. I'm thinking a top tab
in the sidebar."* A design round of seven questions; the user took every recommendation: a fifth nav row
*Sounds*; a pack line replaces the notification sound; session > project > rotation > default; packs in
Clinic's own Application Support with `~/.openpeon` and peon-ping's folder read-only; Clinic-only witnesses
voiced too; lines play for the tab on screen unless a setting says not to; peon-ping detected and imported.

**Found first.** `AVAudioPlayer` decodes OGG Vorbis on macOS 26. peon-ping reads `CLAUDE_PEON_DIR`, so a
Clinic-owned folder with `packs/` and `.paused` can silence it in Clinic's sessions alone (read, not run).
The official packs share one 62 MB tarball, so installs fetch file by file from raw.githubusercontent.

**Built (phase 1).** ClinicCore `Sounds/`: `CESP` (categories, manifest, aliases, path rules),
`SoundRegistry` (a tolerant index decoder, raw URLs, semver compare), `SoundPackInstaller` (fetch, check,
stage, swap; scan of the found folders), and `SoundRouter` with `SoundSettings` and `SoundWitness`. App:
`SoundPackStore` (registry with a cached index, installs, previews, `voice`), `SoundsScreen` (Browse,
Installed, Events, and a footer), `.sounds` screen and ⌘⌥S, and `TabStore.notify(…, witness:)` plus
`TabStore.voice`, called from hook start, prompt and end, state transitions, runs, PR checks, child reports,
`notify_user` and Grill rounds. RootView's screen receivers moved into `ScreenRouting`, because one more
`.onReceive` put the body past the type-checker.

**Verified.** `make test` 669 pass. The live registry decodes and installs. Clinic Dev with synthetic hooks
logged every witness as intended (table in the ADR). The screen itself was not looked at (no screen capture,
no accessibility), so the manual steps are in the ADR. Clinic Dev's `state.json`, its `mcp/` file, its
`SoundPacks` folder and the `ClinicSoundPacks` default were restored or removed after the run.

**Next.** Phase 2: project and session packs, the rotation, children inheriting, and captions on the card.
Phase 3: context, plan-window and long-turn witnesses, and peon-ping detection, import and silencing.

## 2026-10-14 — Sounds browsing redesign (ADR-200)

User, after phase 1: *"the UI could use some UX/UI design improvements … a lang filter would be nice. Lets look
at the website again and get inspiration and let me know how to improve your eyes so you can verify."*

**Eyes.** Screen capture and accessibility both failed because tccd held the grants for an Apple
Development-signed build while the session ran in `/Applications/Clinic.app` (Developer ID): *"Failed to match
existing code requirement"*. The user ran `tccutil reset` for both services and re-added the app; after a
relaunch both worked. From then on, verification used a small `AXUIElement` driver (press, select, set a field,
resize) and `screencapture -l`.

**Design round.** A canvas (claude.ai artifact) of three layouts on the live registry, each with working filters,
plus two pack pages. The user chose the filter column, then the list, then the detail, with language, franchise,
tags and quality filters and the site-style page. A second iteration at 1100 and 880 pt was accepted.

**Built.** ClinicCore `SoundCatalog`, `SoundPackFilter` and `SoundFranchises`, and
`Resources/sound-franchises.json` from `scripts/sound-franchises` (openpeon.com's list, MIT). The store keeps a
catalog and prefetches every manifest into Caches; `SoundsScreen` was rewritten as three columns with a folding
filter column and the site-style page.

**Verified.** `make test` 678 pass. In Clinic Dev, driven by AX and captured: facets, faceted counts, dimming,
phrase-first search, the narrow fold with its badge, and a real install of Orc Peon (table in the ADR). Clinic
Dev's sound data was removed afterwards.

## 2026-10-14 — Sound packs per project and session (ADR-201)

User: *"Okay, lets continue"* — ADR-199's phase 2. No new decisions were needed; ADR-199 had fixed the order.

**Built.** ClinicCore `SoundPackAssignments` (in `ClinicState.soundPacks`: by project, by session, drawn), a
pure `resolve` (session → nearest ancestor → family root → project → rotation draw → default, installed only)
and `draw` (least-used among live sessions). `SoundSettings.rotation`. The store resolves and records draws
(never from a view), `SoundPackMenu` in the project and session menus, *Use for Project ▸* and *Add to
Rotation* on the pack page, a footer Rotation menu, and captions on history entries, the card and the panel.

**Verified.** `make test` 683 pass. Clinic Dev with synthetic hooks: a project's pack (GLaDOS over the Peon
default) and a rotation draw recorded once in `state.json`. The menus and the caption were not looked at:
Clinic Dev's window was on another Space. Its four test packs and `ClinicSoundPacks` are left in place for
that check; its `state.json` was restored.

## 2026-10-14 — A voice pill in the composer (ADR-202)

User: *"Should we let user's pick installed sounds packs in the new session screen?"* I recommended yes with
constraints (shown only with sounds on and two or more packs; Automatic says what it means; not remembered;
the same menu as the context menu, plus Hear It and a shortcut to the project's pack). The user: *"Yes, that sgtm!"*

**Built.** `NewSessionDraft.soundPack`, the pill and its menu, `SoundPackStore.automaticDescription`,
`automaticPack` and `hear`, and `TabStore.assignSoundPack` on every launch path. A fork's pick waits on the
tab (`pendingSoundPack`) until it is adopted.

**Verified.** Tests and the build pass. The pill was seen in Clinic Dev's Campfire composer by AX and a
capture. Its menu was not: a background app's SwiftUI menu does not open on an AX press. Manual steps are in the
ADR. Four test packs and the `ClinicSoundPacks` setting are still in Clinic Dev for that.

## 2026-10-15 — Sound packs phase 3: limits, long turns, peon-ping (ADR-203)

User: *"Okay, let's continue."* ADR-199's phase 3, decided there.

**Built.** ClinicCore `ResourceWatch` (crossings for context and the five-hour window, the limit words) and
`PeonPing` (hook detection, `Config`, the import plan, the quiet folder). Witnesses `rateLimited`,
`contextFilling`, `planNearlySpent` and the opt-in `turnLong` (with `enabledOptIns`, so old settings keep it off).
In the app: the status line feeds the watch, a failed turn checks for a limit, prompts start a long-turn watch
(`-ClinicLongTurnSeconds`), session terminals get `CLAUDE_PEON_DIR` when asked, and the Sounds screen has a
peon-ping banner and an import sheet.

**Caught.** The banner's paragraph had `.fixedSize(vertical:)`, which pushed the window's content to about
2,400 pt, the same failure as ADR-178. It is bounded now. The long-turn line seemed missing until it turned out
Peon has no `task.progress` lines; with Ana it played.

**Verified.** `make test` 690 pass. Clinic Dev with synthetic hooks and status lines, a fake peon-ping in an
isolated Claude config, and AX and captures for the banner and the import (details in the ADR). Cleaned up after.

## 2026-10-15 — Automations have a voice (ADR-204)

User: *"Let's do Automations now"*, ADR-202's follow-up.

**Built.** `Automation.soundPack`; a Voice row in the editor's Behaviour grid; `AutomationsModel` records the
pack on the run's session when it binds at SessionStart; the outcome notification carries
`automationFinished`/`automationFailed`. Automatic's wording with no pack became "no pack" (not "silent"), since
the notification sound still plays.

**Verified.** `make test` 691 pass. The editor captured in Clinic Dev with the Voice row. No real scheduled run
was driven (details in the ADR).

## 2026-10-15 — An inherited pack shows as the selection (ADR-205)

User: *"if a session is inheriting a sound pack from the project (like one explicitly set) then it should just show
that as selected instead of automatic."* The composer's pill and the automation editor's Voice row now show a
parent's or project's pack as the ticked selection; the default and the rotation still read Automatic.

**Not verified on screen.** The user had their own Clinic Dev open (pid 39602), so my second instance was quit.
Before I noticed, I had written a Campfire → GLaDOS project pack into Clinic Dev's `state.json` and
`ClinicSoundPacks` (default Peon, volume 0.12) into its preferences; the user was told.

**Checked by the user** later the same day in their Clinic Dev: *"It works!"*

## 2026-10-15 — Runs and checks speak with their project's pack (ADR-206)

User: *"Let's do 1, I've verified #2 manually, for 3 let's add a focus status permission/setting. 4) Let's keep it
out of the session list."* So the menus, the composer pill's menu and the card's caption are checked by hand
(ADR-201, ADR-202), and nothing is added to the session list.

**Built.** A moment with no session names its project: runs, PR checks and automations now speak with the
project's pack, else the default (no rotation draw without a session). An automation that never started uses its
own pack first.

**Verified.** `make test` 692 pass; `make build` passes. Not driven in the app: the user's Clinic Dev was open.

**Focus, found on the way.** A trial build with `com.apple.developer.focus-status` fails: "No profiles for
'com.r0adkll.clinic' were found". Clinic builds without provisioning profiles today, so the entitlement needs the
capability on the App IDs and profiles for Debug, Dev and Developer ID. The trial was reverted; the choice went to
the user.

## 2026-10-15 — A Focus filter quiets Clinic's sounds (ADR-207)

The Focus Status entitlement needs provisioning profiles Clinic does not have, so the user was asked and chose a
Focus filter (`SetFocusFilterIntent`, no entitlement), quieting pack lines and the notification sound.

**Built.** `FocusQuiet` and `ClinicFocusFilter` (*Clinic Sounds*, a *Sounds* switch, on by default since the
defaults are what the system sends when the Focus ends). `TabStore` voices nothing and plays no notification sound
while quiet. Sounds screen: a *Quiet during a Focus* row with *Focus Settings…*, and a moon in the footer while
quiet. `-ClinicFocusQuiet YES` seam.

**Verified.** `make build`; the App Intents metadata lists the filter under the Focus configuration protocol; the
row rendered from its real source in a harness. A real Focus was not toggled (it would change the user's Focus
setup), so that is left as the manual check in the ADR.


## 2026-10-15 — Sound packs pause from the toolbar (ADR-208)

User asked for a global setting or toolbar action to mute, disable or pause the sound packs, falling back to
normal notification sounds. The master switch already did the fallback but lived only in the Sounds footer.

**Built.** `SoundSettings.pausedUntil` and `SoundPause` (30 min, 1 h, until the next 8:00) in ClinicCore. The
router checks the pause against the clock. `SoundPackStore` gains `pause`/`resume`/`turnOff`/`toggleSpeaking` and
a timer that clears an ended pause. There is a toolbar speaker split control beside the bell, shown while a pack is
installed, and View ▸ Sound Packs with a rebindable toggle that has no default chord. The footer switch now goes
through the store, and the footer shows *Paused until …* with *Resume*.

**Verified.** `make test` 695 pass. Clinic Dev was driven by accessibility: toggle, menu pause, popover rows, a
seeded 25 s pause surviving a relaunch and ending by itself. Clinic Dev's settings were left as found. The
fallback sound during a pause was not heard; there is a manual check in the ADR.

## 2026-10-15 — The project icon is its fold control (ADR-209)

User started a UX pass on the project sidebar with one idea: put the collapse caret into the project icon, shown
on a scrim while hovering, with a click toggling.

**Built.** `ProjectFoldIcon` replaces the header's chevron column. On hover the tile is blurred under a dark
scrim with a white chevron, and a click folds the project. The header moved 2 pt right, so project tiles, nav
tiles and the *Projects* caption share one edge. ADR-077's chevron metric is struck through.

**Verified.** Clinic Dev screenshots at rest and with hover seeded through a temporary launch argument, which
was removed. A plain 0.45 scrim let the icon's glyph muddle the chevron, so the tile is now blurred. The fold
was pressed through AX both ways. A real pointer hover is left to the user.

**Follow-up.** User: the scrim looks wrong on monogram tiles. Drawn tiles (monogram, Chats) now crossfade their
letter to the chevron on their own colour. Only pictures get the blur and scrim. Checked the same way, with a
seeded hover in Clinic Dev.

## 2026-10-15 — Projects can be grouped, and a window scoped to a group (ADR-210)

User wanted project groups for a growing sidebar (12 projects, 11 folded). Mocked three directions on a design
canvas (Sections, Folders, Workspaces) from their real projects. They chose Sections plus Workspaces together,
and accepted every recommendation in two Grill rounds.

**Built.** `ProjectGroup`, `ProjectLayout` and the group invariants on `ClinicState`, in ClinicCore with 13 tests.
`SessionStore` group methods. `WindowState.groupScope`, with the main window's remembered. A selection outside
the scope moves to its group. Chips, captions, `MoveToGroupMenu`, `GroupMenu`, and View ▸ Project Group with
rebindable Next and Previous Group. Needs-you dots on folded groups and projects.

**Found while verifying.** Chats opened scrolled out of view whenever groups existed. Ruled out the wrapping
layout and the chip row's sizing first. The cause was the captions drawing before the first scan. Fixed by
waiting for the scan, and by keying the list on the scope.

**Verified.** `make test` 708 pass. Clinic Dev with seeded groups, checked by AX frames, chip presses and
screenshots; its state and preferences were restored afterwards. Needs-you dots, scope switching on selection,
drag and drop, and the name prompt are left to a manual check.

**Follow-up: the dots.** User: *"I'm not seeing the "needs you" dots"*. The count took only open tabs in a
waiting state. Reproduced with a session in a folded group, driven by synthetic hooks: a permission prompt
showed, but a turn that ended unseen (idle and unread, the common case) left it blank. `HiddenAttention` now
counts waiting (a tab at a prompt, an open Grill round with or without a tab, a detached agent asking) and
unread, once per session under its listed project. Orange "N need you" or blue "N new". All three cases were
checked in Clinic Dev, which was restored afterwards. `make test` 708 pass.

## 2026-10-15 — Project headers carry chosen quick actions (ADR-211)

User asked for project hover quick actions, such as adding to or removing from a group and Git Pull, with a
setting to customise them up to a maximum.

**Built.** `ProjectQuickAction` in ClinicCore, with parse, order, cap and the Chats filter, and 6 tests. The
header's `ProjectQuickActions` take room only while hovered. *Run* and *Move to Group* are menus, sharing
`ProjectRunItems` and `MoveToGroupItems` with the project menu. Settings ▸ General ▸ Project quick actions, with
a switch per action, a cap of five and Restore Defaults. Every project menu ends with *Customize Quick
Actions…*.

**Verified.** `make test` 714 pass. In Clinic Dev: header buttons shown with a seeded hover (seam removed), the
Settings section, and the cap through AX. The Clinic Dev preference keys the run wrote were deleted. The
actions' clicks are left to a manual check.

**Follow-up.** User checked the actions' clicks and the Run and Move to Group menus by hand: *"Okay, that all
checked out"*.

## 2026-10-15 — New-session screen sent to the wrong project

User reported that hopping between projects' new-session screens sometimes started the typed prompt in the
other project.

**Cause.** `RootView` hosted `NewSessionScreen(draft:)` in one place for every draft, so SwiftUI kept one view
across projects. The `TextEditor`'s text view, the ⌘↩ handler and the screen's git `@State` could stay bound
to the previous draft. A switch to a project that isn't a repo also kept the last repo's branches.

**Fixed.** `.id(draft.id)` on the screen, so each draft gets its own view. `make build` passes. Left for the
user to hand check in Clinic Dev.

## 2026-10-15 — A session is a workspace of tabs (ADR-212)

User asked to replace the all-sessions tab bar plus per-session side panel with a per-session workspace: the
selected session in the main area as its own tab, any number of session tabs there and in a right panel, and the
sidebar holding every other session's status.

**Designed, not built.** Three directions mocked on a design canvas from the user's real projects
(https://claude.ai/artifact/8wdUwg5txLLLaMCd7nEeQM): A, a workspace strip; B, a session header; C, two equal
groups with a triage sidebar. Two Grill rounds settled it. The user chose B's header, but kept sessions in place
under projects (not an Open shelf), Claude pinned (not movable) and terminals only inside sessions, against my
recommendations. Round 2 accepted every recommendation: chord- and agent-opened views go to the right panel, ⌘W
on Claude closes the session, click still resumes while Replay… opens a session not running, New Shell becomes
New Terminal Tab, glyph rows on cards, per-session panel visibility with a shared width, and the footer folded
into the header and tab row. An *After round 1* artboard holds the result. ADR-212 records it with a five-step
build order.

## 2026-10-15 — Per-session workspace, step 1 (ADR-212)

On branch `per-session-workspace`, as the user asked. Each session's content is now two tab areas: the main
area, with Claude pinned first, and the right panel. The session tab bar and the footer are gone. A header in
the toolbar names the session, with its state, branch, model ▾, effort ▾, context and a ⋯ menu. Tabs move
between the areas, Files may be open several times, and the zoomed panel carries its own unzoom.

Found while driving it in Clinic Dev: toolbar content does not get the window's `.environment(window)` (a
launch crash); an `@Observable` property assigned its own value in `didSet` recurses until the stack runs out;
`.toolbar(removing: .title)` left-aligns every control; a set window title is drawn whatever `titleVisibility`
says; and a wide header pushes the controls into overflow. All are fixed and recorded in ADR-212's *as built*
section. `make test` passes. Checks that need several sessions, windows, runs or PRs are left for the user.

## 2026-10-15 — The `+` menu replaces the openers (ADR-213)

After trying step 1, the user asked to drop the Terminal / Files / Diff openers from the end of the main tab
row and reach every view from `+`. Done. The main `+` also lists the right panel's tabs, so it can jump to a
view that is already open there. Zoom and the panel toggle stay.

## 2026-10-15 — Every area draws the panel's tab chips (ADR-214)

User found the main area's underlined tabs inconsistent with the panel's chips, and the empty panel's
Terminal row doing nothing while a terminal was open beside Claude. Both areas now share `PaneTabStrip` and one
chip (`TabChipChrome`), with Claude as a pinned chip. The empty panel's rows add into the panel. Checked in
Clinic Dev: with Terminal and Files beside Claude, the empty panel's Terminal opened *Terminal 2* in the panel.

## 2026-10-15 — Tabs move by dragging (ADR-215)

User found the per-tab move buttons bloated the chips and asked for drag and drop. The buttons are gone. A chip
drags onto another chip (lands before it), onto a strip's empty space (goes to the end) or onto Claude's chip
(goes first). That covers moving between the areas and reordering. *Move to …* stays in the chip's menu.
Could not be driven: `CGPreflightPostEventAccess()` is false for this session, so synthetic clicks and drags
were dropped silently. A hand check is written into the ADR.

## 2026-10-15 — The footer returns under both areas (ADR-216)

User found the header cramped. It is now icon, session name over project name, state and ⋯. The footer is back
across the bottom of the session, under both areas: model ▾, effort ▾ and directory, plus the context gauge at
the trailing end. Checked in a Clinic Dev screenshot with a Haiku session and a shell in the right panel.
The user had their own Clinic Dev open (started 21:55) when I launched mine. They shared its data directory, so
my Haiku session landed in theirs. I stopped only my instance.

## 2026-10-15 — The context meter explains itself (ADR-217)

User asked for a taller footer and a bigger context indicator with a hover card, unsure what Claude reports.
Read the CLI's bundle: the status line carries the last request's cache split and the session's cost, time and
lines, but not what fills the context (only `/context` has that). The footer is back to 32 pt. `ContextMeter`
shows bar · % · used / window, and hovering (350 ms) or clicking opens the card. `StatusLineReport` reads the new
fields, with 2 tests. Checked in Clinic Dev with a Haiku session, the card opened through its accessibility
action.

## 2026-10-15 — A tab dropped on an area goes there (ADR-218)

User asked for a drop zone at the right edge that shows a drop will open the tab in the right panel. Found that
ADR-215's text payload would have been pasted into a terminal (surfaces take `.string`). The drag now carries
`com.r0adkll.clinic.pane`, declared in `project.yml`; editing `Info.plist` directly is undone, because XcodeGen
writes it. `TabContentView` takes the drop. `PaneDropZones` (ClinicCore, 5 tests) decides between the right edge
(panel hidden), the panel and the main area. A labelled accent highlight shows the zone. The drag needs a check by
hand. `make test` 721 pass.

## 2026-10-15 — The panel does not zoom (ADR-219)

User found zoom confusing beside movable tabs. Removed the buttons, the menu item and chord, the empty panel's
hint, the launch seam, and the zoom state and hosting. The main strip ends with the panel toggle. Build clean,
checked in Clinic Dev.

## 2026-10-15 — The keyboard reaches tabs and sessions (ADR-220)

Step 2 of ADR-212. ⌘W closes the tab the keyboard is in, and on Claude the session. ⌘1–9 and ⌘⇧]/[ work within
the keyboard's area. ⌃⇥ walks sessions by recency, held like ⌘⇥. ⌃⌥⌘↑/↓ walk the sidebar, because ⌥⌘↑/↓ was
already the diff's next file; the user chose this. *Panel ▸ Beside Claude* holds rebindable ⌥ variants of the
openers, Terminal without a default chord since ⌥⌘J shows and hides the panel. Driven through the menu bar in Clinic
Dev. Modal close and held-⌃ walking left unverified.

## 2026-10-16 — Terminals live in sessions, replays in their Claude tab (ADR-221)

Step 3 of ADR-212. The shell tab kind is removed. ⌘T is New Terminal Tab in the selected session.
`openTerminal(in:)` puts a folder's shell in the open session there, or hands it to Ghostty (else Terminal) when
there is none, and the clone sheet always hands off. A run with no session runs without a pane. Replays are hosted
as workspaces, the transcript in the main area, with a Resume button in the header that swaps in the running
session. Checked in Clinic Dev: replay, Resume and New Terminal Tab.

## 2026-10-16 — A card shows its workspace (ADR-222)

Step 4 of ADR-212. Open cards gain `WorkspaceGlyphs`, the main area's tabs, a divider, then the panel's, each
clickable, and nothing while Claude is alone. The existing hover ✕ is relabelled *Close Session*. Checked in Clinic
Dev.

## 2026-10-16 — A session comes back fresh (ADR-223)

User decided against step 5, saved layouts: a session reopened cold should start with Claude alone. Recorded as
ADR-223, superseding ADR-212's persistence section and closing its build order at step 4.

## 2026-10-16 — Older ADRs point at what replaced them

The ADRs the per-session workspace changed now say so: ADR-049 is superseded by ADR-212. ADR-013, 036, 041, 059,
079, 081, 104, 120, 130, 172 and 198 carry a status note and a `superseded-by` naming the part replaced. ADR-042 is
noted as confirmed by ADR-223.

## 2026-10-17 — Crashes leave evidence (ADR-225)

Installed Clinic 0.5.0 crashed twice (11:26:41, 11:33:30) with AppKit's "more Update Constraints in Window passes
than there are views" layout-loop exception. The second trace runs the window's root render into
`ToolbarBridge.preferencesDidChange` → `requestUpdate` on every pass. **Cause not found.**
- Not reproduced in Clinic Dev (main, full screen, the same 1800×1130) with:
  - fast session switching, with and without the panel;
  - a live Chat;
  - synthetic hook state flips;
  - the CLI's busy-terminal sequences written straight to the sessions' ttys;
  - `swift build` bursts under an open Files pane.
- Both crashes fell while the emulator session's terminal was busy in installed Clinic: generating after
  compaction, then `swift test`. Its MCP traffic, the device store (it does not poll) and turn snapshots (nothing
  in the toolbar reads them) were checked and ruled out.

The finding worth keeping is why there was so little to go on. AppKit ends the process with `exit(6)` after an
exception in a display cycle. No signal, so no `.ips`, and nothing on the way out runs. I tried each in turn:
`NSApplicationCrashOnExceptions` (Info.plist and registered default), the uncaught handler, `atexit`, wrapping
`reportException:`, and an `NSApplication` subclass (SwiftUI ignores `NSPrincipalClass` and uses
`AppKitApplication`). So `CrashEvidence` writes at the throw from an exception preprocessor: the exception, then a
workspace dump. The report is provisional and deleted if the app survives 10 s. MetricKit payloads go in the same
`diagnostics/` folder.

Also fixed: the pane host's 34 pt strip and the Run bars are `required − 1`. A pane laid out at zero height had
logged a constraint conflict for every session opened; now none.

Verified in Clinic Dev with the new `-ClinicRaiseInLayoutAfter` seam (report written with the throw stack and the
session's panes), a normal run (no file), and zero conflicts across opening sessions and toggling the panel. 725
ClinicCore and 7 GhosttyBridge tests pass. Not verified: MetricKit delivery to this app.

*When a process dies with no report, check launchd's exit status before reaching for crash APIs.* 1536 is
`exit(6)`, and that alone ruled out every handler that runs at termination.

## 2026-10-17 — Spike: the Android emulator in a panel

User asked whether the emulator could live in a panel like Android Studio's Running Devices. Yes: Studio hides the
emulator's window (`-qt-hide-window -grpc-use-token`) and draws frames from gRPC `streamScreenshot`, sending input
back with `sendTouch`/`sendKey`. Measured on this Mac: 60 fps at full resolution through the `MMAP` transport,
47–67 ms from touch to a changed frame, idle screens push almost nothing. Running emulators are discovered from
`~/Library/Caches/TemporaryItems/avd/running/pid_*.ini` (port and token). An `MMAP` request without explicit
dimensions killed a headless emulator once. Findings and a build outline are in [[Embedded Android Emulator]].
No ADR yet; building it needs one, plus grpc-swift recorded in ADR-058.

## 2026-10-17 — Prototype: a Device pane for running emulators

Built in a worktree, not on main. `Packages/AndroidEmulator` holds the gRPC client generated from the SDK's
proto (grpc-swift 2, checked in) plus discovery and an `EmulatorConnection`. A `device(avdId)` pane kind draws
the emulator in a workspace pane from shared memory frames, with clicks, the wheel and keys sent back. Seen in
Clinic Dev: the live screen in the right panel, and Home reaching the device. Clicks, scrolling and typing are
not yet checked in the app. Shipping it needs an ADR for the pane and for booting emulators hidden, and the
packages recorded in ADR-058. Details in [[Embedded Android Emulator]].

## 2026-10-17 — Emulators run in a Device pane (ADR-224)

User decided the shippable shape: a connection per pane, emulators Clinic boots start hidden and open beside
the run, Android Studio's full toolbar over the screen, several devices at once, physical devices later. Recorded
as ADR-224 (amends ADR-124), with the grpc-swift packages added to ADR-058. Built in the worktree: a Studio-order
toolbar that folds into ⋯ when narrow, rotation and fold-aware touch mapping (`ScreenGeometry`, measured with
`getevent`), screenshots and console recordings saved where macOS saves screenshots, snapshots, Extended Controls,
Stop, and a *Show emulators in Clinic* setting. Checked in Clinic Dev with two emulators: rotate, screenshot and
record. Clicks, typing and folding still need a person, or a foldable AVD that isn't the user's.

## 2026-10-17 — Device tabs reconnect when closed, reopened or switched

User: closing and reopening device tabs, or opening new ones, lost the connection or never made one. Cause:
SwiftUI handed the screen `NSView` made for one Device pane to the next pane shown in the same place, and the
empty `updateNSView` never moved it to the new model. The new pane had no view asking for frames, and the old
view went on driving the closed pane's stopped model (a frozen frame under *Connecting…*). Fix: the screen is
`.id`'d per model and `attach`es to a new one. Also fixed: a resize could cancel a connect mid-flight and leave a
dead *failed* state (connecting is now single-flight and retries while on screen); a stream ending without an
error was never restarted; only the model's current view may stop its stream. Checked in Clinic Dev by
accessibility: three close/reopen cycles each logged a fresh connection, and switching between two device tabs
kept both live.

## 2026-10-17 — Device panes connect to Android Studio's emulators

Android Studio's emulators (and any started without `-grpc-use-token`) write no `grpc.token`, only a `grpc.jwks`
key directory, so the Device pane could list them but never connect. `EmulatorJWT` now registers a process-wide
P-256 key there as a JWK set, waits for `grpc.jwk_active` to list it, and signs a fresh ES256 token (issuer
`android-studio`) per call (ADR-224). The emulator's Tink validator first rejected a bare JWK ("does not contain
a valid jwk"), then a `typ` header. A live test signs in to a real emulator with its token stripped; all 13
AndroidEmulator tests pass with `CLINIC_TEST_AVD`. Not yet tried in the app against Studio's own emulator (none
was running). Installed Clinic crashed three times today during this session's builds (layout loop; see the
crash thread and ADR-225 on main).

## 2026-10-17 — A folded foldable's screen is no longer cut in half

User: the closed Pixel 10 Pro Fold drew half its screen. Measured on campfire-reader-fold (2076×2152 inner,
folded region 0,0,1080×2152): folded, the emulator already sends frames cut to the folded region (1080×2152, or
200×400 for a 400×400 box), and the pane cropped them to the region a second time. `ScreenGeometry.crop` now
crops only a frame that still has the whole display's shape. Separately, on that AVD's API 36 google_apis image
the guest never re-lays-out when folded (`wm folded-area` is set, device state goes CLOSED, but the display stays
2076×2152 and launcher content runs past the fold). `setPosture`, the hinge angle and the console's `fold` all
behave the same, so that is the image, not the pane. The user's Pixel 10 Pro Fold (API 37.1 Play image) was not
booted to compare.

## 2026-10-17 — Emulators are started and stopped from Clinic (ADR-226)

User: not obvious how to start or close an emulator, and a stopped one left its tab "disconnected". Mocked three
directions (Devices pane, capsule, `+` menu) and the stopped states on a canvas, then one Grill round; every
recommendation taken. Every AVD is now in `+` and the empty panel and boots into its tab; the capsule popover has
Start/Stop; Stop Emulator closes its tab after *Shutting down…*; otherwise a tab says *is off* (shut down) or
*quit* (discovery file left behind) with Start. Verified in Clinic Dev by accessibility and window captures: start
from `+`, Stop Emulator closing the tab, `adb emu kill` → off, `kill -9` → quit (log). Clinic Dev's window then
left the AX tree (another Space), so the off state's Start, the capsule buttons, Cold Boot and Wipe Data were not
clicked. `log show` needs `--info` to show the device category's info lines.
## 2026-10-18 — Captured media is shown (ADR-227)
Asked why some sessions never send their screenshots and recordings to the Media pane. A transcript tally said
`show_image` never failed; agents just did not call it (clinic: 217 captures, 7 shows, 16 of 17 sessions none).
Claude Code defers MCP tools, so the agent sees only the name and the server instructions, and the instructions
said nothing about `show_image`. Added a trigger there (only when the tool is offered) and rewrote the
description to lead with when to use it. Extended the instructions test; 725 ClinicCore tests pass. Not verified:
a live session, or whether the show rate rises. That needs a week of sessions and a re-run of the tally.

*A deferred tool's description is invisible until the agent already wants the tool. Put the trigger in the
server instructions.*

## 2026-10-18 — The footer shows the session's pull requests (ADR-228)
User missed the at-a-glance PR tile that ADR-213 removed with the openers. `PRChip` (unused since ADR-212) is
restyled as an unfilled, secondary chip and drawn in the footer before the context gauge, newest three; click
opens like ⌘⇧P, ⌥-click beside Claude. First built beside the panel toggle in the main strip; the user preferred
the bottom bar. Then: while any PR is open, merged and closed ones move behind a `+N` chip whose popover lists
them with glyph, title and summary (a popover because a menu cannot draw the service glyph).

Asked whether a session takes several PRs: it does from `pr-link` records, but `attach_pr` only patched the
in-memory summary, which the next hook-driven refresh rebuilt from the transcript. Attached PRs are now kept in
`ClinicState.attachedPullRequests` and re-applied on every scan. 728 ClinicCore tests pass and Clinic Dev builds.
Not verified on screen by me: Clinic Dev had no session with a PR. The user then tried it and confirmed it works.

*Anything Clinic adds to a transcript-derived summary is gone at the next refresh unless the state file holds it.*

## 2026-10-21 — The close sheet's buttons answer the worktree question (ADR-229)
User wanted a default for the close sheet's Keep/Remove choice (theirs: Remove) and fewer clicks. Under *Ask*
the popup is gone. *Close and Remove Worktree* and *Close and Keep Worktree* are the sheet's buttons, the
new *Default answer* setting picks which comes first, and Return takes it. A clean worktree is not asked about,
so Stop needs no sheet for it. 8 `WorktreeExitTests` pass without git; `factsFromARealWorktree` fails here
because the scratch repo's commit is signed through 1Password, which this shell cannot reach.

Checked in Clinic Dev with a real worktree. The CLI's trust dialog defaults to *No* on this machine, under the
clinic checkout and under `~/Library/Caches` alike, so `-w` would not start. The session was started inside a
`git worktree add` directory instead and given a state with a synthetic `SessionStart`. First run: Remove came
first but accessibility reported no default button.

*NSAlert takes Return off any button with `hasDestructiveAction`, and resets it again in `layout()` and
`runModal()`. A destructive default button cannot be had; draw Remove red only when it is not the default.*

Follow-up: the user wanted the buttons as a vertical list. NSAlert keeps its narrow, stacked layout only while
the alert stays under about 430 pt tall; with four long buttons, ADR-190's full text tipped it into the wide
row. The asking text is now brief (`WorktreeExitFacts.askingText`, names shortened past 24 characters, worst
case about 205 characters). Checked by a layout probe and in Clinic Dev: 260 pt wide, four stacked buttons.

*NSAlert picks stacked or row buttons by height, about 240 characters of text beside four buttons. Keep an
alert's text short when its button order matters.*

Then the user asked for the Close actions in red. The second answer uses `hasDestructiveAction`. The default
answer gets a red `bezelColor` instead, keeping Return. Probed in a scratch app, active: NSAlert resets the
default button's attributed title, so red text on it is lost, but the bezel colour survives. Checked in Clinic
Dev with the app brought to the front for one capture.

*An alert's default button can be coloured only through `bezelColor`; its title colour and the destructive
flag are both taken from it.*

## 2026-10-25 — A session's pull requests share one chip and one row (ADR-230)
User found sessions with several PRs cluttered: a child row per open PR on the card, and three footer chips
plus `+N`. Mocked three directions on a canvas (https://claude.ai/artifact/ST1L7mBorZWdmEEPsuGf43) from two
real Campfire sessions:
- **A**: a row and a chip per stack.
- **B**: one summary row and one chip, each opening a tray.
- **C**: glyph trains, one glyph per PR.

I recommended B for the card and C for the footer. In the Grill round the user chose B for both, and asked
for branch chains to count as stacks.

Built:
- `PRTray`, a popover listing the session's PRs: open stacks top layer first, then open PRs on their own,
  finished stacks, then *Merged and Closed*.
- `PRTrayChip` in the footer for two or more PRs.
- One *N pull requests · 5 failing* child row on the card.
- `PullRequestGroup` and `PullRequestTally` in ClinicCore. Grouping takes GitHub's stack first, else a
  branch chain, and a fork breaks the chain.

742 ClinicCore tests pass.

Checked in Clinic Dev against copies of the two transcripts, in an isolated `CLAUDE_CONFIG_DIR`, with the API
on a closed port. That recipe comes from `scripts/screenshots/run`. Two staging mistakes cost a relaunch
each:
- Clinic Dev keeps its state in `<CLINIC_APP_SUPPORT>/Clinic Dev/state.json`, not `Clinic/`.
- An 81 MB transcript is read head and tail only, so its mid-session `pr-link`s exist only as
  `attachedPullRequests`, which had to be seeded.

The first look caught the card's tray drawing grey titles: a popover inherits its presenter's environment.

*A popover inherits the presenting view's foreground style; give popover content its own absolute ink.*

## 2026-10-25 — Layout loops are witnessed, and releases keep their symbols (ADR-231)

Installed 0.6.0 died at 21:29 on 10-24 with ADR-225's layout-loop exception, after a 20-second hang. ADR-225's
report was there, and so was an unread one from 10-21 11:38. Both say only that it looped: every frame is Apple's.
The unified log had AppKit's display-cycle trace for the last passes. Each pass rendered the root, the toolbar's
preferences came out changed, and `Toolbar.LocationStorage.updatedVendedItems(newFocusedValues:)` dirtied the
window again. In all five crashes the selected session was working. Ghostty's breakpad also left a crash dump of
the same death in `~/.local/state/ghostty/crash/`, 250 ms after the throw.

The user asked what release builds could record, then for all of it, with the dSYMs uploaded to each GitHub
Release. Built:
- **`LoopWitness`** swaps `-[NSWindow updateConstraintsIfNeeded]` to count passes per window per run-loop turn
  and trips at 100. It then arms one observation tracker per value the window reads, has the main views note
  their renders, records 60 passes in full, and writes `diagnostics/loop-<time>.json`. A loop the app survives
  leaves a file too.
- **`Breadcrumbs`** keeps a trail of 300 events, folding repeats, in both reports.
- **dSYMs**: `release.sh` zips them after checking the UUID; `publish` uploads them.

Checked with the new `-ClinicLoopProbe` seam. 200 passes survived and named `tab.pwd`, `RootToolbar` and
`TabFooter`. 10000 passes reproduced the real exception text and left both files. Normal use left nothing.
748 ClinicCore tests pass.

Two findings changed the plan:
- **Swift 6.4's `@Observable` skips notifying when an `Equatable` value is written back unchanged** (checked with
  a probe program). That rules out the unconditional `tab.pwd = p` I had suspected.
- **A settling display cycle takes up to 25 window passes in one turn.** The first trip point of 40 was too
  close, so it is 100.

The first probe dirtied constraints from inside `updateConstraints`, and AppKit refused at once. The real loop
dirties them from `layout()`, and so does the probe now.

*An `@Observable` property written with its current value notifies no one on Swift 6.4, so same-value writes
can't drive SwiftUI loops.*

Then, at the user's go-ahead, uploaded 0.6.0's dSYMs to its GitHub Release as `Clinic-0.6.0-dSYMs.zip`, before
the next build replaced them. The UUID matched the installed build, and the size matched on GitHub.

## 2026-10-31 — The layout loop's first witness report

Installed 0.6.1 died at 08:24:46 with the same *more Update Constraints in Window passes* exception, the sixth
fatal one. [[ADR-231 Layout Loops Are Witnessed And Releases Keep Their Symbols]]'s witness worked. It wrote
`exception-2026-10-31T12-24-46.376Z.json` and its loop file. It had also caught three loops nobody noticed, which
the app survived: 10-28 04:11 (163 passes), 10-30 16:17 (112) and 10-30 20:12 (131).

What the four records show:
- **No observed value changed on any pass**, and no toolbar view, header, root or detail view ran. Toolbar
  widths, the first responder (the selected tab's `GhosttySurfaceView`) and the window frame held still.
- **The only Clinic body that ran was `SessionCard`.** Every visible card in the sidebar ran once per full render,
  about every 38 ms; two cheap passes followed each render.
- **"The selected session was working" no longer holds.** Today the selected tab was idle and only a background
  tab worked; on 10-30 20:12 no tab was working.
- **The only Clinic frames in any stack**, symbolicated with the 0.6.1 dSYM (UUID `51689B3D…`, matching the
  installed build), are `main` and the witness's own `clinic_countedUpdateConstraintsIfNeeded`.
- Each loop began, worked back from its pass rate, within about a second of an event touching a sidebar card: a
  background session's status line, a hook, a title spinner. On 10-30 20:12 it came 3 s after the window became
  key.

The mechanism, from AppKit's display-cycle trace and a disassembly of SwiftUI on macOS 26.6.2:
- The root `NSHostingView` renders and its preferences change.
- `AppKitToolbarStrategy.willReturnUpdates` compares the window's `FocusedValueList.version` with the last one it
  saw.
- On any difference, `Toolbar.LocationStorage.updatedVendedItems(newFocusedValues:)` hands every toolbar item's
  hosting view the focused values and calls `invalidateProperties(.focusedValues, mayDeferUpdate: true)`. It does
  that with no equality check, which dirties the window again in the same display-cycle flush.

So the loop lasts as long as each render gives the focused-value list a new version. Clinic declares no focused
values itself, so the contributors are SwiftUI's own, such as the sidebar `List(selection:)`, its
`contextMenu(forSelectionType:)`, `onExitCommand` and `searchable`. The cards re-rendering inside that `List` are
the lead. Nothing was changed.

*SwiftUI's macOS toolbar re-invalidates every item whenever the focused-value list's version changes, not when its
values do, so whatever re-versions it on every render loops the window.*

## 2026-11-01 — Sidebar rows run only when they change (ADR-232)

The user picked the first proposal from the 10-31 findings: stop the sidebar cards running on every render.
- **Cause.** `SessionCardSlot`, `SessionCard` and `SessionRow` each stored select mode's `onToggle` closure.
  SwiftUI cannot compare a closure, so every row the list handed back counted as changed.
- **Measured first** with a standalone SwiftUI program on macOS 26. In a sidebar `List` of 10 rows, 10 parent
  re-renders ran the closure rows 100 times and the closure-free or `.equatable()` rows 0 times. One change to a
  value an equatable row read still ran all 10.
- **Built:**
  - `SessionSelectBox` toggles `window.bulkSelection` itself and is labelled *Selected* / *Not selected*.
  - `SessionCardSlot` and `SessionRow` are `Equatable`, and the sidebar applies `.equatable()` to both.
  - The witness notes `SessionCardSlot` too.
- **A regression the review caught.** The card's age (*now*, *4m*) had stayed current only because the card ran so
  often. It now ticks in a `TimelineView(.everyMinute)`.
- **Checked in Clinic Dev.** For a before-and-after, a temporary probe write flipped `ClinicShowUsage` on each pass,
  so the sidebar handed its rows back unchanged, on Cards style:
  - before: `Sidebar` 204, `SessionCard` 204;
  - after: `Sidebar` 204, no card or slot.
  The tweak was removed. Select mode, driven by accessibility, still selects and clears a row, and the test
  preferences were deleted.

Whether this ends the loop is open: the next loop file says. Cards absent from its record but the loop still there
would point at SwiftUI's own focused-value sources in the sidebar `List`, and then the brake or an AppKit toolbar.

*A closure stored on a SwiftUI view makes every hand-back from its parent a change, so a `List` of such rows runs
every row's body each time it renders.*

## 2026-11-07 — A run configuration can show its emulator (ADR-233)

The user asked for a per-configuration setting that opens a run's emulator in the right panel, or fronts it, on
every run. Until now only an emulator the run booted itself got a pane.
- **Built:**
  - `showDevice` in `run.json`, written only when true.
  - A checkbox under the editor's Device picker, Android only, since the Simulator already comes forward on each
    run.
  - After the command starts, the emulator's Device pane opens or is fronted in the run's tab.
- **Keyboard rule.** A run the user started fronts the pane like any opener. A run Claude or a turn started brings
  it forward in the right panel without moving the keyboard, and leaves a main-area pane behind the session.
- **Boot.** A configuration with the field boots its emulator without a window even when *Show emulators in
  Clinic* is off.
- **Checked:** the ClinicCore tests pass (a new round-trip test) and Clinic Dev builds. No Android run was made in
  the app, so the pane opening is unverified by hand.

*`Run.hostTabId` is nil for a run whose pane was never fronted, so anything that follows a run to its tab needs
the tab it was started from as well.*

## 2026-11-07 — Two more layout-loop crashes, both on 0.6.1 (ADR-232 unreleased)

Installed Clinic died at 09:42 and 22:34 with the layout loop's exception (907 and 1035 passes, 12 s and 15 s).
- **Both ran 0.6.1 (220).** The `0.6.1` tag is `a4ea5d4`, before ADR-232's `be03af0`, so neither says anything
  about the fix. No loop has yet been recorded on a build that has it; Clinic Dev's only loop files are ADR-232's
  own probe runs.
- **Same signature as 10-31:** no observed value changed, no toolbar or header render, toolbar widths and first
  responder still, and only `SessionCard` ran: ten cards on every third pass. The selected session was idle in the
  22:34 one. Breadcrumbs show tab switches and a `SessionStart` 10–30 s before each trip, as in earlier loops, but
  no single trigger.
- **Across all seven loop records, the loop ends within five passes of the cards stopping.** The four that
  survived end right after a pass that ran fewer cards (7, or none after a run of 2s); the fatal ones run ten cards
  to the end. No loop has continued without cards. That fits ADR-232's theory that the rows sustain the loop,
  though it cannot tell rows-as-cause from rows-as-passenger of a `List` refresh.

The fix is checked only when a loop file comes from a build with it: no `SessionCard`/`SessionCardSlot` in
`renderedTotals` and still looping means the brake or an AppKit toolbar is next.

*A loop's per-pass card counts, printed in a row, show where it ends more plainly than its totals.*

## 2026-11-08 — Device panes share the clipboard (ADR-234)

The user asked whether the emulator pane allowed copy and paste. It did not: ADR-224 deferred clipboard sync and
kept every ⌘ chord for Clinic. They asked for both.
- **Built:**
  - Each pane's connection streams the device's clipboard and puts a device copy on the Mac's clipboard.
  - The Mac's text goes to the device on the pane's next click or key, when the pasteboard's change count moved.
  - The screen view answers Edit ▸ Cut, Copy, Paste and Select All by sending the device the Control chord, after
    any clipboard push has finished.
  - Settings ▸ Sessions ▸ Runs ▸ *Share the clipboard with emulators*, on by default.
- **Two surprises, both measured against a headless emulator:**
  - `streamClipboard` opens with the current text only when it is not empty. So "skip the first message" would
    have eaten the first real copy on a fresh device. The pane reads `getClipboard` first and drops what matches.
  - Mac key code 0 (A) is protobuf's default and never goes on the wire, so every A typed in a Device pane had
    been lost since ADR-224, and so had Control-A. That made Control-C and Control-X look broken: nothing was
    ever selected. A now goes as evdev 30.
- **Checked:** typed `a`, Control-A, C, X and V on one connection, reading the focused field through `uiautomator`
  after each step. A Control-V sent right after `setClipboard` pasted the new text 6 of 6 times. The new live test
  passes with the others, and Clinic Dev builds.
- **Not checked in the app:** `CGPreflightPostEventAccess` is false here, so ⌘V into a pane was not driven. The
  ADR has the recipe for a hand check.

*When a key "does nothing" over gRPC, check whether its code is 0 before suspecting the guest. proto3 drops
default values, so code 0 never reaches the emulator.*

## 2026-11-17 — Clinic builds on Ghostty 1.4 (ADR-235)
- **Asked:** prepare for Ghostty 1.4.0 and evaluate its new features and integration surfaces.
- **Did:** pinned `vendor/ghostty` to `v1.4.0`. Ported GhosttyBridge to the 1.4 header: MIME-aware clipboard reads
  with explicit deny, binary-safe writes, `ghostty_config_key_is_binding`, the action-name table (three tags inserted
  mid-enum), Kitty clipboard request kinds, the OSC 8 URL kind. Ported upstream's #13817, so input-method commits
  are typed input, not pastes. The build script accepts Zig 0.17.x. Setup, the README and CI install `zig@0.17`.
  The evaluation is in [[Ghostty 1.4]]. Follow-ups are in the Backlog.
- **Found:** the tests read `confirm-close-surface`, an enum, through `bool(forKey:)`. libghostty writes a string
  pointer for enums, so 8 bytes landed in a 1-byte `Bool`. The tests passed on 1.3.1 by luck and failed on 1.4.
  Without the new tag-name test, `TabStore`'s `.unhandled(kind: "reload_config")` would have silently stopped matching.
- **Machine:** installed Homebrew `zig` 0.17.1 (it unlinked `zig@0.15` from PATH; the keg remains) and Xcode 27.1's
  Metal Toolchain, which the new Xcode lacked.
- **Checked:** 11/11 GhosttyBridge tests on the 1.4.0 xcframework. `make dev-build` succeeds. Clinic Dev rendered an
  offline Claude Code session in a 1.4 surface, with no Ghostty errors in the log. **Not checked:** dictation, Kitty
  clipboard reads, paste-protection prompts.

*When Ghostty inserts action tags mid-enum, every index-based name table goes stale silently. Pin both ends of such
a table to the C enum in a test.*

## 2026-11-18 — Released 0.7.0 (ADR-153, ADR-169)
- **Asked:** cut a new release.
- **Did:** `scripts/publish 0.7.0 --yes`. The minor bump is for Ghostty 1.4 (ADR-235) and the emulator clipboard
  (ADR-234). It committed the version bump, built and notarized the app, tagged `0.7.0`, created the GitHub Release
  with `Clinic-0.7.0.zip` and its dSYMs, and pushed `clinic 0.7.0` to `r0adkll/homebrew-tap`.
- **Found:** preflight stopped at `notarytool history` with HTTP 403: *"A required agreement is missing or has
  expired."* The user accepted the new Apple Developer agreement. The 403 lasted about 4 more minutes after that.
  The script's hint to re-run `store-credentials` does not fix this error.
- **Checked:** Gatekeeper accepts the zip (Notarized Developer ID). The release is not marked pre-release and has
  both assets. **Not checked:** the smoke test, which `--yes` skips.

*A notarytool 403 that mentions an agreement means the account, not the stored credentials. Sign at
developer.apple.com and wait a few minutes.*

## 2026-11-29 — The Media pane selects several and clears (ADR-236)
- **Asked:** pick several items in the Media pane and act on them, find out why the delete shortcut fails, and add
  a way to clear the pane.
- **Did:** ⌘-click, ⇧-click, ⇧↑/⇧↓ and ⌘A pick rows (`ImageGallery.pickedIds`, `targets(in:)`). Remove, Copy, Copy
  Path, Quick Look, Open in Window and Reveal act on all picked rows, and the header shows an "N selected" chip. ⌫
  and ⌦ remove as well as ⌘⌫. Clear All has a trash button and menu items, behind a confirmation. Picked rows are
  accent only while the viewer holds the keyboard, grey otherwise. `focusViewer(showing:)` promises the keyboard to
  the viewer of the file being shown.
- **Found:** on `main`, ⌘⌫ worked whenever the viewer held the keyboard. Two things made it look broken. The
  selection was drawn in accent while the keyboard was in the terminal, which Ghostty binds ⌘⌫ to "delete line".
  And a click from a video row to an image row focused the player just before it was torn down, so ⌫ reached
  nothing. `NSApp.currentEvent` inside a SwiftUI button action did not carry a synthetic ⌘-click's modifiers;
  `TapGesture().modifiers` does.
- **Checked:** in Clinic Dev with an uncommitted in-app probe that replays keys and clicks through
  `NSApp.sendEvent` (CGEvent posting is denied: the host Clinic's signature doesn't match its Post Event grant).
  Multi-select, removal of the picked rows, neighbour selection, both video/image directions, repeated ⌫, and Clear
  All all passed. **Not checked:** ⌘A and ⌦ in a key window (they arrive through Edit-menu items, which target the
  key window), and the grey unfocused selection on screen.

*To test keyboard paths in Clinic Dev without event-posting rights, add a temporary distributed-notification probe
that builds `NSEvent`s and walks `window.performKeyEquivalent` → `mainMenu.performKeyEquivalent` → `window.sendEvent`.
It also shows which layer took the key.*

## 2026-11-30 — Run configurations take options (ADR-237)
- **Asked:** let a run configuration take flags (single choice, boolean and so on), pick them in a dialog before each
  run, and remember the last values.
- **Decided** in one Grill round. The user accepted every recommendation and added multi-choice:
  - `{{name}}` placeholders that Clinic fills in;
  - choice, boolean, text and multi;
  - a sheet on every UI run, with ⌥ to skip it;
  - values remembered per project in `state.json`;
  - `run(name, options?)` for Claude;
  - the template and option definitions hashed for trust;
  - an Options section in the editor, and a chip in the pane header.
- **Did:**
  - `RunOptions` in ClinicCore: validation, defaults, `resolve`, the environment, placeholders, the summary, and
    POSIX and fish quoting.
  - `RunOptionsSheet`, the `.options` sheet mode, `Run.optionValues` and `resolvedCommand`, and remembering values.
  - The editor's Options cards, the MCP option handling, *Run with Last Options*, the pane-header chip and the pill
    tooltip.
  - A section on options in the set-up prompt.
- **Found:**
  - ⌥⌘R, the chord the round named for skipping the sheet, is already Replay Session (ADR-073). *Run with Last
    Options* takes ⌃⌥⌘R instead.
  - fish never word-splits variables, which is why env vars alone can't carry flags. Typed text needs fish's own
    single-quote escaping (`\\`, `\'`).
  - The argument domain drops a launch argument that starts with `{`, because it fails to parse it as a property
    list, so the smoke key uses `k=v;k=v`.
- **Checked:**
  - `swift test`: 762 pass, 13 of them new. `make build` succeeds.
  - In Clinic Dev with `SHELL` set to fish, on a throwaway project: the sheet rendered and its preview used fish
    quoting. The run received multi-word choices as separate arguments, no arguments for empty options, and a text
    with `'` and `\` as one exact argument. `CLINIC_OPTION_*` was set, the values were remembered, and the header
    chip showed.
  - **Not checked on screen:** ⌥-click, the editor's Options section, a compound's sheet, and the MCP `options`
    argument from a live session.

*fish-aware quoting matters for anything Clinic types into the user's shell: its single quotes are not POSIX's.*
