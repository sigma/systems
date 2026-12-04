# Proposal: OmniWM as a parallel window manager to AeroSpace

Status: steps 1–3 done; `ash` runs OmniWM. Since v0.9.0 the config is Luau
(see [Luau config since v0.9.0](#luau-config-since-v090)).

## Goal

Add [OmniWM](https://github.com/OmniNull/OmniWM) (v0.8.0, GPL-2.0-only) as a
second window manager next to AeroSpace. Keep:

- the Hyper prefix: `Ctrl+Alt+Cmd` (kanata `hyperFromLctl`), and
  `Ctrl+Alt+Cmd+Shift` (kanata `rOptHyper`) for the "move" variants;
- the same workspaces: `1`–`8`, plus lettered `B C E M N T`, and `W`/`P`
  from the work policies;
- the same app-to-workspace rules and shortcuts.

AeroSpace stays the default. A host opts into OmniWM by choosing a backend.

## Facts that shape the design

Sources: [install](https://omniwm.app/guides/install/),
[configuration](https://omniwm.app/config/configuration/),
[settings reference](https://omniwm.app/config/settings-reference/),
[shortcuts](https://omniwm.app/guides/keyboard-shortcuts/),
[app rules](https://omniwm.app/features/app-rules/),
[multi-monitor](https://omniwm.app/guides/multi-monitor/),
[known limitations](https://omniwm.app/help/known-limitations/).

1. **The two cannot run at the same time.** OmniWM detects AeroSpace at launch
   and refuses to manage windows. "Parallel" means both are installed, but
   only one runs.
2. **Install:** Homebrew cask `omniwm` (official, no tap). It ships
   `omniwmctl` too. nixpkgs `omniwm` and the home-manager `programs.omniwm`
   module exist only on unstable. Neither is in our pinned inputs (checked on
   `ash` and `spectre`). The cask also matches our rule for TCC-gated tools:
   OmniWM needs Accessibility and Input Monitoring, and a stable app path
   keeps those grants.
3. **Requirements:** macOS 26+ on Apple Silicon. Both darwin hosts are
   `aarch64-darwin`. SIP stays on. "Displays have separate Spaces" must be ON.
4. **Config:** `~/.config/omniwm/settings.toml`, `schemaVersion = 5`. It
   reloads live. The schema is strict: one missing required key rejects the
   whole file. A file in the Nix store is read-only, so GUI edits cannot be
   saved. That is acceptable, because Nix owns the config.
5. **Start at Login** is managed by macOS and is not in `settings.toml`.
6. **Borders** are built in (`[borders]`), so JankyBorders is not needed.

## Mapping

### Hotkeys

The binding syntax is `Control+Option+Command+<key>`. We spell the chord out
in full. We do not use OmniWM's `hyperKeyModifiers` or `systemHyperTrigger`,
because kanata already produces Hyper.

| AeroSpace (today) | OmniWM action | Chord |
|---|---|---|
| `workspace X` / `summon-workspace N` | switch to workspace X | Hyper+`<first letter>` |
| `move-node-to-workspace X` | move focused window to workspace X | Hyper+Shift+`<first letter>` |
| `focus <dir>` | Focus Left/Right/Up/Down | Hyper+arrows |
| `move <dir>` | Move Left/Right/Up/Down | Hyper+Shift+arrows |
| `workspace-back-and-forth` | Last Active Workspace | Hyper+Tab |
| `move-workspace-to-monitor next` | Move Workspace to Monitor (Right) | Hyper+Shift+Tab |
| `fullscreen` | Toggle OmniWM Fullscreen | Hyper+Shift+Enter |
| `layout tiles …` / `layout accordion …` | Toggle Workspace Layout (Niri/Dwindle) | Hyper+`/` |
| service `f` (float toggle) | Toggle Focused Window Floating | Hyper+Shift+F (*) |
| service `r` (flatten) | Balance Sizes | Hyper+Shift+`;` (*) |
| resize mode `-`/`=` | `resizeContainerPrimarySpan.shrink/.grow` | Hyper+`-` / Hyper+`=` (*) |
| Hyper+Enter: new WezTerm | Launcher entry, if it can take a hotkey | Hyper+Enter |

(*) These chords change. OmniWM has no named binding modes like
`service`/`arrange`/`resize`. It has only Pause, Prefix and Window modes.
The proposal flattens the modes into direct Hyper chords. The arrange mode
(`join-with`) has no counterpart in OmniWM, so it is dropped.

### Workspaces

`[[workspaces]]` takes `id` (a UUID), `name`, `monitorAssignment` and
`layoutType`. The renderer derives each UUID from the workspace name
(`builtins.hashString`, formatted as a UUID), so ids stay stable across
rebuilds. Hotkeys are generated per workspace as today: first letter for
switch, plus Shift for move.

### Monitors

AeroSpace takes a priority list of patterns per symbolic monitor, for example
`chat = [ "Thunderbolt Display" "ASUS MB16AC" "built-in" "secondary" "main" ]`.
OmniWM takes one `monitorAssignment.type` per workspace: `main`, `secondary`,
`tertiary`, or `specificDisplay` with an `output.name`. It also takes a global
`[[monitors.ranking]]` that decides which display counts as main, secondary
or tertiary.

Mapping: each symbolic monitor (`browser`, `chat`, `editor`, …) resolves to a
role (`main` or `secondary`). The laptop pattern lists become one
`monitors.ranking` list: Dell, then LG / Thunderbolt / ZenScreen, then
built-in. The vertical LG "editor if present" rule has no clean equivalent.
See open question 3.

### Window rules

| AeroSpace rule field | OmniWM `[[appRules]]` |
|---|---|
| `appId` | `bundleId` (required) |
| `windowTitleRegexSubstring` | `titleRegex` |
| `appNameRegexSubstring` | `appNameSubstring` (a substring, not a regex) |
| `layout = "tiling"/"floating"` | `layout = "tile"/"float"` |
| `workspace` | `assignToWorkspace` |

OmniWM requires `bundleId` on every rule. Three rules today match by name
only, so each needs a bundle id:

- `wezterm-gui`: already covered by the `com.github.wez.wezterm` rule. Drop it.
- `Cursor`: use its bundle id (`com.todesktop.230313mzl4w4u92`; verify it
  with `osascript -e 'id of app "Cursor"'`).
- `^Google Chat$`: a Chrome web app with an opaque per-install bundle id.
  Read the id on each host, or leave this rule out of OmniWM.

Precedence also differs. In OmniWM the most specific rule wins. In AeroSpace
the first matching rule wins, and the `mkBefore` ordering in `arbora.nix` and
`firefly.nix` relies on that. The Chrome profile rules (title regex) are more
specific than the catch-all Chrome rule, so they still win.

### Layout

AeroSpace `tiles` maps to Dwindle (BSP), and `accordion` maps loosely to Niri
(scrolling). Set `defaultLayoutType = "dwindle"` for parity. Try Niri per
workspace (`layoutType`) later.

## Nix structure

The workspace and rule data is not AeroSpace-specific, but today it lives
under `programs.aerospace.*` and five policy files write to it. Proposal:

1. Add a neutral option set, `programs.windowManager`:
   - `backend = enum [ "aerospace" "omniwm" ]`, default `"aerospace"`;
   - `monitors`, `workspaces`, `windowRules`, moved unchanged from
     `programs.aerospace`.
2. `programs.aerospace` reads the neutral data. Its `enable` and
   `autostart` follow `backend == "aerospace"`.
3. New `darwin-modules/apps/omniwm.nix` with
   `darwin-modules/apps/omniwm/config.nix`. It installs the cask and renders
   `settings.toml` from the same data. When `backend == "omniwm"`, it adds a
   launchd user agent (`open -a OmniWM`), because the login item is not in
   the file.
4. Point `music.nix`, `arbora.nix`, `firefly.nix`, `work.nix` and `laptop.nix`
   at `programs.windowManager.*`.
5. Install both casks on every mac, so switching needs no rebuild: quit one
   app, then launch the other. `backend` only decides which one autostarts,
   and whether JankyBorders runs.

### Rendering settings.toml with a strict schema (v0.8, superseded)

Up to v0.8 one missing key rejected the whole file, so a GUI-written
`base.toml` was checked in and our keys merged on top. v0.9.0 replaced this;
see below.

### Luau config since v0.9.0

OmniWM 0.9.0 reads `~/.config/omniwm/settings.luau` (one returned table) and
an optional `init.luau` (code: rules, key modes, commands, events). Omitted
settings keep their defaults, so no base file is needed. Unknown keys or
retired hotkey ids still reject the whole file, and a list we supply (such as
`appRules`) replaces the default list.

Nix renders both files with `lib.generators.toLua`:

- `settings.luau`: `general.defaultLayoutType`, Niri presets, bar switches,
  `workspaces` and `hotkeys`.
- `init.luau`: one `omniwm.rule { … }` per window rule, so the 13 default
  minimum-size `appRules` stay in effect without copying them.

Settings changed in the GUI do not persist: both files are read-only
store symlinks. Copy a change you want to keep into the Nix source.

### Migration path

1. Land the neutral-option refactor alone. The AeroSpace config must stay
   byte-identical: diff `.aerospace.toml` before and after.
2. Add the OmniWM module behind `backend`. Both apps are installed, and
   AeroSpace stays the default.
3. Flip `backend = "omniwm"` on one host (`ash`) for a trial period.
4. Decide: keep both, or remove AeroSpace and the neutral layer's second
   renderer.

Later: when the pinned home-manager gains `programs.omniwm`, consider
switching to it. Keep the cask unless the TCC grants survive Nix store path
changes.

## Findings from the OmniWM v0.8.0 source

These settle the first-launch questions the draft listed.

1. **Workspace names must be positive integers.** Letters go in
   `displayName`. `switchWorkspace.N` and `moveToWorkspace.N` target the
   workspace named N+1. The renderer keeps `1`–`8` and numbers the lettered
   workspaces after them. Hotkeys still use the first letter.
2. **Any action missing from `[[hotkeys]]` is unassigned.** OmniWM's own
   defaults (Option+1…) never apply, so `base.toml`'s hotkeys don't matter.
3. **No summon.** Every workspace has a home display. OmniWM drops
   AeroSpace's `1`–`8` for three pinned workspaces: `1` on main, `2` on
   secondary, `3` on tertiary. Default layout is Niri.
4. **No display fallback chain.** A missing display falls back to the
   nearest one. Pattern lists therefore collapse to `main` (first entry is
   `main`) or `secondary` (anything else).
5. **Hyper+Enter** binds `openApp.com.github.wez.wezterm`. That opens or
   focuses WezTerm; it does not spawn a new process.
6. **Rules without `appId`** (`wezterm-gui`, `Cursor`, `^Google Chat$`) are
   skipped for OmniWM.

## Remaining steps

Steps 1–3 (install, grant permissions, `backend = "omniwm"` on `ash`) are
done. "Displays have separate Spaces" is ON on `ash` (`spans-displays` unset).

1. Check "Displays have separate Spaces": OmniWM needs it ON. If AeroSpace
   misbehaves with it ON, switching backends also means flipping it.
