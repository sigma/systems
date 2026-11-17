# Work scopes helper
#
# Generates git conditional includes, jujutsu scoped configs, and
# open-url browser profile routing for GitHub organizations. A scope with its
# own GitHub identity (`sshKey`) also gets an SSH host alias the orgs' remotes
# are rewritten to, and signs with that key.
#
# This is a plain function rather than a NixOS module because home-manager
# modules inside nix-darwin cannot provide new capabilities through either
# custom options or _module.args without hitting infinite recursion
# (_module.freeformType cycle).
{ lib, user }:
with lib;
{
  mkWorkScopes =
    {
      name,
      emailSuffix,
      githubOrgs,
      browserProfile ? null,
      extraJjSettings ? { },
      # Public key (authorized_keys form) of a distinct GitHub identity, held
      # by the ssh-agent. null: the scope uses the host's default key.
      sshKey ? null,
      githubUser ? null,
    }:
    let
      email = builtins.head (builtins.filter (e: hasSuffix emailSuffix e) user.allEmails);
      sshHost = "github-${name}";
    in
    mkMerge [
      {
        # `mkAfter` is load-bearing: git resolves includes in file order and the
        # last value wins, so these conditional overrides must be emitted *after*
        # the unconditional `id` include that sets the personal `user.email`.
        # At default merge order they land before it and are silently shadowed.
        programs.git.includes =
          let
            workOrg = org: {
              condition = "hasconfig:remote.*.url:git@github.com:${org}/**";
              contents = {
                user.email = "${email}";
                commit.gpgsign = true;
              }
              // optionalAttrs (sshKey != null) { user.signingKey = "key::${sshKey}"; }
              // optionalAttrs (githubUser != null) { github.user = githubUser; };
              contentSuffix = org;
            };
          in
          mkAfter (map workOrg githubOrgs);

        programs.jujutsu.scopes.${name} = {
          repositories = map (org: "~/src/github.com/${org}") githubOrgs;
          settings = {
            user.email = email;
          }
          // optionalAttrs (sshKey != null) { signing.key = sshKey; }
          // extraJjSettings;
        };
      }

      (mkIf (sshKey != null) {
        # GitHub picks the account from the key that authenticates, so the
        # orgs' remotes go through an alias offering only this scope's key.
        # insteadOf applies at clone time and to jj's git subprocess; the
        # stored remote URL keeps its github.com form, so the includes above
        # still match.
        programs.git.includes = [
          {
            contents.url = listToAttrs (
              map (org: {
                name = "git@${sshHost}:${org}/";
                value.insteadOf = [
                  "git@github.com:${org}/"
                  "ssh://git@github.com/${org}/"
                  "https://github.com/${org}/"
                ];
              }) githubOrgs
            );
            contentSuffix = sshHost;
          }
        ];

        programs.ssh.settings.${sshHost} = {
          HostName = "github.com";
          User = "git";
          # ssh matches the .pub against the agent's identities.
          IdentityFile = "${builtins.toFile "${sshHost}.pub" sshKey}";
          IdentitiesOnly = true;
          # %C hashes the real host, so the default ctrl-%C path would reuse
          # a github.com master authenticated as the other account.
          ControlPath = "~/.ssh/ctrl-${sshHost}-%C";
        };

        programs.commitSigning.extraKeys = [ sshKey ];
      })

      (mkIf (browserProfile != null) {
        programs.open-url.urlProfiles = builtins.listToAttrs (
          map (org: {
            name = "https://github.com/${org}";
            value = browserProfile;
          }) githubOrgs
        );
      })
    ];
}
