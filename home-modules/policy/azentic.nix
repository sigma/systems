# Azentic requires a separate GitHub identity (azentic-yann) and a separate
# Claude subscription. Both follow the checkout location: repos under
# ~/src/github.com/azenticdev get the azentic Claude config dir and gh config
# through direnv; `claude-azentic` does the same from anywhere.
{
  config,
  lib,
  user,
  machine,
  ...
}:
with lib;
let
  inherit (import ./lib.nix { inherit lib user; }) mkWorkScopes;
  home = config.home.homeDirectory;
  root = "${home}/src/github.com/azenticdev";
  claudeDir = "${home}/.claude-azentic";
  ghDir = "${home}/.config/gh-azentic";
  # Secretive key "azentic" on ash.
  sshKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBCQ3lz7+daeCGaKnlK26MtCPG/3iRMb/vpMcw1CMZbPIcSRx6uNcThFlZ2Fq7kAJuwkC8OKMRekMdA1bd4mjjvI= yann@azentic.com";
in
{
  config = mkIf machine.features.azentic (mkMerge [
    (mkWorkScopes {
      name = "azentic";
      emailSuffix = "@azentic.com";
      githubOrgs = [
        "azenticdev"
      ];
      inherit sshKey;
      githubUser = "azentic-yann";
    })

    {
      # The agent holds both identities and offers the azentic key first, which
      # would log plain github.com in as azentic-yann. Pin it to the host key.
      programs.ssh.settings."github.com" = {
        IdentityFile = "${builtins.toFile "github.com.pub" machine.signingKey}";
        IdentitiesOnly = true;
      };

      # direnv loads only the nearest .envrc, so a repo with its own (use flake)
      # would hide the root one. The stdlib runs before every .envrc: chain
      # those below the root to it first. `?*` skips the root .envrc itself.
      programs.direnv.stdlib = ''
        case "$PWD/" in
          "${root}/"?*) source_env "${root}/.envrc" ;;
        esac
      '';
      programs.direnv.config.whitelist.exact = [ "${root}/.envrc" ];

      # azenticdev's work in quartermaster: the azentic subscription under the azentic-yann
      # GitHub login.
      programs.quartermaster.claudeAccounts = [ "azentic" ];
      programs.quartermaster.worklog.settings = {
        profile.work.projects = [ "azenticdev/*" ];
        identity.azentic = {
          gh_config_dir = ghDir;
          name = user.name;
          email = lib.findFirst (lib.hasSuffix "@azentic.com") null user.allEmails;
          signing_key = "${builtins.toFile "azentic.pub" sshKey}";
        };
        projects."azenticdev/*" = {
          accounts = [ "azentic" ];
          identity = "azentic";
        };
        # Tickets are on Jira, one Jira project per repo. The API token is stored in this mac's
        # Keychain by hand.
        jira.azentic = {
          email = lib.findFirst (lib.hasSuffix "@azentic.com") null user.allEmails;
          api_token_command = [
            "security"
            "find-generic-password"
            "-s"
            "quartermaster-jira-azentic"
            "-w"
          ];
        };
        projects."azenticdev/azentic-sdlc".jira.project = "azentic/PE";
        projects."azenticdev/azentic-evals".jira.project = "azentic/EVAL";
      };

      programs.agents.claude-code.endpoints.azentic = {
        description = "Claude Code on the azentic subscription";
        env = {
          CLAUDE_CONFIG_DIR = claudeDir;
          GH_CONFIG_DIR = ghDir;
        };
        # Jira/Confluence are azentic-only, so the server lives here rather
        # than in the shared mcpServers. OAuth via /mcp, no secret in nix.
        # `=` form: --mcp-config is variadic and would swallow the user's args.
        args = [
          "--mcp-config=${
            builtins.toFile "azentic-mcp.json" (
              builtins.toJSON {
                mcpServers.atlassian = {
                  type = "http";
                  url = "https://mcp.atlassian.com/v2/mcp";
                };
              }
            )
          }"
        ];
      };

      # A config dir is also a login: share everything but the credentials,
      # history and sessions with the default one.
      home.file =
        genAttrs' [ "settings.json" "CLAUDE.md" "skills" "agents" "plugins" ] (
          f:
          nameValuePair ".claude-azentic/${f}" {
            source = config.lib.file.mkOutOfStoreSymlink "${home}/.claude/${f}";
          }
        )
        // {
          "src/github.com/azenticdev/.envrc".text = ''
            # Managed by home-modules/policy/azentic.nix. Nested .envrc files
            # source this first (direnv stdlib).
            export CLAUDE_CONFIG_DIR="${claudeDir}"
            export GH_CONFIG_DIR="${ghDir}"
            dotenv_if_exists "${root}/.env"
          '';
        };
    }
  ]);
}
