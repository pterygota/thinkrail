{ pkgs, bun }:
let
  runtimeLibraries = with pkgs; [
    webkitgtk_4_1
    gtk3
    libayatana-appindicator
    librsvg
    stdenv.cc.cc.lib
  ];
  hutch = pkgs.stdenvNoCC.mkDerivation {
    pname = "electrobun-hutch";
    version = "0.28.2";
    src = pkgs.fetchurl {
      url = "https://github.com/blackboardsh/electrobun/releases/download/v2.0.5/electrobun-hutch-linux-x64.tar.gz";
      hash = "sha256:50ea299f8dd59ca50e83a9098b72ed2ea1dbdd8b4def9a44d21a11fd45199417";
    };
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    installPhase = ''
      mkdir -p $out
      cp -r . $out/
    '';
  };
  cottontail = pkgs.stdenvNoCC.mkDerivation {
    pname = "cottontail";
    version = "0.7.3";
    src = pkgs.fetchurl {
      url = "https://electrobun-artifacts.blackboard.sh/cottontail/builds/e612fc3e1692d963054cc4547d1c47f602b96d03/linux-x64/cottontail.tar.gz";
      hash = "sha256:fdc3fc04571af52b4f7f3966f87e116a0d2aa5af66a1c4c1bb7dc7558674e7c9";
    };
    nativeBuildInputs = [
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
    ];
    buildInputs = [
      pkgs.stdenv.cc.cc.lib
      pkgs.zlib
      pkgs.libffi
    ];
    dontAutoPatchelf = true;
    dontStrip = true;
    installPhase = ''
      mkdir -p $out
      cp -r . $out/
      mv $out/bin/cottontail $out/bin/.cottontail-unwrapped
      cp ${pkgs.stdenv.cc.bintools.dynamicLinker} $out/bin/.cottontail-loader
      makeWrapper $out/bin/.cottontail-loader $out/bin/cottontail \
        --add-flags "--library-path ${
          pkgs.lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib ]
        } $out/bin/.cottontail-unwrapped"
    '';
    postFixup = ''
      autoPatchelf -- $out/bin/cottontail-stdlib
    '';
  };
  core = pkgs.stdenvNoCC.mkDerivation {
    pname = "electrobun-devkit";
    version = "2.0.5";
    src = pkgs.fetchurl {
      url = "https://github.com/blackboardsh/electrobun/releases/download/v2.0.5/electrobun-core-linux-x64.tar.gz";
      hash = "sha256:29deec8eb7f8a017f786f95816bccccd91f514e57ea14868e4b97bd409268e88";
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
  inherit
    hutch
    cottontail
    core
    runtimeLibraries
    ;
  environment = {
    ELECTROBUN_HUTCH_BINARY = "${hutch}/bin/hutch";
    HUTCH_ELECTROBUN_DEVKIT_ROOT = "${core}";
    COTTONTAIL_BINARY = "${cottontail}/bin/cottontail";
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
