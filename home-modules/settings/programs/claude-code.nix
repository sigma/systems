# programs.claude-code.settings → ~/.claude/settings.json
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Statusline is assembled from composable segments (base model+context here,
  # SuperWhisper indicator from the voice feature) — see
  # home-modules/claude-statusline.nix, which owns the base segment and wires
  # programs.claude-code.settings.statusLine.

  # WorktreeCreate / WorktreeRemove hooks. Claude Code fires these when a
  # session or subagent asks for worktree isolation (`--worktree` or
  # `isolation: "worktree"`). In a jj repo we back the "worktree" with a jj
  # *workspace* (`jj workspace add/forget`) instead of a git worktree; in a
  # plain git repo we fall back to `git worktree add`. Both hooks detect jj via
  # `jj root` on the session cwd. See
  # docs/adr/0004-jj-workspaces-for-claude-code-worktrees.md.
  #
  # WorktreeCreate *replaces* the default behaviour and chooses where the
  # worktree lives: the payload carries only a `name` slug, so we create the
  # worktree *outside* the main repo's git tree (mirrored under
  # ~/.claude/worktrees) and
  # print that path as the last stdout line (non-zero exit or no path fails
  # creation). The location is load-bearing: a jj workspace has no own `.git`, so
  # nested under the repo `git rev-parse --show-toplevel` from inside it silently
  # resolves to the *main* repo and git-native tooling corrupts main. Outside the
  # tree, git fails loudly ("not a git repository") while `jj root` still points
  # at the workspace. Every diagnostic goes to stderr. Because the last path
  # component is the slug, WorktreeRemove recovers the name from
  # basename(worktree_path). See ADR 0004.

  # Skills to ask for at the start of every session. They are wanted, not
  # guaranteed: each one only ships if the plugin providing it is installed and
  # `programs.agentSkills.exclude` hasn't dropped it, so we intersect against
  # the resolved skill set rather than naming them blind. Asking for a skill
  # that isn't on disk would send the agent hunting for a tool it can't invoke.
  defaultSkills = [
    "ponytail"
    "caveman"
  ];
  availableSkills = lib.filter (s: config.programs.agentSkills.skills ? ${s}) defaultSkills;

  sessionSkillPrompt = "Invoke the ${lib.concatStringsSep " and " availableSkills} skill${
    lib.optionalString (lib.length availableSkills > 1) "s"
  } before doing anything else, and keep ${
    if lib.length availableSkills > 1 then "them" else "it"
  } in force for the rest of this session.";

  worktreeCreate = pkgs.writeShellApplication {
    name = "claude-worktree-create";
    runtimeInputs = [
      pkgs.jq
      pkgs.jujutsu
      pkgs.git
    ];
    text = ''
      input=$(cat)
      name=$(jq -r '.name // empty' <<<"$input")
      cwd=$(jq -r '.cwd // empty' <<<"$input")

      if [ -z "$name" ]; then
        echo "claude-worktree-create: missing name in payload" >&2
        exit 1
      fi

      # Resolve the repo root from the session cwd, regardless of which
      # subdirectory the session started in. A single `jj root` both detects jj
      # and yields the root (git otherwise).
      [ -n "$cwd" ] && cd "$cwd"

      if root=$(jj --ignore-working-copy root 2>/dev/null); then
        is_jj=1
      else
        is_jj=0
        root=$(git rev-parse --show-toplevel)
      fi

      # Place the worktree outside the git tree so a nested jj workspace can't
      # make git-native tooling silently escape to the main repo (see the header
      # comment and ADR 0004). We mirror the repo root's path as a subdir tree
      # under ~/.claude/worktrees so identically-slugged worktrees from different
      # repos never collide. An earlier version flattened the root into one
      # component by replacing "/" with "%", but "%" reads as a percent-escape to
      # some URL parsers that later see the path — so we keep real "/" separators
      # and just strip the leading $HOME (or the leading "/" for roots outside
      # it) to root the mirror under the cache dir.
      base="$HOME/.claude/worktrees"
      case "$root" in
        "$HOME"/*) rel="''${root#"$HOME"/}" ;;
        /*)        rel="''${root#/}" ;;
        *)         rel="$root" ;;
      esac
      dir="$base/$rel/$name"
      mkdir -p "$(dirname "$dir")"

      if [ "$is_jj" = 1 ]; then
        # jj repo → jj workspace. No -r: the new working copy shares the current
        # workspace's parent(s), matching git-worktree-at-HEAD semantics without
        # carrying uncommitted changes.
        jj workspace add --name "$name" "$dir" >&2
        # Give the workspace branch identity: a bookmark named after the slug at
        # the workspace @ (parity with the git fallback's `-b "$name"`). Unlike a
        # git worktree, a jj workspace shares the one commit graph, so without a
        # bookmark the agent's commits read as anonymous heads hanging off main
        # and WorktreeRemove has no handle to reconcile them. The bookmark rides
        # a subsequent `jj describe` in place (same commit), so typical work
        # stays on it. A pre-existing bookmark of that name is left untouched —
        # silently moving someone else's bookmark is worse than no bookmark.
        jj -R "$dir" bookmark create "$name" -r @ >&2 \
          || echo "claude-worktree-create: bookmark '$name' exists; workspace left unbookmarked" >&2
      else
        # Plain git repo → new branch at HEAD, detached on name collision.
        if ! git worktree add -b "$name" "$dir" HEAD >&2; then
          git worktree add --detach "$dir" HEAD >&2
        fi
      fi

      # Last stdout line must be exactly the worktree path.
      printf '%s\n' "$dir"
    '';
  };

  # PreToolUse guard on Bash: refuse jj commands that rewind the operation log
  # (`jj undo`/`redo`, `jj op restore`/`revert`) while the repo has more than
  # one workspace. The op log is shared by every workspace, so these act on
  # whatever operation came last, possibly another session's (a sub-agent's
  # `jj undo` once reverted a parallel session's push record). The command is
  # parsed with shfmt into a shell AST rather than pattern-matched, so `jj` in
  # a string or a heredoc doesn't trip it. Exit 2 blocks the call and feeds
  # stderr back to the agent; anything we can't parse is let through.
  jjOplogRewindFilter = pkgs.writeText "jj-oplog-rewind.jq" ''
    # A word's literal text, or null when it holds an expansion.
    def lit:
      [ .Parts[]
        | if .Type == "Lit" or .Type == "SglQuoted" then .Value
          elif .Type == "DblQuoted" and all(.Parts[]?; .Type == "Lit")
          then [ .Parts[]?.Value ] | join("")
          else null end ]
      | if any(. == null) then null else join("") end;

    # jj's positional arguments, skipping global options and their values.
    def positionals:
      reduce .[1:][] as $a ({ out: [], skip: false };
        if .skip then .skip = false
        elif ($a | IN("-R", "--repository", "--at-op", "--at-operation",
                      "--color", "--config", "--config-file")) then .skip = true
        elif ($a | startswith("-")) then .
        else .out += [ $a ] end)
      | .out;

    .. | objects | select(.Type == "CallExpr") | [ .Args[]? | lit ]
    | select(length > 0 and (.[0] // "" | split("/") | last) == "jj")
    | map(. // "") | positionals
    | select((.[0] | IN("undo", "redo"))
        or ((.[0] | IN("op", "operation")) and (.[1] | IN("restore", "revert"))))
    | "jj " + join(" ")
  '';

  jjOplogGuard = pkgs.writeShellApplication {
    name = "claude-jj-oplog-guard";
    runtimeInputs = [
      pkgs.jq
      pkgs.jujutsu
      pkgs.shfmt
    ];
    text = ''
      input=$(cat)
      cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
      cwd=$(jq -r '.cwd // empty' <<<"$input")

      hits=$(shfmt --to-json <<<"$cmd" 2>/dev/null | jq -r -f ${jjOplogRewindFilter}) || exit 0
      [ -n "$hits" ] || exit 0

      [ -n "$cwd" ] && cd "$cwd"
      workspaces=$(jj --ignore-working-copy workspace list -T 'name ++ "\n"' 2>/dev/null | wc -l) || exit 0
      if [ "$workspaces" -gt 1 ]; then
        {
          echo "Refused: $(head -n1 <<<"$hits")"
          echo "This repo has $workspaces jj workspaces sharing one operation log, so this would act on other sessions' operations."
          echo "Fix forward instead: jj restore, jj squash, or recreate the bookmark."
        } >&2
        exit 2
      fi
    '';
  };

  # WorktreeRemove performs the actual teardown. Claude Code only auto-removes
  # *its own* git worktrees; a hook-created worktree is left on disk unless this
  # hook removes it. The payload carries `worktree_path` (absolute) but no name,
  # so we recover the jj workspace name as its basename. In a jj repo:
  # `jj workspace forget` (idempotent) drops the workspace metadata, then we
  # reconcile the slug-named bookmark WorktreeCreate left behind — deleting it
  # when the work merged into trunk(), abandoning it when it's an empty leftover,
  # and keeping it (with a warning) when it's unmerged work — before deleting the
  # directory. Elsewhere we tear down any git worktree at that path and delete
  # it. Exit code is ignored by Claude Code either way.
  worktreeRemove = pkgs.writeShellApplication {
    name = "claude-worktree-remove";
    runtimeInputs = [
      pkgs.jq
      pkgs.jujutsu
      pkgs.git
    ];
    text = ''
      input=$(cat)
      worktree_path=$(jq -r '.worktree_path // empty' <<<"$input")
      cwd=$(jq -r '.cwd // empty' <<<"$input")

      if [ -z "$worktree_path" ]; then
        exit 0
      fi
      name=$(basename "$worktree_path")

      [ -n "$cwd" ] && cd "$cwd"

      if jj --ignore-working-copy root >/dev/null 2>&1; then
        # Drop the workspace metadata (and its own trailing empty @, if eligible).
        jj --ignore-working-copy workspace forget "$name" >&2 || true

        # Reconcile the workspace's branch — the bookmark WorktreeCreate set to
        # the slug. `jj workspace forget` never touches the commits a workspace
        # produced, so without this they accumulate as anonymous heads. Every
        # query is guarded: a missing bookmark makes the revset error out, and we
        # must read that as "nothing to reconcile", never as a failure. All work
        # is off the main working copy, hence --ignore-working-copy throughout.
        if [ -n "$(jj --ignore-working-copy log --no-graph -r "$name" -T change_id 2>/dev/null)" ]; then
          if [ -n "$(jj --ignore-working-copy log --no-graph -r "$name & ::trunk()" -T change_id 2>/dev/null)" ]; then
            # Fast-forward / rebase-merged: the commit is now trunk history, so
            # the bookmark is redundant. Drop the bookmark, keep the commit.
            jj --ignore-working-copy bookmark delete "$name" >&2 || true
          elif [ -z "$(jj --ignore-working-copy log --no-graph -r "$name & ~empty()" -T change_id 2>/dev/null)" ]; then
            # Divergent but empty (e.g. the change drained into a mega-merge):
            # safe to abandon, which also removes the bookmark.
            jj --ignore-working-copy abandon "$name" >&2 || true
          else
            # Divergent, non-empty: possibly unmerged work — refuse to drop it,
            # leaving the bookmark so it stays findable. Squash-merged work also
            # lands here; `bw sync` / `jj git fetch --prune` reconciles that.
            echo "claude-worktree-remove: '$name' has unmerged work; leaving it in place" >&2
          fi
        fi
        rm -rf "$worktree_path"
      else
        git -C "''${cwd:-.}" worktree remove --force "$worktree_path" >&2 2>&1 || true
        rm -rf "$worktree_path"
        git -C "''${cwd:-.}" worktree prune >&2 2>&1 || true
      fi
      exit 0
    '';
  };
in
{
  mcpServers.worklog = lib.mkIf config.programs.quartermaster.worklog.enable {
    command = lib.getExe config.programs.quartermaster.worklog.package;
    # The config by store path, not ~/.config: a session keeps the server it started with, and an
    # older worklog refuses a newer worklog.toml's keys (quartermaster#533). Pinned together, a
    # running session's server survives every later activation.
    args = [
      "serve"
      "--config"
      "${config.xdg.configFile."quartermaster/worklog.toml".source}"
    ];
  };

  # Same llm-toolchain as the code-review-graph skills (./agentSkills.nix), so
  # skills and server share one pin. No hooks, no crg-daemon, and never
  # `code-review-graph install`, which rewrites agent configs Nix owns.
  mcpServers.code-review-graph = {
    command = "${pkgs.toolbox.llm-toolchain}/bin/code-review-graph";
    args = [ "serve" ];
  };

  # Same llm-toolchain again (its ontology-engineering skill comes through
  # ./agentSkills.nix). Certified commands find the oo-* checkers on $PATH, and
  # hosts without the dev feature don't install the toolchain, so the wrapper
  # puts its bin/ on PATH wherever the server runs.
  mcpServers.open-ontologies = {
    command = lib.getExe (
      pkgs.writeShellApplication {
        name = "open-ontologies-mcp";
        runtimeInputs = [ pkgs.toolbox.llm-toolchain ];
        text = ''exec open-ontologies "$@"'';
      }
    );
    args = [ "serve" ];
  };

  # Whole plugins, loaded via the wrapper's --plugin-dir. EGM's skills read
  # agents/, resources/ and docs/ relative to the plugin root at runtime, so it
  # must not go through programs.agentSkills, which links skill leaves flat.
  plugins = [ pkgs.toolbox.elephant-goldfish-model ];

  # Gate on enable so hosts without claude-code don't emit a stray settings.json.
  settings = lib.mkIf config.programs.claude-code.enable {
    # Keep the CLI's bundled skills and workflows: /doctor prompt-audit needs
    # the bundled claude-api skill, and skillOverrides cannot re-enable a
    # single skill while disableBundledSkills is true.
    disableBundledSkills = false;

    # Driven from Nix, not claude.ai — turn off the remote-control channel,
    # claude.ai MCP connectors, and the Artifact tool that publishes session
    # output to claude.ai.
    disableRemoteControl = true;
    disableClaudeAiConnectors = true;
    disableArtifact = true;

    # Official LSP plugins for the languages we work in.
    enabledPlugins = {
      "gopls-lsp@claude-plugins-official" = true;
      "clangd-lsp@claude-plugins-official" = true;
      "pyright-lsp@claude-plugins-official" = true;
      "rust-analyzer-lsp@claude-plugins-official" = true;
    };

    # Don't append the "Co-Authored-By: Claude" trailer or the "🤖 Generated
    # with Claude Code" line to commit messages and PR descriptions.
    includeCoAuthoredBy = false;

    # Keep extended thinking on by default.
    alwaysThinkingEnabled = true;

    # The agent-agnostic environment (interactive-editor lockout, cat pagers)
    # from home-modules/agent-env.nix, which owns the map and the rationale for
    # each variable. Claude Code is the one agent here with a declarative env
    # seat, so it gets the map directly rather than only via the shell hook —
    # that keeps it in force for tool calls that never source a shell profile.
    env = config.programs.agentEnv.variables;

    # Default adaptive reasoning effort (low | medium | high | xhigh);
    # `max`/`ultracode` are session-only. Persisted across sessions.
    effortLevel = "medium";

    # Don't prompt when entering dangerous (bypass-permissions) mode.
    skipDangerousModePermissionPrompt = true;

    # Statusline (model + context, plus the SuperWhisper indicator on voice
    # Macs) is wired by home-modules/claude-statusline.nix from segments.

    # Back worktree isolation with jj workspaces in jj repos (git-worktree
    # fallback elsewhere). These events take no matcher. Create can block
    # (generous timeout guards against a cold FS, though jj workspace add is
    # sub-second); remove is fire-and-forget cleanup.
    hooks = {
      # Skills that should be in force for every session (`defaultSkills`
      # above). Injected as fresh context at session start rather than written
      # into CLAUDE.md, where the instruction would compete with every other
      # rule in the file. This is still a prompt, not a gate: a hook cannot
      # invoke the Skill tool, so it asks rather than enforces. No matcher —
      # fires on startup, resume, clear and compact alike, so the instruction
      # survives a context reset. Omitted entirely when none of the skills are
      # installed, so no empty hook reaches settings.json.
      SessionStart = lib.mkIf (availableSkills != [ ]) [
        {
          hooks = [
            {
              type = "command";
              command = "echo ${lib.escapeShellArg sessionSkillPrompt}";
            }
          ];
        }
      ];

      PreToolUse = [
        {
          matcher = "Bash";
          hooks = [
            {
              type = "command";
              command = lib.getExe jjOplogGuard;
            }
          ];
        }
      ];

      WorktreeCreate = [
        {
          hooks = [
            {
              type = "command";
              command = lib.getExe worktreeCreate;
              timeout = 120;
            }
          ];
        }
      ];
      WorktreeRemove = [
        {
          hooks = [
            {
              type = "command";
              command = lib.getExe worktreeRemove;
            }
          ];
        }
      ];
    };
  };
}
