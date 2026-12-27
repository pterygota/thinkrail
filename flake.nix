{
  description = "ThinkRail CLI, desktop app, and development shell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    bun2nix.url = "github:nix-community/bun2nix";
    bun2nix.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs,
      bun2nix,
    }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      bunVersion = nixpkgs.lib.removePrefix "bun@" (builtins.fromJSON (builtins.readFile ./package.json))
      .packageManager;
      bun = pkgs.bun.overrideAttrs (_: {
        version = bunVersion;
        src = pkgs.fetchurl {
          url = "https://github.com/oven-sh/bun/releases/download/bun-v${bunVersion}/bun-linux-x64-baseline.zip";
          hash = "sha256-4ERutVmVdy65iUvrrppr42jZhai5Jx7hJEhvmUbu3XY=";
        };
      });
      bunTools = bun2nix.packages.${system}.default;
      packages = import ./nix {
        inherit pkgs bun bunTools;
        src = self;
      };
    in
    {
      packages.${system} = {
        inherit (packages) thinkrail-cli thinkrail-desktop;
        default = packages.thinkrail-desktop;
        bun2nix = bunTools;
      };
      homeManagerModules.default = import ./nix/home-manager.nix self;
      devShells.${system}.default = pkgs.mkShell (
        packages.toolchain.environment
        // {
          packages = [
            bun
            pkgs.nodejs_22
            pkgs.git
            pkgs.ripgrep
            pkgs.pkg-config
            bunTools
          ]
          ++ packages.desktopTools;
          LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath packages.desktopLibraries;
          GST_PLUGIN_SYSTEM_PATH_1_0 =
            pkgs.lib.makeSearchPathOutput "out" "lib/gstreamer-1.0"
              packages.desktopMediaPlugins;
          PLAYWRIGHT_BROWSERS_PATH = import ./nix/browsers.nix { inherit pkgs; };
          PLAYWRIGHT_HOST_PLATFORM_OVERRIDE = "ubuntu-24.04";
          LOCALE_ARCHIVE = "${pkgs.glibcLocales}/lib/locale/locale-archive";
          THINKRAIL_E2E_SYSTEM_PATH = pkgs.lib.makeBinPath [
            pkgs.git
            pkgs.bash
            pkgs.coreutils
            pkgs.findutils
            pkgs.gnugrep
            pkgs.gnused
            pkgs.gnutar
            pkgs.gzip
            pkgs.curl
            pkgs.diffutils
            pkgs.which
            pkgs.unzip
            pkgs.glibc.bin
            pkgs.python3
          ];
          shellHook = ''
            export HUTCH_HOME="$PWD/.devenv/hutch"
            ${packages.toolchain.prepare}
          '';
        }
      );
      checks.${system} = {
        dependency-metadata =
          pkgs.runCommand "thinkrail-dependency-metadata"
            {
              nativeBuildInputs = [
                bunTools
                pkgs.nixfmt
              ];
            }
            ''
              bun2nix -l ${./bun.lock} -c ../ -o bun.nix
              nixfmt bun.nix
              diff -u ${./nix/bun.nix} bun.nix
              touch $out
            '';
        toolchain = pkgs.runCommand "thinkrail-toolchain-check" packages.toolchain.environment ''
          export HOME="$TMPDIR/home"
          mkdir -p "$HOME"
          test "$(${bun}/bin/bun --version)" = '${bunVersion}'
          test "$("$ELECTROBUN_HUTCH_BINARY" --version)" = '${packages.toolchain.hutch.version}'
          touch $out
        '';
        desktop = pkgs.runCommand "thinkrail-desktop-check" { nativeBuildInputs = [ pkgs.jq ]; } ''
          resources=${packages.thinkrail-desktop}/lib/thinkrail/Resources
          test -x ${packages.thinkrail-desktop}/bin/thinkrail-desktop
          test -f "$resources/app/runtime/server-runtime.ts"
          jq -e '.channel == "dev" and .baseUrl == ""' "$resources/version.json"
          jq -e --arg bun '${bunVersion}' '.runtimeVersions.bun == $bun and .defaultRenderer == "native"' "$resources/build.json"
          touch $out
        '';
        cli = pkgs.runCommand "thinkrail-cli-check" { } ''
          export HOME="$TMPDIR/home"
          mkdir -p "$HOME"
          ${packages.thinkrail-cli}/bin/thinkrail --help > $out
          test "$(${packages.thinkrail-cli}/bin/thinkrail --version)" = '0.0.0-dev'
        '';
      };
      formatter.${system} = pkgs.nixfmt;
    };
}
