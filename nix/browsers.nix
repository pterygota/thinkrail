{ pkgs }:
let
  components = pkgs.playwright-driver.components;
  headless = components.chromium-headless-shell.overrideAttrs {
    src = pkgs.fetchzip {
      url = "https://cdn.playwright.dev/builds/cft/149.0.7827.55/linux64/chrome-headless-shell-linux64.zip";
      hash = "sha256-gggPgsytsnEkRfuilixnMW5c9flq2mglNdYcAWbcQOs=";
    };
  };
  webkit = components.webkit.overrideAttrs {
    src = pkgs.fetchzip {
      url = "https://cdn.playwright.dev/dbazure/download/playwright/builds/webkit/2311/webkit-ubuntu-24.04.zip";
      hash = "sha256-GASDnneoxfZLUctJLnaUTPW4HDbKdSamJBxFDVpPUC0=";
      stripRoot = false;
    };
  };
in
assert (pkgs.lib.importJSON ../package.json).devDependencies."@playwright/test" == "1.61.0";
pkgs.linkFarm "thinkrail-playwright-browsers" [
  {
    name = "chromium_headless_shell-1228";
    path = pkgs.linkFarm "thinkrail-chromium-layout" [
      {
        name = "chrome-headless-shell-linux64";
        path = headless;
      }
    ];
  }
  {
    name = "webkit-2311";
    path = webkit;
  }
]
