self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkEnableOption mkOption types;
  cfg = config.programs.thinkrail;
  packages = self.packages.${pkgs.stdenv.hostPlatform.system};
  dataDir = if cfg.dataDir == null then "${config.home.homeDirectory}/.thinkrail" else cfg.dataDir;

  commonEnv =
    lib.optionalAttrs (cfg.dataDir != null) { THINKRAIL_DATA_DIR = cfg.dataDir; }
    // lib.optionalAttrs cfg.disableAdditionalAnalytics { THINKRAIL_NO_ANALYTICS = "1"; };
  cliEnv =
    lib.optionalAttrs (cfg.cli.host != null) { THINKRAIL_HOST = cfg.cli.host; }
    // lib.optionalAttrs (cfg.cli.port != null) { THINKRAIL_PORT = toString cfg.cli.port; };

  wrap =
    package: command: env:
    let
      args =
        lib.concatLists (
          lib.mapAttrsToList (name: value: [
            "--set"
            name
            value
          ]) env
        )
        ++ lib.optionals (cfg.extraPackages != [ ]) [
          "--prefix"
          "PATH"
          ":"
          (lib.makeBinPath cfg.extraPackages)
        ];
    in
    if args == [ ] then
      package
    else
      pkgs.symlinkJoin {
        name = "${package.name}-wrapped";
        paths = [ package ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram "$out/bin/${command}" ${lib.escapeShellArgs args}
        '';
        inherit (package) meta;
      };
in
{
  options.programs.thinkrail = {
    enable = mkEnableOption "ThinkRail";

    desktop = {
      enable = mkEnableOption "the native ThinkRail desktop app" // {
        default = true;
      };
      package = mkOption {
        type = types.package;
        default = packages.thinkrail-desktop;
        description = "Package providing thinkrail-desktop.";
      };
    };

    cli = {
      enable = mkEnableOption "the ThinkRail browser launcher";
      package = mkOption {
        type = types.package;
        default = packages.thinkrail-cli;
        description = "Package providing the thinkrail command.";
      };
      host = mkOption {
        type = types.nullOr types.nonEmptyStr;
        default = null;
        description = "Default bind host for the CLI (normally localhost). Override with --host.";
      };
      port = mkOption {
        type = types.nullOr types.port;
        default = null;
        description = "Preferred CLI port (normally 24242). Override with --port.";
      };
    };

    dataDir = mkOption {
      type = types.nullOr (
        types.pathWith {
          absolute = true;
          inStore = false;
        }
      );
      default = null;
      description = "Writable state directory for both launchers. Null keeps the application default (~/.thinkrail).";
    };
    disableAdditionalAnalytics = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to disable additional usage analytics without changing the saved preference.";
    };
    extraPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Tools added to PATH only for ThinkRail and its child processes.";
    };
    themes = mkOption {
      type = types.attrsOf types.path;
      default = { };
      description = "Theme files to link under the data directory as `themes/<name>.theme.json`.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.desktop.enable || cfg.cli.enable;
        message = "programs.thinkrail requires at least one of desktop.enable or cli.enable.";
      }
      {
        assertion = cfg.themes == { } || lib.hasPrefix "${config.home.homeDirectory}/" dataDir;
        message = "programs.thinkrail.themes requires a dataDir inside the home directory.";
      }
      {
        assertion = lib.all (name: builtins.match "[^./][^/]*" name != null) (
          builtins.attrNames cfg.themes
        );
        message = "programs.thinkrail.themes names must be nonempty, cannot start with a dot and cannot contain slashes.";
      }
    ];

    home.packages =
      lib.optional cfg.desktop.enable (wrap cfg.desktop.package "thinkrail-desktop" commonEnv)
      ++ lib.optional cfg.cli.enable (wrap cfg.cli.package "thinkrail" (commonEnv // cliEnv));

    home.file = lib.mapAttrs' (
      name: source: lib.nameValuePair "${dataDir}/themes/${name}.theme.json" { inherit source; }
    ) cfg.themes;
  };
}
