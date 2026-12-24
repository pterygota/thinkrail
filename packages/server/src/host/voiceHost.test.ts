import { afterEach, describe, expect, test } from "bun:test";
import { _resetVoiceHostForTests, releaseVoiceClient, voiceFocus } from "./voiceHost";

const focusKey = Symbol.for("thinkrail.voice.selection");

interface VoiceBridge {
	listeners: Map<string, (selected: boolean, background?: boolean) => void>;
	workspace: (id: string) => string | undefined;
}

function getBridge(): VoiceBridge {
	const bridge = (globalThis as unknown as Record<symbol, VoiceBridge | undefined>)[focusKey];
	if (!bridge) throw new Error("voice selection bridge not registered");
	return bridge;
}

afterEach(() => {
	_resetVoiceHostForTests();
});

describe("voiceHost", () => {
	test("tracks foreground, standby, lease expiry, screen lock, and disconnect", async () => {
		let unlocked = true;
		_resetVoiceHostForTests({
			platform: "linux",
			hasSession: (id) => id === "sess-1",
			workspaceName: (id) => (id === "sess-1" ? "Home Manager" : undefined),
			checkUnlocked: (cb) => cb(unlocked),
			leaseMs: 40,
			screenCheckMs: 25,
		});

		const bridge = getBridge();
		expect(bridge.workspace("sess-1")).toBe("Home Manager");
		expect(bridge.workspace("other")).toBeUndefined();

		const events: Array<[boolean, boolean | undefined]> = [];
		bridge.listeners.set("sess-1", (selected, background) => {
			events.push([selected, background]);
		});

		// Unknown session is ignored.
		voiceFocus("client-a", { sessionId: "unknown", focused: true });
		expect(events).toEqual([]);

		// Claim foreground focus.
		voiceFocus("client-a", { sessionId: "sess-1", focused: true });
		expect(events.at(-1)).toEqual([true, false]);

		// Blur transitions to background standby without releasing ownership.
		voiceFocus("client-a", { sessionId: "sess-1", focused: false, background: true });
		expect(events.at(-1)).toEqual([true, true]);

		// Refocus restores foreground and lease expiry drops back to background.
		voiceFocus("client-a", { sessionId: "sess-1", focused: true });
		expect(events.at(-1)).toEqual([true, false]);
		await Bun.sleep(60);
		expect(events.at(-1)).toEqual([true, true]);

		// Screen lock revokes microphone selection.
		unlocked = false;
		await Bun.sleep(40);
		expect(events.at(-1)).toEqual([false, true]);

		// Disconnecting a different client does not affect ownership; disconnecting owner releases.
		unlocked = true;
		await Bun.sleep(40);
		expect(events.at(-1)).toEqual([true, true]);
		releaseVoiceClient("client-other");
		expect(events.at(-1)).toEqual([true, true]);
		releaseVoiceClient("client-a");
		expect(events.at(-1)).toEqual([false, undefined]);
	});

	test("switches ownership cleanly between sessions on non-Linux hosts", () => {
		_resetVoiceHostForTests({
			platform: "darwin",
			hasSession: () => true,
			workspaceName: (id) => id,
			checkUnlocked: () => {
				throw new Error("should not call loginctl on non-Linux");
			},
			leaseMs: 5000,
			screenCheckMs: 5000,
		});

		const bridge = getBridge();
		const aEvents: Array<[boolean, boolean | undefined]> = [];
		const bEvents: Array<[boolean, boolean | undefined]> = [];
		bridge.listeners.set("a", (s, bg) => aEvents.push([s, bg]));
		bridge.listeners.set("b", (s, bg) => bEvents.push([s, bg]));

		voiceFocus("c1", { sessionId: "a", focused: true });
		expect(aEvents).toEqual([[true, false]]);

		voiceFocus("c1", { sessionId: "b", focused: true });
		expect(aEvents).toEqual([
			[true, false],
			[false, undefined],
		]);
		expect(bEvents).toEqual([[true, false]]);

		voiceFocus("c1", { sessionId: "b", focused: false });
		expect(bEvents).toEqual([
			[true, false],
			[false, undefined],
		]);
	});
});
