import AppKit
import ClinicCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Images, animations and videos the agent showed with `show_image` (ADR-056, ADR-174). Right
/// column, ⌘⇧I.
///
/// List-then-detail, in the chrome every other browser in the panel uses (ADR-102), around a viewer
/// that zooms and pans (ADR-106). It was a grid of 160 pt thumbnails over a fixed-size sheet, which
/// gave a reader no way to look at an image closely — the one thing the panel exists for.

/// Everything one Images pane remembers: which image is selected, what the list is filtered to, the
/// viewer's zoom, and the decoded images behind all three.
///
/// It lives on the `PanelPane` like the diff and editor models do, so toggling the panel or switching
/// tabs does not drop the reader's selection — or re-decode every thumbnail.
@MainActor
@Observable
final class ImageGallery {
    var filter = ""
    var selectedId: UUID?
    let zoom = ImageZoomModel()

    /// Decoding is cached but deliberately *not* observed: a cache fill is not a change to the
    /// gallery, and making it one would invalidate the view that asked for it mid-body.
    @ObservationIgnored private var thumbs: [String: NSImage?] = [:]
    @ObservationIgnored private var factsByPath: [String: ImageFacts?] = [:]
    /// One slot: the image on screen. A full-size decode of every image a long session showed would
    /// hold tens of megabytes for pictures nobody is looking at.
    @ObservationIgnored private var open: (path: String, image: NSImage?)?
    /// A video's facts and thumbnail come from AVFoundation, which only answers asynchronously.
    @ObservationIgnored private var videoLoads: [String: Task<Void, Never>] = [:]
    /// Bumped when a video's load lands. The only observed part of the caches, and read by the two
    /// accessors below, so the rows that asked while it was loading ask again (ADR-174).
    private var videosLoaded = 0

    static let thumbnailPixels: CGFloat = 96

    func thumbnail(_ path: String) -> NSImage? {
        _ = videosLoaded
        if let cached = thumbs[path] { return cached }
        if VideoFile.isVideo(path) { loadVideo(path); return nil }
        let image = ImageFile.thumbnail(path, maxPixel: Self.thumbnailPixels)
        thumbs[path] = image
        return image
    }

    func facts(_ path: String) -> ImageFacts? {
        _ = videosLoaded
        if let cached = factsByPath[path] { return cached }
        if VideoFile.isVideo(path) { loadVideo(path); return nil }
        let facts = ImageFile.facts(path)
        factsByPath[path] = facts
        return facts
    }

    /// `facts`, waiting for a video's to load — for a window, which sizes itself to them.
    func loadedFacts(_ path: String) async -> ImageFacts? {
        if VideoFile.isVideo(path) { await loadVideo(path).value }
        return facts(path)
    }

    /// True while a video's facts are still on their way, so a row can say "loading" rather than
    /// "unreadable".
    func isLoading(_ path: String) -> Bool {
        VideoFile.isVideo(path) && factsByPath[path] == nil
    }

