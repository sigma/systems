# Renders the window-manager-neutral data (programs.windowManager) into the
# parts of OmniWM's settings.toml we own. The rest of the strict schema comes
# from base.toml (see ../omniwm.nix).
#
# Schema facts below were read from OmniWM v0.8.0 sources:
# - workspace `name` must be a positive integer; letters go in `displayName`.
# - `switchWorkspace.N` / `moveToWorkspace.N` target workspace name N+1.
# - every action missing from `hotkeys` is unassigned, so OmniWM's own
#   defaults (Option+1…) never apply.
# - `[[appRules]]` require `bundleId`.
{
  lib,
  workspaces,
  windowRules,
}:
let
  hyper = "Control+Option+Command";
  hyperShift = "${hyper}+Shift";

  isNumeric = name: builtins.match "[1-9][0-9]*" name != null;

  numericNames = map (ws: lib.toInt ws.name) (builtins.filter (ws: isNumeric ws.name) workspaces);
  firstFree = 1 + lib.foldl' lib.max 0 numericNames;
  lettered = builtins.filter (ws: !isNumeric ws.name) workspaces;

  # Workspace name (as declared) -> OmniWM numeric id.
  numberOf = lib.listToAttrs (
    map (ws: lib.nameValuePair ws.name (lib.toInt ws.name)) (
      builtins.filter (ws: isNumeric ws.name) workspaces
    )
    ++ lib.imap0 (i: ws: lib.nameValuePair ws.name (firstFree + i)) lettered
  );

  # Stable UUID per workspace, so rebuilds don't churn OmniWM's state.
  uuidOf =
    name:
    let
      h = builtins.hashString "md5" "omniwm-workspace-${name}";
      s = start: len: builtins.substring start len h;
    in
    "${s 0 8}-${s 8 4}-${s 12 4}-${s 16 4}-${s 20 12}";

  # shortcut: OmniWM takes one display role per workspace, with no fallback
  # chain, so AeroSpace pattern lists collapse to main/secondary. Use
  # `specificDisplay` + `[[monitors.ranking]]` if a host needs more.
  monitorAssignment =
    display:
    let
      first = if builtins.isList display then builtins.head display else display;
    in
    {
      type = if display == null || first == "main" then "main" else "secondary";
    };

  renderWorkspace =
    ws:
    {
      id = uuidOf ws.name;
      name = toString numberOf.${ws.name};
      monitorAssignment = monitorAssignment ws.display;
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
  ]) workspaces;

  directions = [
    "left"
    "down"
    "up"
    "right"
  ];
  arrow = dir: "${lib.toUpper (builtins.substring 0 1 dir)}${builtins.substring 1 10 dir} Arrow";
in
{
  general.defaultLayoutType = "dwindle"; # closest to AeroSpace `tiles`

  workspaces = map renderWorkspace workspaces;

  # Name-only AeroSpace rules (no appId) have no OmniWM equivalent.
  appRules = map renderRule (builtins.filter (rule: rule.appId != null) windowRules);

  hotkeys =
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
      # shortcut: opens/focuses WezTerm rather than spawning a new process
      # like AeroSpace's exec-and-forget; add a launcher entry if that matters.
      (bind "openApp.com.github.wez.wezterm" "${hyper}+Return")
    ];
}
