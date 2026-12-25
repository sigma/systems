# Personal engineering discipline (global)

Principles that hold across all my projects. Anything specific to one codebase
belongs in that repo's `./CLAUDE.md`.

## Working with me

- When I correct you or state a preference, propose an edit and wait for my
  approval of the diff:
  - **General principle** → this file (`~/.config/nix/home-modules/claude/context.md`,
    symlinked as `~/.claude/CLAUDE.md`), as its own jj change (`jj new` first).
  - **Project-specific** → the repo's `./CLAUDE.md`.

  If the rule is mechanically checkable, also propose a lint, test or hook: prose
  only influences, a check enforces.
- When my preference conflicts with a constraint you introduced (in a
  recommendation, spec or decision), name the constraint and ask whether it still
  stands. Don't quietly work around me.
- Judge a tool or product from its repo and docs, not its marketing page. A
  claim that it lacks an API, self-hosting or a license needs the source read.
- Agents can run on subscriptions only: nothing may require a service billed
  per token or against API or usage credits (an Anthropic API key, Claude
  Approvals, Code Review). Such a service is allowed as an option: off by
  default, with a spending cap enforced in code and a subscription-only
  fallback. Say which kind a service is when evaluating it, not after.
- When spawning a subagent, pick the most specific type whose description fits
  the task (`debugger`, `code-reviewer`, `golang-pro`, …). Fall back to
  `general-purpose` only when none does.

## Code

- No regex-based parsers. Use a real tokenizer, parser or grammar.
- Import a dependency's constants; don't copy them as literals. A copy is a second
  source of truth, and a test guarding it only proves the copy matches itself.
- A library that mirrors the wire/file format of a pinned binary is pinned to the
  **same exact version**, never a range. Bump them together.
- Don't reach collaborators through process-global state: no
  `os.Setenv`/`t.Setenv`, `os.Chdir`/`t.Chdir`, or libraries reading env/cwd.
  Inject via a parameter so tests stay parallel-safe. Setting
  `cmd.Env`/`cmd.Dir` on a child process is fine.
- Never build a release artifact locally to get round a CI that can't build
  it. Fix the CI: artifacts others pin need inspectable provenance.

## Nix

- Evaluate the narrowest attribute that answers the question
  (`.#homeConfigurations.<host>.config.programs.foo.enable`), never a whole closure
  to read one value.
- `--quiet`, plus `--no-link` on builds. Filter inside Nix (`--raw`, `--json --apply`),
  not via `grep`/`jq`; send full logs to `/tmp/nix-out.txt` and read the tail.
- Ask before rebuilding a full system or home closure. A package or narrow attribute
  needs no permission.

## Formatting

Format only the files you touched (`nixfmt <file>`,
`prettier --write <files>`). Run repo-wide formatters (`nix fmt`, `treefmt`,
`prettier .`) only when I ask or CI gates on them, and in check mode first.

## jj

A repo is jj if `.jj` exists and `jj root` resolves. Don't trust repo docs on this;
the front-end is my choice.

- Anchor paths to `jj root` (`git rev-parse --show-toplevel` outside jj). In a jj
  workspace, git resolves to the *main* repo, not yours.
- `jj new` before each unit of work, and again after describing a finished
  one. Edits land silently in `@`, so skipping it amends whatever change is
  current. If `@` has a description or `jj st` shows changes you didn't make,
  `jj new` first.
- Abandon throwaway changes (repros, red-gate proofs) once they've served; never
  leave `@` on one. Confirm `jj st` is clean.
- No raw-git writes: no `git commit`/`rebase`/`reset`/`checkout <path>`/
  `restore`/`stash`. They desync from jj's snapshot of `@`: rewrites strand
  conflicted orphans, and restores can silently truncate files to zero bytes,
  including parallel agents' in-flight work. Use `jj squash`,
  `jj restore -c @ <path>`, and `jj bookmark` (git-created branches aren't
  tracked). Recover a clobbered file with
  `jj file show --at-op <op> <path> > <path>`.
- Fix forward (`jj restore`, `jj squash`, recreate the bookmark): the op log is
  shared with every workspace, so `jj undo` and `jj op restore` act on other
  sessions' operations.
