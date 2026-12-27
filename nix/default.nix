{
  pkgs,
  bun,
  bunTools,
  src,
}:
let
  lib = pkgs.lib;
  toolchain = import ./toolchain.nix { inherit pkgs bun; };
  manifest = lib.importJSON ../package.json;
  common = {
    version = "0.0.0-dev";
    inherit src;
    nativeBuildInputs = [
      bun
      pkgs.nodejs_22
      bunTools.hook
      pkgs.makeWrapper
    ];
    bunDeps = bunTools.fetchBunDeps {
      bunNix = ./bun.nix;
      overrides = bunTools.patchedDependenciesToOverrides {
        patchedDependencies = lib.mapAttrs (_: path: src + "/${path}") manifest.patchedDependencies;
      };
    };
    bunInstallFlags = [ "--linker=hoisted" ];
    dontUseBunPatch = true;
    HUSKY = "0";
    TURBO_TELEMETRY_DISABLED = "1";
    meta = {
      homepage = "https://github.com/JetBrains/thinkrail";
      license = lib.licenses.asl20;
      platforms = [ "x86_64-linux" ];
    };
  };
  runtimePath = lib.makeBinPath [
    pkgs.git
    pkgs.ripgrep
    pkgs.xdg-utils
  ];
  web = pkgs.stdenvNoCC.mkDerivation (
    common
    // {
      pname = "thinkrail-web";
      buildPhase = ''
        runHook preBuild
        bun run build:web
        runHook postBuild
      '';
      installPhase = ''
        mkdir -p $out
        cp -r apps/web/dist/. $out/
      '';
    }
  );
  stageWeb = ''
    mkdir -p apps/web/dist
    cp -r ${web}/. apps/web/dist/
  '';
  desktopLibraries = toolchain.runtimeLibraries;
  desktopMediaPlugins = with pkgs; [
    pipewire
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
  ];
  desktopTools = [
    pkgs.libnotify
    pkgs.zenity
  ];
in
{
  inherit
    toolchain
    desktopLibraries
    desktopMediaPlugins
    desktopTools
    ;
  thinkrail-cli = pkgs.stdenvNoCC.mkDerivation (
    common
    // {
      pname = "thinkrail-cli";
      buildPhase = ''
        runHook preBuild
        ${stageWeb}
        bun apps/cli/scripts/build-binary.ts
        runHook postBuild
      '';
      installPhase = ''
        runHook preInstall
        install -Dm755 apps/cli/dist/thinkrail $out/bin/thinkrail
        wrapProgram $out/bin/thinkrail --prefix PATH : ${runtimePath}
        runHook postInstall
      '';
      meta = common.meta // {
        mainProgram = "thinkrail";
      };
    }
  );
  thinkrail-desktop = pkgs.stdenvNoCC.mkDerivation (
    common
    // toolchain.environment
    // {
      pname = "thinkrail-desktop";
      nativeBuildInputs = common.nativeBuildInputs ++ [
        pkgs.autoPatchelfHook
        pkgs.wrapGAppsHook3
      ];
      buildInputs = desktopLibraries ++ desktopMediaPlugins;
      dontWrapGApps = true;
      buildPhase = ''
        runHook preBuild
        ${toolchain.prepare}
        ${stageWeb}
        rm apps/desktop/hutch.config.ts
        substituteInPlace apps/desktop/preBuild.ts --replace-fail 'runBun(["run", "build:web"]);' ' '
        bun run desktop:build
        runHook postBuild
      '';
      installPhase = ''
        runHook preInstall
        mkdir -p $out/lib/thinkrail $out/bin
        cp -r apps/desktop/build/dev-linux-x64/ThinkRail-dev/. $out/lib/thinkrail/
        install -Dm644 packages/shared/assets/icon.png $out/share/icons/hicolor/512x512/apps/thinkrail.png
        mkdir -p $out/share/applications
        cp ${
          pkgs.makeDesktopItem {
            name = "thinkrail";
            desktopName = "ThinkRail";
            exec = "thinkrail-desktop";
            icon = "thinkrail";
            categories = [
              "Development"
              "IDE"
            ];
            comment = "Agentic IDE";
          }
        }/share/applications/* $out/share/applications/
        runHook postInstall
      '';
      preFixup = ''
        makeWrapper $out/lib/thinkrail/bin/launcher $out/bin/thinkrail-desktop \
          --prefix PATH : ${runtimePath}:${lib.makeBinPath desktopTools} "''${gappsWrapperArgs[@]}"
      '';
      meta = common.meta // {
        mainProgram = "thinkrail-desktop";
      };
    }
  );
}