    @discardableResult
    private func loadVideo(_ path: String) -> Task<Void, Never> {
        if let running = videoLoads[path] { return running }
        let pixels = Self.thumbnailPixels
        let load = Task { [weak self] in
            async let facts = VideoFile.facts(path)
            async let thumb = VideoFile.thumbnail(path, maxPixel: pixels)
            let (loaded, frame) = await (facts, thumb)
            guard let self else { return }
            factsByPath[path] = .some(loaded)
            thumbs[path] = .some(frame.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) })
            videosLoaded += 1
        }
        videoLoads[path] = load
        return load
    }

    func image(_ path: String) -> NSImage? {
        if VideoFile.isVideo(path) { return nil }
        if let open, open.path == path { return open.image }
        let image = ImageFile.full(path)
        open = (path, image)
        return image
    }

    /// Newest first, ranked by the same matcher the file browsers use (ADR-102) over the caption and
    /// the file's name — the two things a reader remembers about an image.
    func rows(_ items: [ClinicState.Attachment]) -> [ClinicState.Attachment] {
        let query = filter.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return items }
        return items.compactMap { item -> (ClinicState.Attachment, Int)? in
            let name = (item.path as NSString).lastPathComponent
            let best = [name, item.caption ?? ""].compactMap { FuzzyMatcher.match(query, in: $0)?.score }.max()
            return best.map { (item, $0) }
        }
        .sorted { $0.1 > $1.1 }
        .map(\.0)
    }

    /// The image on screen: the one selected, or the newest when the selection has gone (removed,
    /// or filtered out from under it). One rule, used by the pane and by ⌘Y.
    func selection(in rows: [ClinicState.Attachment]) -> ClinicState.Attachment? {
        rows.first { $0.id == selectedId } ?? rows.first
    }

    func step(_ delta: Int, in rows: [ClinicState.Attachment]) {
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == selectedId } ?? 0
        let next = min(max(current + delta, 0), rows.count - 1)
        select(rows[next].id)
    }

    // MARK: Picking several (ADR-236)

    /// The rows a verb acts on, beyond the one on screen: ⌘-click, ⇧-click, ⇧↑ / ⇧↓ and ⌘A add to
    /// it. Empty, or holding only the selection, means "just the one on screen".
    ///
    /// `selectedId` stays the item the detail shows — the last row clicked — so picking several never
    /// leaves the viewer without a picture, and a plain click or ↑ / ↓ collapses back to one.
    var pickedIds: Set<UUID> = []
    /// Where a ⇧-click or ⇧-arrow range starts: the last row clicked without ⇧.
    @ObservationIgnored private var anchorId: UUID?

    /// A plain click, an arrow, a new image: this one row, and only it.
    func select(_ id: UUID) {
        selectedId = id
        pickedIds = []
        anchorId = id
    }

    /// A click on a row, read the way Finder reads it: ⌘ toggles the row in or out of the selection,
    /// ⇧ selects the range from the last plain click to here, nothing selects just this row.
    func click(_ id: UUID, modifiers: NSEvent.ModifierFlags, in rows: [ClinicState.Attachment]) {
        if modifiers.contains(.command) {
            var picked = targets(in: rows).map(\.id).reduce(into: Set<UUID>()) { $0.insert($1) }
            if picked.contains(id), picked.count > 1 {
                picked.remove(id)
                // The detail moves to a row that is still picked rather than showing one that is not.
                if selectedId == id { selectedId = rows.first { picked.contains($0.id) }?.id }
            } else {
                picked.insert(id)
                selectedId = id
            }
            pickedIds = picked
            anchorId = selectedId
        } else if modifiers.contains(.shift), let anchor = anchorId ?? selection(in: rows)?.id {
            pickRange(from: anchor, to: id, in: rows)
        } else {
            select(id)
        }
    }

    /// ⇧↑ / ⇧↓: move the end of the range by one row, keeping its start where it was.
    func extend(_ delta: Int, in rows: [ClinicState.Attachment]) {
        guard let current = selection(in: rows), let index = rows.firstIndex(where: { $0.id == current.id }) else { return }
        let next = rows[min(max(index + delta, 0), rows.count - 1)].id
        pickRange(from: anchorId ?? current.id, to: next, in: rows)
    }

    func selectAll(_ rows: [ClinicState.Attachment]) {
        guard !rows.isEmpty else { return }
        if selection(in: rows) == nil { selectedId = rows.first?.id }
        pickedIds = Set(rows.map(\.id))
    }

    private func pickRange(from anchor: UUID, to id: UUID, in rows: [ClinicState.Attachment]) {
        guard let start = rows.firstIndex(where: { $0.id == anchor }),
              let end = rows.firstIndex(where: { $0.id == id }) else { return select(id) }
        pickedIds = Set(rows[min(start, end)...max(start, end)].map(\.id))
        selectedId = id
        anchorId = anchor
    }

    /// What a verb acts on, in list order: every picked row that is still listed, or the one on screen.
    func targets(in rows: [ClinicState.Attachment]) -> [ClinicState.Attachment] {
        let picked = rows.filter { pickedIds.contains($0.id) }
        if picked.count > 1 { return picked }
        return selection(in: rows).map { [$0] } ?? []
    }

    func isPicked(_ id: UUID, in rows: [ClinicState.Attachment]) -> Bool {
        targets(in: rows).contains { $0.id == id }
    }

    /// After `removed` leave the list: the row that slid into the first removed row's place, or the
    /// one before it at the end of the list — where the reader's eye already is, as in Finder.
    func selectNeighbour(of removed: Set<UUID>, in rows: [ClinicState.Attachment]) {
        guard let first = rows.firstIndex(where: { removed.contains($0.id) }) else { return }
        let after = rows[first...].first { !removed.contains($0.id) }
        let before = rows[..<first].last
        if let next = after ?? before { select(next.id) } else { selectedId = nil; pickedIds = [] }
    }
}

