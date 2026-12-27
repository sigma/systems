# make sure our home-manager applications are dockable
{
  config,
  pkgs,
  lib,
  machine,
  ...
}:
{
  config = lib.mkIf machine.features.mac {
    home.activation = {
      copyApplications =
        let
          apps = pkgs.buildEnv {
            name = "home-manager-applications";
            paths = config.home.packages;
            pathsToLink = [
              "/Applications"
            ];
          };
        in
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          baseDir="$HOME/Applications/Local"
          if [ -d "$baseDir" ]; then
            # A run interrupted before the chmod below leaves read-only directories, which rm can't empty.
            chmod -R u+w "$baseDir"
            rm -rf "$baseDir"
          fi
          mkdir -p "$baseDir"
          for appFile in ${apps}/Applications/*; do
            target="$baseDir/$(basename "$appFile")"
            $DRY_RUN_CMD cp ''${VERBOSE_ARG:+-v} -fHRL "$appFile" "$baseDir"
            $DRY_RUN_CMD chmod ''${VERBOSE_ARG:+-v} -R +w "$target"
          done
        '';
    };
  };
}
