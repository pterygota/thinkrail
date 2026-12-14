import { describe, expect, test } from "bun:test";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, join } from "node:path";
import { hermeticE2ePath } from "../e2e/fixtures/executables";

describe.skipIf(process.platform === "win32")("POSIX hermetic E2E PATH", () => {
	test("defaults to OS tools, never ambient developer tools", () => {
		const expected = ["/fake", "/usr/bin", "/bin", "/usr/sbin", "/sbin"].join(delimiter);
		expect(hermeticE2ePath("/fake", { PATH: "/developer/bin" })).toBe(expected);
		expect(hermeticE2ePath("/fake", { THINKRAIL_E2E_SYSTEM_PATH: "" })).toBe(expected);
	});

	test("accepts explicit Nix tools after fake executables", () => {
		const tools = ["/nix/store/git/bin", "/nix/store/coreutils/bin"].join(delimiter);
		expect(
			hermeticE2ePath("/fake", { PATH: "/developer/bin", THINKRAIL_E2E_SYSTEM_PATH: tools }),
		).toBe(["/fake", tools].join(delimiter));
	});

	test("rejects explicit tools that could bypass a missing fake", () => {
		const dir = mkdtempSync(join(tmpdir(), "e2e-path-"));
		try {
			writeFileSync(join(dir, "central"), "", { mode: 0o755 });
			expect(() => hermeticE2ePath("/fake", { THINKRAIL_E2E_SYSTEM_PATH: dir })).toThrow(
				"would expose a real central",
			);
		} finally {
			rmSync(dir, { recursive: true });
		}
	});
});
