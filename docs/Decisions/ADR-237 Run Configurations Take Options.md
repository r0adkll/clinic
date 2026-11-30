---
status: accepted (built 2026-11-30)
date: 2026-11-30
amends: "[[ADR-122 Projects Have Run Configurations]] (an `options` field, a sheet before each run from the UI, `run`'s arguments, the trust fingerprint) and [[ADR-073 Rebindable Shortcuts]] (*Run with Last Options*)"
tags: [adr, ui, runs, mcp]
---
# ADR-237: Run configurations take options

## Context
User (2026-11-30): *"I have a project recently that the run takes several different flags (single choice, boolean,
etc) and it would be nice to support these in our run configurations. Like if you hit run you are presented with a
dialog that let's you customize these flags per-run (and remembers the last run options)"*

Under [[ADR-122 Projects Have Run Configurations]] a configuration is one fixed command line, so every combination of
flags has to be its own configuration. The user's run files show what that costs:
- **blasty-barrels** has *Play*, *Play (Landscape)*, *Autoplay Bot*, *Shop Screen*, *Perk Picker* and *Game Over
  Screen*. All six run the same Godot command and differ only by `--resolution`, `--autoplay` or `--screen=…`.
- **Campfire** has *Desktop* and *Desktop (VLC engine)*, which differ by `-Pcampfire_desktop_audio_engine=vlc`. It also
  has three Android flavours that differ by one word.
- **cassette**'s *Wear Sample Data* already passes a flag through `env` (`--es state $STATE`), and changing it means
  editing the file.

The user's shell is fish, which never word-splits a variable. A command that read option values as `$VAR` would get
`--resolution 1280x800` as one argument, and an empty value as one empty argument. So environment variables alone
can't carry flags.

## Options
Seven questions were put to the user on 2026-11-30 in one Grill round. The chosen answer is in bold. Every
recommendation was accepted, and multi-choice was added.

| Question | Options |
|---|---|
| How values reach the command | **`{{name}}` placeholders that Clinic fills in**; `$VAR` only; appended to the end |
| Option types | **choice, boolean, text, multi-choice** |
| When the sheet appears | **Every Run from the UI, filled in from last time; ⌥ skips it; Restart and re-run after a turn reuse that run's values**; only on ⌥; a per-configuration toggle |
| Where last values live | **`state.json`, per project and configuration**; per checkout; in the repo |
| What Claude can pass | **`run(name, options?)`**; the user's last values only |
| Trust | **Hash the template and the option definitions**; hash the filled-in command |
| Editor and visibility | **An Options section in the editor; values in the pane header and the pill's tooltip**; also on the pill |

## Decision

### A configuration declares options, and its command names them
```json
{ "id": "play", "name": "Play", "icon": "gamecontroller",
  "command": "godot --path . {{resolution}} -- {{screen}} {{autoplay}} {{extras}} --seed={{seed}}",
  "options": [
    { "id": "screen", "label": "Screen", "type": "choice", "default": "--screen=shop",
      "choices": [{ "label": "Title", "value": "" }, { "label": "Shop", "value": "--screen=shop" }, "--screen=perk"] },
    { "id": "resolution", "label": "Resolution", "type": "choice",
      "choices": [{ "label": "Portrait", "value": "" }, { "label": "Landscape", "value": "--resolution 1280x800" }] },
    { "id": "autoplay", "label": "Autoplay", "type": "boolean", "ifTrue": "--autoplay" },
    { "id": "extras", "label": "Extras", "type": "multi", "choices": ["--fps", "--mute"], "default": ["--mute"] },
    { "id": "seed", "label": "Seed", "type": "text" }
  ] }
```
- **`id`** is the placeholder's name: letters, digits, `-` and `_`. `label` defaults to the id.
- **`type`** is one of four:

  | Type | What `{{id}}` becomes |
  |---|---|
  | `choice` | The picked choice's `value`, as written |
  | `multi` | The picked values, in the file's order, joined by spaces |
  | `boolean` | `ifTrue` when on and `ifFalse` (or nothing) when off. With neither given, `true` or `false` |
  | `text` | The typed text, quoted for the user's shell as one argument. Empty inserts nothing |

  An unknown type reads as `text`, so a newer Clinic's file still loads.
