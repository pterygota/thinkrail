{ pkgs, bun }:
let
  release = "https://github.com/blackboardsh/electrobun/releases/download/v${core.version}";
  runtimeLibraries = with pkgs; [
    webkitgtk_4_1
    gtk3
    libayatana-appindicator
    librsvg
    stdenv.cc.cc.lib
  ];
  hutch = pkgs.stdenvNoCC.mkDerivation {
    pname = "electrobun-hutch";
    version = "0.31.0";
    src = pkgs.fetchurl {
      url = "${release}/electrobun-hutch-linux-x64.tar.gz";
      hash = "sha256-wryQum7c7B7NBn6qgvU8kHFCpbLcnY+0V9b/dzXHfp4=";
    };
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    installPhase = ''
      mkdir -p $out
      cp -r . $out/
    '';
  };
  core = pkgs.stdenvNoCC.mkDerivation {
    pname = "electrobun-devkit";
    version = "2.0.8";
    src = pkgs.fetchurl {
      url = "${release}/electrobun-core-linux-x64.tar.gz";
      hash = "sha256-C8L5bJL3AY+2AVkxcwDVmGIIV9jyFGFjaBR8X7AQ8dU=";
    };
    unpackPhase = ''
      mkdir source
      tar -xzf $src -C source
      cd source
    '';
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = runtimeLibraries;
    dontAutoPatchelf = true;
    installPhase = ''
      mkdir -p $out
      cp -r . $out/
    '';
    postFixup = ''
      autoPatchelf -- $out/launcher $out/extractor $out/*.so
    '';
  };
in
assert
  (pkgs.lib.importJSON ../apps/desktop/package.json).devDependencies.electrobun == core.version;
{
  inherit hutch core runtimeLibraries;
  environment = {
    ELECTROBUN_HUTCH_BINARY = "${hutch}/bin/hutch";
    HUTCH_ELECTROBUN_DEVKIT_ROOT = "${core}";
    HUTCH_RUNTIME = "bun";
    DASH_RELEASE_OFFLINE = "1";
  };
  prepare = ''
    export HUTCH_HOME="''${HUTCH_HOME:-$TMPDIR/hutch}"
    mkdir -p "$HUTCH_HOME/toolchains/bun/${bun.version}/linux-x64"
    install -m755 ${bun}/bin/bun "$HUTCH_HOME/toolchains/bun/${bun.version}/linux-x64/bun"
    printf '%s\n' '${bun.version}' > "$HUTCH_HOME/toolchains/bun/${bun.version}/linux-x64/.hutch-toolchain"
  '';
}
