# nixpkgs lags the Homebrew cask that ash and spectre run. Nothing ties the two: on a cask upgrade,
# copy version and the x86_64_linux url and sha256 from
# https://formulae.brew.sh/api/cask/antigravity-cli.json.
final: prev: {
  antigravity-cli = final.master.antigravity-cli.overrideAttrs (old: {
    version = "1.6.7";
    src = final.fetchurl {
      url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.7-6098544143237120/linux-x64/cli_linux_x64.tar.gz";
      sha256 = "5b977614001ccb9463753b89073c78ad2a38cb1f28f411512f9f1764e8d7f597";
    };
    # As the cask's own launcher does. A binary wrapper, as quartermaster warns of a script, and
    # from the same nixpkgs: autoPatchelf gives it master's glibc.
    nativeBuildInputs = old.nativeBuildInputs ++ [ final.master.makeBinaryWrapper ];
    postInstall = ''
      wrapProgram $out/bin/agy --set AGY_CLI_DISABLE_AUTO_UPDATE true
    '';
    meta = old.meta // {
      platforms = [ "x86_64-linux" ];
    };
  });
}
