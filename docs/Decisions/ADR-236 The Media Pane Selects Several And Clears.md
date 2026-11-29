---
status: accepted
date: 2026-11-29
amends: "[[ADR-107 The Images Pane Has A Finder Keyboard]] (the remove keys, ⇧-arrows and ⌘A, how a click hands over the keyboard), [[ADR-174 The Images Pane Plays Media]] (the same keys in the video player)"
tags: [adr, ui, panel, images, media, keyboard, selection]
---
# ADR-236: The Media pane selects several and clears

## Context
User (2026-11-29): *"In the media tab we should be able to select more than one and act upon them (like delete,
which the keyboard shortcut doesn't seem to be working for right now). We should also be able to clear them all out
at once"*

The pane acted on one item at a time, and the only way to empty it was ⌘⌫ once per item.

On `main`, ⌘⌫ was replayed in Clinic Dev through `NSApp.sendEvent`, the path a real keystroke takes (an in-app probe
that was not committed, because the Claude Code host could not post events). It removed the item every time the
viewer held the keyboard. Two things made it look broken:

1. **The selection looked focused when it was not.** A new item takes the selection and the row is drawn in accent.
   But the pane never takes the keyboard (ADR-107), so ⌘⌫ went to the terminal, which Ghostty binds to "delete
   line" by default. The reader saw a selected row, pressed the key, and the row stayed while the prompt line went.
2. **A click from a video to an image lost the keyboard.** The row's action focused `keyView` before SwiftUI had
   swapped the player for the canvas, so the keyboard went to the player, which then left the window. ⌫ reached
   nothing. Measured: video → image → ⌫ removed nothing; image → video → ⌫ worked. Asking again on the next turn did
   not fix it.

## Decision

### Several rows can be picked, the way Finder picks them
- **⌘-click** adds a row to the selection or takes it out. **⇧-click** selects the range from the last plain click.
  **⇧↑ / ⇧↓** grow or shrink that range. **⌘A** (and Edit ▸ Select All) selects every listed row.
- A plain click, ↑ / ↓, or a new item from `show_image` goes back to one row.
- The detail keeps showing one item: the last row clicked. `ImageGallery.selectedId` keeps that meaning, and
  `pickedIds` holds the rest. `targets(in:)` is what every verb acts on: the picked rows in list order, or the one on
  screen.
- The detail header shows **"N selected"** as an accent chip while more than one row is picked, because the verbs
  beside it now act on all of them.
- The row reads ⌘ and ⇧ from `TapGesture().modifiers(_:)`, set as high-priority gestures on its button. Inside the
  button's action, `NSApp.currentEvent` did not carry the modifiers (measured: a synthetic ⌘-click landed as a
  plain click).

### Every verb takes the selection
| Verb | One item | Several |
|---|---|---|
| Remove (⌫, ⌦, ⌘⌫) | that item | all of them |
| Copy (⌘C) | image, animation bytes or video URL (ADR-174) | the files' URLs, as Finder copies several files |
| Copy Path | the path | one path per line |
| Quick Look | walks the whole gallery | walks the picked items |
| Open in Window (Return) | one window | one window each |
| Reveal in Finder | selects it | selects all of them |

A context menu opened on a picked row acts on the whole selection. Opened on a row outside it, the menu acts on that
row alone, as Finder's does. After a removal, the selection moves to the row that slid into the first removed
row's place (or the one above it at the end of the list), not back to the newest.

### Plain Delete removes too
⌫ and ⌦ remove, as well as ⌘⌫. Someone deleting a screenshot reaches for Delete, as in Photos, and nothing else in
the pane uses those keys. They only work after a click puts the keyboard in the pane, so the terminal never loses
them. The canvas and the player also answer `delete:` and `selectAll:`, so the Edit menu's Delete and Select All
work and light up while the pane has the keyboard. With the window key, ⌦ and ⌘A both arrive through those menu items.

### Clear All, behind one confirmation
A trash button in the list header and **Clear All…** at the end of every menu empty the pane. It clears every item,
not just the ones the filter shows, because that is what the name says. A confirmation dialog states the count and
says the files stay on disk. One removal is a keystroke and needs no prompt. Clearing a long session's history
cannot be undone, so it gets one.

### The selection shows where the keyboard is
A picked row is drawn in **accent only while the viewer holds the keyboard**, and in grey otherwise, as Finder draws
a selection its keys cannot reach. `ImageZoomModel.hasKeyboard` follows the canvas's and the player's
`becomeFirstResponder` / `resignFirstResponder` (and their leaving the window). This keeps ADR-107's rule that the
pane never takes the keyboard on its own, and it stops claiming that the keys go there.

### A click promises the keyboard to the file it shows
`focusViewer(showing:)` focuses now only when the viewer on screen is already showing that file. Otherwise it records
the path, and the canvas or player that comes up showing it claims the keyboard on the next turn
(`viewerUpdated(_:path:)`, called from both `updateNSView`s). Removal uses the same path, so ⌫ repeats without the
old `Task` retry.

## Rejected
- **Taking the keyboard when the pane opens or when its tab is clicked**, so ⌘⌫ would work without a click.
  ADR-107 and ADR-197 rejected this for good reasons: `show_image` opens the pane while the reader is typing to the
  agent.
- **A menu-bar Remove item with ⌘⌫.** Menu key equivalents come after the views' own, so the focused terminal would
  still take ⌘⌫ first. When the terminal is focused, that is the right outcome.
- **Undo for Clear All** instead of a confirmation. It would need an undo manager that no other pane has, for a
  verb used rarely.

## Consequences
- `ImageCommand` gains `extend`, `selectAll` and `clearAll`, and `isRemoveKey(_:)` is shared by the canvas and the
  player. An image window ignores the new cases.
- `ImageClipboard.copy(_: [String])` handles several files.
- Verified in Clinic Dev with commands replayed through an in-app probe and rows clicked at their accessibility
  positions: ⌘-click added and removed rows (chip 2 → 3 → 2), ⇧-click selected a range, ⇧↓ extended it, ⌘⌫ and plain
  ⌫ removed the picked rows and selected the neighbour, video → image → ⌫ and image → video → ⌫ both removed, and ⌫
  repeated. Clear All emptied the pane after its dialog and left the files on disk. A screenshot showed three accent
  rows and the "3 selected" chip. **Not checked:** ⌘A and ⌦ in a key window, because the probe could not make
  Clinic Dev key, and the grey unfocused selection on screen.