- **A choice** is a bare string, which is both label and value, or `{ "label", "value" }`. A value may be empty
  (inserts nothing) or several words (`--resolution 1280x800`).
- **`default`** is a choice's value or label, a bool, a text, or a list. Without one, a choice starts on its first
  entry, a multi-choice and a checkbox start empty or off, and a text starts empty.
- **Values from the file go in unquoted and typed text goes in quoted.** Choices and checkbox texts come from the
  trusted file, so they may carry several arguments. Text is the one thing typed at run time, so it is always quoted
  and can never become shell syntax. Quoting follows `$SHELL`: fish reads `\\` and `\'` inside single quotes, so for
  fish Clinic escapes both, and POSIX shells get `'…'\''…'`.
- **Each option is also in the environment** as `CLINIC_OPTION_<ID>` (uppercase, non-alphanumerics as `_`), with its
  unquoted value, for scripts that would rather read a variable. The prefix means an option named `path` can never
  replace `PATH`.
- **A placeholder that names no option** is left as written, and the editor points it out.
- **A compound has no options of its own.** Running one asks for each member's options, grouped under the member's
  name.

### The sheet before each run
- **Every Run from the UI asks first** when the configuration has options. That covers the pill, ⌘R, the Run menu, the
  project menu, the picker's ⌘↩, and a pane's *Run Again*. The menu item reads *Run Play…* to say a sheet comes next.
- **The sheet** (*Run ‹name›*) has a row per option:
  - a choice shows as segments when it has up to four short labels, otherwise as a pop-up;
  - a checkbox, a text field (↩ runs), or one checkbox per multi-choice value;
  - **Runs**, the command as it will run, updated while you edit.
  - *Reset to Defaults*, *Edit Configuration…*, *Cancel* and **Run** (↩).
- **Values open filled in from last time**, made valid against the file as it is now. A remembered choice the file no
  longer has falls back to the default.
- **Skipping the sheet**: ⌥-click (on the pill, a menu item or the project menu), or *Run ▸ Run with Last Options*
  (⌃⌥⌘R, a new `ShortcutAction`). Both run with the last values. **This changes the chord from the round's ⌥⌘R**,
  which [[ADR-073 Rebindable Shortcuts]] already gives to *Replay Session…*. ⌃ is added the same way ⌃⌘. was for Stop
  Run.
- **Restart reuses the run's own values without asking.** That covers ↻ in the pane header, *Restart* on the failure
  bar, *Try Again*, a restart because the configuration was run while still running, and re-run after a turn. The
  sheet is for choosing; restarting repeats.
- **The picker** (⌃⌘R) opens the options in the same sheet rather than closing one sheet and opening another.

### Remembered per project
- `state.json` gains **`runOptionsByProject`**: project → configuration id → option id → value. The project root and
  its worktrees share it, and it never enters the repo, the same as `runSelectionByProject`.
- Only values the user runs with from the UI are remembered. Claude's never are.

### What a run shows
- **The pane header** carries a chip after the branch and device: `⚙ Screen: Perk · Resolution: Landscape · Autoplay`.
  A checkbox that is off and an empty text are left out. Its tooltip adds the command as it ran.
- **The pill's tooltip** adds the values the next run opens with, and *⌥-click to run without asking*. The pill
  itself does not change. It is a fixed 196 pt, and the summary would not fit.
- `Run.command` is the filled-in command, so *Fix with Claude* and `read_run_output` quote what actually ran.