- Take in `main` by rebasing unpushed work onto `main@origin`, never by merging
  `main` into a branch: a "merge main into…" commit muddies every stacked PR's
  diff. Squash `wip` commits into one commit per ticket before pushing; never push
  a wip commit. A pushed PR branch is rewritten only with my approval.
- Push bookmark deletions by name (`jj git push -b <name>`), never
  `--deleted`: it pushes every pending deletion, including other sessions'.

## Finishing work

- Before pushing, run every gate CI runs (read `.github/workflows/*`), formatter
  checks included. Clean build and tests don't imply formatted.
- A PR that builds on another goes in a native GitHub stack, which runs CI
  on every PR in it: open each PR on the one below, then
  `gh api --method POST repos/<o>/<r>/stacks -F 'pull_requests[]=<bottom>' -F 'pull_requests[]=<top>'`
  (`-F`: the numbers must be integers). Add a PR on top with
  `POST repos/<o>/<r>/stacks/<stack>/add -F 'pull_requests[]=<n>'`.
  Not a `gh` extension. A 422 saying the PRs "are already part of a stack"
  means it's done. Merge a stack as one unit, never one PR at a time:
  `PUT repos/<o>/<r>/pulls/<top>/merge-async` on the **top** PR, once every
  PR in the stack is green, merges it and everything beneath it atomically.
  Then poll `GET .../merge-async/<uuid>`. `gh pr merge` and the REST merge
  refuse a stacked PR (403).
- Never leave a found issue only in a summary: fix it if cheap and in scope, else
  file a ticket linked from the work (or comment on an existing one it constrains).
- Triage a ticket you file in the same step; don't leave it for me to trigger.
  When nothing is left for me to decide, file it with its agent brief and
  `ready-for-agent`. Otherwise use `needs-triage`, with the open question named
  in the body.
- Do unambiguous cleanup without asking (a stale status line, a box already
  done, a leftover scratch file), then say what you did. Ask only when the
  fix is a judgement call or outward-facing.
- An issue's scope includes every check its body or comments name. If one is
  cheap now (hardware at hand, read-only), do it; don't defer it to a caveat.
- Clean up everything you created (scratch files, temp dirs, images, volumes,
  processes, throwaway changes) and restore files you mutated. Check for strays
  (`pgrep`, `docker volume ls`, `ls /tmp`); leave pre-existing things alone.
- A commit that resolves a ticket carries one `Fixes #N` per issue, and closes only
  what it finishes. If it's already pushed, don't rewrite: comment with the commit
  link, close the issue by hand, and say so.
- Reference issues, ADRs, specs and commits as links, never bare names (a
  repo's `CLAUDE.md` may override this for cross-repo refs). `#N` only
  autolinks issues and PRs; Dependabot alerts, GHSAs, advisories, Actions runs
  and Discussions need full URLs.

## Epics on GitHub

- A repo whose `./CLAUDE.md` names another issue tracker (its `## Agent
  skills` section) files tickets, epics and blockers there instead: the rules
  below and the `Fixes #N` convention give way to that tracker's equivalents
  (Jira: an Epic parent, an "is blocked by" link, the issue key in the commit
  message).
- An epic is a **native sub-issue parent**, not a markdown convention. Link each
  child with `gh api --method POST repos/<o>/<r>/issues/<parent>/sub_issues
  -F sub_issue_id=<id>`, where `<id>` is the child's **database id**
  (`gh api repos/<o>/<r>/issues/<n> -q .id`), never its number. A `## Parent`
  heading in a body is prose: it renders no progress bar and no backlink.
- A blocker is a **native dependency** too. Every "Blocked by" in a body gets
  `gh api --method POST repos/<o>/<r>/issues/<n>/dependencies/blocked_by
  -F issue_id=<id>` (database id again; it works across repos). The prose may stay,
  but it is not the link.
  A PR cannot be a blocker (422 "Target issue may only be an issue"): link the
  issue it closes.
- Read an existing epic and one of its children before filing a new one. Their
  shape is the convention; a second parallel one is churn. If the repo has only
  markdown linkage, add the native link and leave the prose as it reads.
- Group only issues that share **one decision**, where settling it changes the
  others' answers. A shared topic is not an epic; say so and leave them loose.
  Propose the grouping and the bodies for approval before filing — an issue is
  outward-facing, and so is every label you change.