// MARK: - The pane

struct AttachmentsPanel: View {
    @Environment(SessionStore.self) private var sessions
    let tab: Tab
    @Bindable var gallery: ImageGallery

    /// The width on screen while a drag is in flight; the stored width takes over until then. The
    /// column reads *this*, so the seam moves with the pointer rather than when the drag ends
    /// (ADR-102).
    @State private var live: CGFloat = 0

    private var prefs: ImagePrefs { ImagePrefs.shared }
    private var showList: Binding<Bool> {
        Binding(get: { ImagePrefs.shared.showList }, set: { ImagePrefs.shared.showList = $0 })
    }

    /// Newest first: the image the agent just showed is the one you came to look at.
    private var items: [ClinicState.Attachment] {
        guard let id = tab.sessionId else { return [] }
        return (sessions.state.attachments[id] ?? []).reversed()
    }

    private var rows: [ClinicState.Attachment] { gallery.rows(items) }
    private var selected: ClinicState.Attachment? { gallery.selection(in: rows) }

    var body: some View {
        Group {
            if items.isEmpty {
                VStack(spacing: 0) {
                    PaneHeader {
                        Label("Media", systemImage: "photo.on.rectangle")
                            .font(.system(size: PaneMetrics.label, weight: .medium))
                        Spacer(minLength: 0)
                    }
                    Divider()
                    ContentUnavailableView("Nothing shown yet", systemImage: "photo",
                                           description: Text("Screenshots, GIFs and videos the agent shows with show_image appear here."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                browser
            }
        }
        // `show_image` opens this pane and means "look at this one", so a new image takes the
        // selection even when the reader had walked back to an older one.
        .onChange(of: items.first?.id) { _, newest in
            if let newest { gallery.select(newest) }
        }
        .confirmationDialog(clearTitle, isPresented: $confirmingClear) {
            Button("Clear All", role: .destructive) { run(.clearAll) }
        } message: {
            Text("The files stay where they are on disk.")
        }
    }

    @State private var confirmingClear = false
    private var clearTitle: String {
        items.count == 1 ? "Clear the 1 item from Media?" : "Clear all \(items.count) items from Media?"
    }

    private var browser: some View {
        GeometryReader { geo in
            let width = ImagePrefs.clamp(live > 0 ? live : prefs.listWidth, available: geo.size.width)
            HStack(spacing: 0) {
                if prefs.showList {
                    VStack(spacing: 0) {
                        listHeader
                        Divider()
                        list
                    }
                    .frame(width: width)
                    TreeSplitHandle(width: $live,
                                    base: width,
                                    clamp: { ImagePrefs.clamp($0, available: geo.size.width) },
                                    commit: { ImagePrefs.shared.listWidth = $0 })
                }
                VStack(spacing: 0) {
                    detailHeader
                    Divider()
                    detail
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    // MARK: List

    private var listHeader: some View {
        PaneHeader {
            TreeToggleButton(isOn: showList, shownHelp: "Hide the media list", hiddenHelp: "Show the media list")
            TreeFilterField(text: $gallery.filter, matches: rows.count, total: items.count)
            PaneIconButton(symbol: "trash", help: "Clear all media") { confirmingClear = true }
        }
    }

    @ViewBuilder
    private var list: some View {
        if rows.isEmpty {
            VStack {
                Text("Nothing matches").font(.system(size: PaneMetrics.label)).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.top, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { item in
                            ImageRowView(item: item,
                                         thumbnail: gallery.thumbnail(item.path),
                                         facts: gallery.facts(item.path),
                                         loading: gallery.isLoading(item.path),
                                         isSelected: gallery.isPicked(item.id, in: rows),
                                         emphasized: gallery.zoom.hasKeyboard) { modifiers in
                                gallery.click(item.id, modifiers: modifiers, in: rows)
                                // Clicking a row hands the pane's keyboard to the viewer, so ↑/↓,
                                // space, return, ⌘C and ⌘⌫ answer from either half (ADR-107).
                                gallery.zoom.focusViewer(showing: gallery.selection(in: rows)?.path)
                            }
                            .id(item.id)
                            .contextMenu { verbs(for: item) }
                        }
                    }
                    .padding(.horizontal, FileTreeMetrics.listInset)
                    .padding(.vertical, 4)
                }
                .onChange(of: selected?.id) { _, id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
    }

    /// Every verb, from wherever it was asked for: the list's keys, the viewer's keys, the context
    /// menus and the header.
    private func run(_ command: ImageCommand) {
        let targets = gallery.targets(in: rows)
        switch command {
        case .step(let delta): gallery.step(delta, in: rows)
        case .extend(let delta): gallery.extend(delta, in: rows)
        case .selectAll: gallery.selectAll(rows)
        case .quickLook:
            // Several picked: Quick Look walks those, as Finder's does. One: the whole gallery.
            ImageQuickLook.shared.toggle(paths: (targets.count > 1 ? targets : rows).map(\.path), showing: selected?.path)
        case .openWindow: for item in targets { ImageWindowController.show(item) }
        case .copy: ImageClipboard.copy(targets.map(\.path))
        case .remove: remove(targets)
        case .clearAll:
            guard let id = tab.sessionId else { return }
            sessions.update { state in state.attachments[id] = nil }
            gallery.selectedId = nil
            gallery.pickedIds = []
        }
    }

    private func remove(_ targets: [ClinicState.Attachment]) {
        guard !targets.isEmpty, let id = tab.sessionId else { return }
        let ids = Set(targets.map(\.id))
        gallery.selectNeighbour(of: ids, in: rows)
        sessions.update { state in state.attachments[id]?.removeAll { ids.contains($0.id) } }
        // Removing a row rebuilds the pane's subtree and the window drops the first responder
        // with it, so the next keystroke went to the session tab behind the panel. The viewer
        // that comes up for the next row takes the keyboard back, which keeps ⌫ repeatable.
        if let next = selected { gallery.zoom.focusViewer(showing: next.path) }
    }

    // MARK: Detail

    @ViewBuilder
    private var detailHeader: some View {
        PaneHeader {
            if !prefs.showList {
                TreeToggleButton(isOn: showList, shownHelp: "Hide the media list", hiddenHelp: "Show the media list")
            }
            if let item = selected {
                // The name only: the pixel dimensions and the file size live in the viewer's own
                // footer, beside the zoom they explain.
                Text((item.path as NSString).lastPathComponent)
                    .font(.system(size: PaneMetrics.label, weight: .medium))
                    .lineLimit(1).truncationMode(.middle)
                    .help(item.path)
                // Several picked: say so, because the verbs beside it now act on all of them.
                let picked = gallery.targets(in: rows).count
                if picked > 1 {
                    Text("\(picked) selected")
                        .font(.system(size: FileTreeMetrics.subtitleSize, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color.accent)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Color.accent.opacity(0.15), in: Capsule())
                        .fixedSize()
                }
                Spacer(minLength: 4)
                let index = rows.firstIndex { $0.id == item.id } ?? 0
                PaneIconButton(symbol: "chevron.up", help: "Previous (↑)") { run(.step(-1)) }
                    .disabled(index == 0)
                PaneIconButton(symbol: "chevron.down", help: "Next (↓)") { run(.step(1)) }
                    .disabled(index >= rows.count - 1)
                PaneIconButton(symbol: "eye", help: plays(item) ? "Quick Look (⌘Y)" : "Quick Look (space)") { run(.quickLook) }
                PaneIconButton(symbol: "macwindow.badge.plus", help: "Open in a window (return)") { run(.openWindow) }
                PaneIconMenu(symbol: "ellipsis.circle", help: "More actions") { verbs(for: item) }
            } else {
                Text("Select something to view").font(.system(size: PaneMetrics.label)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let item = selected {
            ImageDetailView(path: item.path,
                            caption: item.caption,
                            image: gallery.image(item.path),
                            facts: gallery.facts(item.path),
                            model: gallery.zoom,
                            onCommand: run)
                .contextMenu { verbs(for: item) }
        } else {
            Color(nsColor: .underPageBackgroundColor)
        }
    }

    // MARK: Verbs

    /// One menu, used by the row's context menu, the viewer's, and the header's overflow — so an
    /// image's actions are the same wherever you reach for them.
    ///
    /// With several rows picked, a menu opened on one of them acts on all of them, as Finder's does;
    /// opened on a row outside the selection, it acts on that row alone (ADR-236).
    @ViewBuilder
    private func verbs(for item: ClinicState.Attachment) -> some View {
        let picked = gallery.targets(in: rows)
        let targets = picked.contains { $0.id == item.id } ? picked : [item]
        let many = targets.count > 1
        // The keys are spelled out in the titles rather than attached with `.keyboardShortcut`: a
        // bare space or return registered as a menu equivalent would be a key equivalent for the
        // whole window, and the terminal one keystroke away needs both of them.
        // Space plays and pauses anything that moves (ADR-174), so there the menu names ⌘Y instead.
        Button(plays(item) ? "Quick Look  ·  ⌘Y" : "Quick Look  ·  Space") {
            ImageQuickLook.shared.show(paths: (many ? targets : rows).map(\.path), showing: item.path)
        }
        Button(many ? "Open \(targets.count) in Windows  ·  Return" : "Open in Window  ·  Return") {
            for target in targets { ImageWindowController.show(target) }
        }
        Button("Reveal in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting(targets.map { URL(fileURLWithPath: $0.path) })
        }
        Divider()
        Button(copyTitle(targets) + "  ·  ⌘C") { ImageClipboard.copy(targets.map(\.path)) }
        Button(many ? "Copy \(targets.count) Paths" : "Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(targets.map(\.path).joined(separator: "\n"), forType: .string)
        }
        Divider()
        Button("Select All  ·  ⌘A") { run(.selectAll) }.disabled(rows.count < 2)
        Divider()
        Button(many ? "Remove \(targets.count) Items  ·  ⌘⌫" : "Remove  ·  ⌘⌫", role: .destructive) { remove(targets) }
        Button("Clear All…", role: .destructive) { confirmingClear = true }
    }

    private func copyTitle(_ targets: [ClinicState.Attachment]) -> String {
        if targets.count > 1 { return "Copy \(targets.count) Items" }
        return targets.first.map { VideoFile.isVideo($0.path) } == true ? "Copy Video" : "Copy Image"
    }

    private func plays(_ item: ClinicState.Attachment) -> Bool {
        VideoFile.isVideo(item.path) || gallery.facts(item.path)?.kind == .animated
    }
}

enum ImageClipboard {
    /// The image *and* its URL, so the clipboard works both in an editor that wants pixels and in
    /// Finder, which wants a file.
    ///
    /// A video is its URL alone; an animation is its URL and the file's own bytes under its own type,
    /// because `NSImage` would flatten a GIF to its first frame (ADR-174).
    /// Several files go as their URLs alone, as Finder copies them: pixels on the clipboard can only
    /// be one picture (ADR-236).
    static func copy(_ paths: [String]) {
        guard paths.count > 1 else {
            if let path = paths.first { copy(path) }
            return
        }
        let board = NSPasteboard.general
        board.clearContents()
        board.writeObjects(paths.map { URL(fileURLWithPath: $0) as NSURL })
    }

    static func copy(_ path: String) {
        let board = NSPasteboard.general
        board.clearContents()
        let url = URL(fileURLWithPath: path)
        if VideoFile.isVideo(path) {
            board.writeObjects([url as NSURL])
        } else if ImageFile.facts(path)?.kind == .animated,
                  let type = UTType(filenameExtension: url.pathExtension),
                  let data = try? Data(contentsOf: url) {
            let item = NSPasteboardItem()
            item.setData(data, forType: NSPasteboard.PasteboardType(type.identifier))
            item.setString(url.absoluteString, forType: .fileURL)
            board.writeObjects([item])
        } else {
            var objects: [NSPasteboardWriting] = [url as NSURL]
            if let image = NSImage(contentsOfFile: path) { objects.insert(image, at: 0) }
            board.writeObjects(objects)
        }
    }
}

// MARK: - A row

/// One image in the list: a thumbnail, its caption or name, and its size and age.
///
/// A dedicated row rather than `FileTreeRowView` because an image's identity *is* its thumbnail, and
/// the thumbnail needs a row two and a half times the height of a file name. It borrows the rest —
/// full-width `Button`, the same selection and hover fills, the same corner radius (ADR-099).
private struct ImageRowView: View {
    let item: ClinicState.Attachment
    let thumbnail: NSImage?
    let facts: ImageFacts?
    var loading = false
    let isSelected: Bool
    /// The pane holds the keyboard. A selection drawn in accent while keys go to the terminal said
    /// "⌘⌫ removes this" and then the terminal deleted its line instead (ADR-236); Finder greys a
    /// selection its keys cannot reach for the same reason.
    var emphasized = true
    /// A click, with the ⌘ or ⇧ it was made with (ADR-236).
    let activate: (NSEvent.ModifierFlags) -> Void

    @State private var hovering = false

    private var fill: Color {
        if isSelected, emphasized { return Color.accent.opacity(hovering ? 0.26 : 0.20) }
        if isSelected { return Color.primary.opacity(hovering ? 0.16 : 0.12) }
        if hovering { return Color.primary.opacity(0.09) }
        return .clear
    }

    private var title: String {
        if let caption = item.caption, !caption.isEmpty { return caption }
        return (item.path as NSString).lastPathComponent
    }

    var body: some View {
        Button { activate([]) } label: {
            HStack(spacing: 8) {
                thumb
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: FileTreeMetrics.nameSize, weight: isSelected ? .semibold : .regular))
                        .lineLimit(2)
                    HStack(spacing: 5) {
                        if let facts {
                            Text(facts.dimensions).monospacedDigit()
                            Text("·")
                        }
                        Text(item.addedAt, format: .relative(presentation: .named))
                    }
                    .font(.system(size: FileTreeMetrics.subtitleSize))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(fill, in: RoundedRectangle(cornerRadius: FileTreeMetrics.radius))
        }
        .buttonStyle(.plain)
        // The modifiers come with the gesture rather than from `NSEvent.modifierFlags` inside the
        // button's action, which SwiftUI runs after the click it belongs to.
        .highPriorityGesture(TapGesture().modifiers(.command).onEnded { activate(.command) })
        .highPriorityGesture(TapGesture().modifiers(.shift).onEnded { activate(.shift) })
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.1), value: hovering)
        .help(item.caption ?? item.path)
    }

    @ViewBuilder
    private var thumb: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.06))
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    // A 4 × 4 image scaled up to a 48 pt box is a smear under any smoothing; a
                    // photo scaled down needs it. The image's own size decides.
                    .interpolation((facts?.pixels.width ?? 999) < 48 ? .none : .medium)
                    .scaledToFit()
                    .padding(1)
            } else {
                Image(systemName: loading ? "film" : "exclamationmark.triangle")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 48, height: 38)
        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.10)) }
        .overlay(alignment: .bottomTrailing) { badge }
    }

    /// What says a thumbnail moves: a play glyph and its length, over the frame's corner (ADR-174).
    @ViewBuilder
    private var badge: some View {
        if let facts, facts.kind.plays {
            HStack(spacing: 2) {
                Image(systemName: facts.kind == .video ? "play.fill" : "infinity")
                    .font(.system(size: 6, weight: .bold))
                if let length = facts.length { Text(length).monospacedDigit() }
            }
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 3))
            .padding(2)
        }
    }
}
