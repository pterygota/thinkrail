---
id: module-nix
type: module-design
status: active
title: Nix packages and development environment
parent: architecture
tags: [tooling, packaging]
references: [module-cli, module-desktop]
---

## Responsibility

Package the existing CLI and Electrobun desktop launcher from source and provide an opt-in development
shell. Initial support is x86_64-linux; other platforms are not advertised until verified.

## Boundary

- **Public surface:** root flake packages `thinkrail-cli`, `thinkrail-desktop`, and default desktop;
  `devShells.default`; package checks and a Nix formatter. `default.nix` composes private Nix expressions.
- **Allowed dependencies:** pinned nixpkgs and bun2nix, workspace manifests/lockfile, existing launcher
  build commands and their artifacts, and checksum-pinned upstream toolchain releases.
- **Forbidden:** another agent runtime, feature logic, ambient user credentials/state, network access
  during application builds, or global NixOS configuration required to launch the packages.

## Policy

Both launchers use the repository's exact Bun pin and the same dependency and web-build inputs.
Nix owns installed software updates; packages retain development identity and do not enable release
self-update capabilities. Mutable app state and provider credentials remain in the usual user locations,
never the store. Shell entry performs no installs, starts no services, and reads no provider credentials.
Generated dependency metadata is updated explicitly when `bun.lock` changes, not by non-Nix installs.
Native resources are patched for NixOS where necessary; runtime environment changes are scoped to the
package or development shell rather than system-wide loader settings. Turbo explicitly passes the Nix
native-toolchain environment through its otherwise strict task environment.

## Native build constraints

Electrobun uses its official explicit devkit-root and Hutch-binary inputs. The exact core, paired Hutch,
and build-time Cottontail are fetched by hash; its managed Bun cache is seeded from the same Nix Bun
used by the CLI. The desktop pre-build hook consumes the shared web artifact instead of rebuilding it.
The build-only `hutch.config.ts` (solely a package-manager choice) is omitted in the sandbox, where npm
dependencies are already installed: Hutch's config-loader temporary-directory trust check rejects the
sandbox's nobody-owned root. No security checks are disabled. Remove the omission when upstream accepts
that sandbox layout or no longer needs a separate config loader for a package-manager choice.

Patchelf of the pinned non-PIE Cottontail executable crashes in the dynamic loader before main. Its
wrapper instead runs the unmodified executable through a colocated Nix loader, preserving executable-
relative bytecode and ICU discovery. Only its shared-library sidecars are patched. Remove this wrapper
when the pinned release survives ordinary interpreter/RPATH patching and evaluates JavaScript.
CEF's process helper is not used or patched: the application uses the system WebKit renderer.

The shell uses nixpkgs' native browser packaging with source overrides for the repository's exact
Playwright browser revisions. Nix owns their interpreter/RPATH fixes and WebKit's headless wrapper;
upstream WebKit wrappers replace `LD_LIBRARY_PATH`, so supplying libraries alone is insufficient. No
host-validation bypass or mutation of the user's Playwright cache is required. Headed browsers are
not provided initially.
