import { expect, test } from "bun:test";
import { delimiter } from "node:path";
import { hermeticE2ePath } from "../e2e/fixtures/executables";

test("hermetic E2E PATH defaults to OS tools, never ambient developer tools", () => {
	expect(hermeticE2ePath("/fake", { PATH: "/developer/bin" })).toBe(
		["/fake", "/usr/bin", "/bin", "/usr/sbin", "/sbin"].join(delimiter),
	);
});

test("hermetic E2E PATH accepts explicit Nix tools after fake executables", () => {
	expect(
		hermeticE2ePath("/fake", {
			PATH: "/developer/bin",
			THINKRAIL_E2E_SYSTEM_PATH: ["/nix/store/git/bin", "/nix/store/coreutils/bin"].join(delimiter),
		}),
	).toBe(["/fake", "/nix/store/git/bin", "/nix/store/coreutils/bin"].join(delimiter));
});

test("an empty explicit E2E tool path retains the platform default", () => {
	expect(hermeticE2ePath("/fake", { THINKRAIL_E2E_SYSTEM_PATH: "" })).toBe(
		hermeticE2ePath("/fake", {}),
	);
});