### Agents
- **`run(name, options?)`**: `options` is an object of option id → value. A choice accepts its value or its label
  (any case). A boolean accepts true/false (or `"on"`, `"yes"`, `"1"` and their opposites), a text accepts any
  string, and a multi-choice accepts an array. Anything left out uses the user's last values. An unknown id, or a
  value a choice doesn't have, is an error that lists what is allowed.
- **`list_run_configurations`** lists each option under its configuration: id, label, what it accepts (each choice's
  label and the text it inserts), and the value a run would use now.

### Trust
- **The fingerprint covers the template and the option definitions**: each option's id, type, choice values and
  checkbox texts, in id order. Labels and defaults run nothing, so they are left out. A configuration without options
  hashes exactly as before, so every trust recorded under ADR-122 still holds.
- **Why that is enough**: a choice can only insert text the user trusted when they ran or saved the configuration. A
  text value is quoted data and cannot add shell code. A run.json edit that adds a choice changes the fingerprint, so
  `run` refuses it until the user runs it once.

### The editor
- **An Options section** under Environment. Each option is a card with:
  - its name (the placeholder), label and type;
  - a `{}` button that appends `{{name}}` to the command, and a remove button;
  - by type: a choices table (Label, Inserts, Default; a choice's Default column acts as a radio), *When on* and
    *When off* fields with *On by default*, or a default text.
- *Add Option* offers the four types.
- **Save is blocked by** an invalid or duplicate name, a choice list with no entries, or two choices that insert the
  same text. **Warnings that don't block**: a placeholder with no option, and an option the command never uses.
- **Duplicate** ([[ADR-175 A Run Configuration Can Be Duplicated]]) copies the options.

## Consequences
- **ClinicCore**:
  - `Run/RunOptions.swift`: `RunOption`, `RunOptionValue`, and `RunOptions` (validation, defaults, `resolve`,
    `environment`, `placeholders`, `summary`, shell quoting).
  - `RunConfiguration.options` and `hasOptions`.
  - `RunTrust` folds the options in.
  - `ClinicState.runOptionsByProject`.
  - The `run` tool's schema takes `options`.
  - *Set Up with Claude…*'s prompt documents options and says to prefer one configuration with options over
    near-duplicates.
  - `RunOptionsTests` covers decoding and round-tripping, defaults and fallbacks, POSIX and fish quoting, the
    environment, placeholders, agent values, the summary, the trust rule, and state.
- **App target**:
  - `RunOptionsSheet` and the `.options` sheet mode.
  - `TabStore.run(_:in:ask:)` and `run(_:in:options:)`.
  - `Run.optionValues` and `resolvedCommand`; `RunStore.rememberedOptions` and `rememberOptions`.
  - The pane-header chip, the pill tooltip, *Run with Last Options*, the editor's Options section, and the MCP option
    handling.
- **Smoke keys** (ADR-038):
  - `-ClinicRunSheetOnLaunch options` opens the selected configuration's sheet.
  - `-ClinicRunOptionsOnLaunch 'screen=Perk;autoplay=true;extras=--fps|--god'` fills the sheet and presses Run. It
    isn't JSON because the argument domain reads a value that starts with `{` as a property list and drops it.
- **Verified** in Clinic Dev with `SHELL` set to fish, on a throwaway project whose run.json uses every type:
  - the sheet rendered and its preview used fish quoting;
  - the run received `--resolution` and `1280x800` as two arguments, no argument for empty options, and
    `--seed=it's \ 42` as one argument;
  - the `CLINIC_OPTION_*` variables were set;
  - the values were remembered in `state.json` with labels mapped to values, and the pane header showed the chip.
- **Not verified on screen**: ⌥-click (synthetic events can't be posted from the host Clinic, see the 2026-11-29 log
  entry), the editor's Options section, a compound's grouped sheet, and the MCP `options` argument from a live
  session. All four are covered by the build, plus unit tests where they apply.
- **Deferred**:
  - number and file-path option types;
  - options shown in ⌘K;
  - per-checkout values;
  - converting a group of near-duplicate configurations into one with options in the editor.
