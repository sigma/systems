# Renders the window-manager-neutral data (programs.windowManager) into
# OmniWM's settings.luau (`settings`) and init.luau `omniwm.rule` calls
# (`rules`). See ../omniwm.nix.
#
# Schema facts below were read from OmniWM v0.8.0 sources:
# - workspace `name` must be a positive integer; letters go in `displayName`.
# - `switchWorkspace.N` / `moveToWorkspace.N` target workspace name N+1.
# - every action missing from `hotkeys` is unassigned, so OmniWM's own
#   defaults (Option+1…) never apply.
# - rules require `bundleId`.
{
  lib,
  workspaces,
  windowRules,
  pinnedDisplays ? { },
}:
let
  hyper = "Control+Option+Command";
  hyperShift = "${hyper}+Shift";

  isNumeric = name: builtins.match "[1-9][0-9]*" name != null;

  # OmniWM replaces the declared numbered workspaces (AeroSpace's summonable
  # 1-8) with one per display, pinned in display-role order.
  roles = [
    "main"
    "secondary"
    "tertiary"
  ];
  pinned = lib.imap1 (
    i: role:
    let
      name = toString i;
    in
    {
      inherit name;
      display = role;
      output = pinnedDisplays.${name} or null;
    }
  ) roles;
  lettered = builtins.filter (ws: !isNumeric ws.name) workspaces;
  owned = pinned ++ lettered;

  # Workspace name (as declared) -> OmniWM numeric id.
  numberOf = lib.listToAttrs (
    map (ws: lib.nameValuePair ws.name (lib.toInt ws.name)) pinned
    ++ lib.imap0 (i: ws: lib.nameValuePair ws.name (builtins.length pinned + 1 + i)) lettered
  );

  # Stable UUID per workspace, so rebuilds don't churn OmniWM's state.
  uuidOf =
    name:
    let
      h = builtins.hashString "md5" "omniwm-workspace-${name}";
      s = start: len: builtins.substring start len h;
    in
    # Upper case, as OmniWM writes them back.
    lib.toUpper "${s 0 8}-${s 8 4}-${s 12 4}-${s 16 4}-${s 20 12}";

  # shortcut: OmniWM takes one display role per workspace, with no fallback
  # chain, so AeroSpace pattern lists collapse to their first role, or to
  # secondary for a named display. Use `specificDisplay` +
  # `[[monitors.ranking]]` if a host needs more.
  monitorAssignment =
    display:
    let
      first = if builtins.isList display then builtins.head display else display;
    in
    {
      type =
        if display == null then
          "main"
        else if builtins.elem first roles then
          first
        else
          "secondary";
    };

  renderWorkspace =
    ws:
    {
      id = uuidOf ws.name;
      name = toString numberOf.${ws.name};
      monitorAssignment =
        if ws.output or null != null then
          {
            type = "specificDisplay";
            inherit (ws) output;
          }
        else
          monitorAssignment ws.display;
      layoutType = "default";
    }
    // lib.optionalAttrs (!isNumeric ws.name) { displayName = ws.name; };

  layoutOf = {
    tiling = "tile";
    floating = "float";
  };

  renderRule =
    rule:
    {
      bundleId = rule.appId;
    }
    // lib.optionalAttrs (rule.windowTitleRegexSubstring != null) {
      titleRegex = rule.windowTitleRegexSubstring;
    }
    // lib.optionalAttrs (rule.layout != null) { layout = layoutOf.${rule.layout}; }
    // lib.optionalAttrs (rule.workspace != null && numberOf ? ${rule.workspace}) {
      assignToWorkspace = toString numberOf.${rule.workspace};
    };

  bind = id: binding: { inherit id binding; };

  keyOf = ws: lib.toUpper (builtins.substring 0 1 ws.name);

  workspaceHotkeys = lib.concatMap (ws: [
    (bind "switchWorkspace.${toString (numberOf.${ws.name} - 1)}" "${hyper}+${keyOf ws}")
    (bind "moveToWorkspace.${toString (numberOf.${ws.name} - 1)}" "${hyperShift}+${keyOf ws}")
  ]) owned;

  directions = [
    "left"
    "down"
    "up"
    "right"
  ];
  arrow = dir: "${lib.toUpper (builtins.substring 0 1 dir)}${builtins.substring 1 10 dir} Arrow";
in
{
  # Name-only AeroSpace rules (no appId) have no OmniWM equivalent, and
  # OmniWM rejects the whole init.luau over one bundle ID outside its format
  # (IPCRuleValidator.bundleIdError, v0.9.0), e.g. NI's "…Maschine 2".
  rules = map renderRule (
    builtins.filter (
      rule: rule.appId != null && builtins.match "[a-zA-Z0-9]+([.-][a-zA-Z0-9]+)*" rule.appId != null
    ) windowRules
  );

  settings.general.defaultLayoutType = "niri";

  # Width presets for cycleSize* (Hyper+R); 1.0 fills the display.
  settings.niri.containerPrimarySpanPresets = [
    (1.0 / 3)
    0.5
    (2.0 / 3)
    1.0
  ];

  # Keep the plain macOS menu bar: no workspace bar (it can force menu-bar
  # auto-hide) and no menu-bar icon concealment.
  settings.hiddenBar.enabled = false;
  settings.workspaceBar.enabled = false;

  settings.workspaces = map renderWorkspace owned;

  # Percent of the display's visible frame; OmniWM defaults to 50 x 50, centered.
  settings.quakeTerminal = {
    enabled = true;
    widthPercent = 80;
    heightPercent = 80;
  };

  settings.hotkeys =
    workspaceHotkeys
    ++ map (dir: bind "focus.${dir}" "${hyper}+${arrow dir}") directions
    ++ map (dir: bind "move.${dir}" "${hyperShift}+${arrow dir}") directions
    ++ [
      (bind "workspaceBackAndForth" "${hyper}+Tab")
      (bind "moveWorkspaceToMonitor.right" "${hyperShift}+Tab")
      (bind "toggleFullscreen" "${hyperShift}+Return")
      (bind "toggleWorkspaceLayout" "${hyper}+Slash")
      (bind "toggleFocusedWindowFloating" "${hyperShift}+F")
      (bind "balanceSizes" "${hyperShift}+Semicolon")
      (bind "resizeContainerPrimarySpan.shrink" "${hyper}+Minus")
      (bind "resizeContainerPrimarySpan.grow" "${hyper}+Equal")
      # Cycle column width through containerPrimarySpanPresets (1/3, 1/2, 2/3).
      (bind "cycleSizeForward" "${hyper}+R")
      (bind "cycleSizeBackward" "${hyperShift}+R")
      # shortcut: opens/focuses WezTerm rather than spawning a new process
      # like AeroSpace's exec-and-forget; add a launcher entry if that matters.
      (bind "openApp.com.github.wez.wezterm" "${hyper}+Return")
      # Replaces OmniWM's default Option+`, dropped with the default list.
      (bind "toggleQuakeTerminal" "${hyper}+Grave")
    ];
}
