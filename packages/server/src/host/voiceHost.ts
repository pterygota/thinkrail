import { execFile } from "node:child_process";
import type { Ack } from "@thinkrail/contracts";
import { getSessionAttribution, getSessionWorkspaceId } from "../agent/agentSessionManager";
import { getWorkspace } from "../workspaces/workspaces";

const focusKey = Symbol.for("thinkrail.voice.selection");
const listeners = new Map<string, (selected: boolean, background?: boolean) => void>();

interface Selection {
	client: string;
	id: string;
	foreground: boolean;
	unlocked: boolean;
	lease?: ReturnType<typeof setTimeout>;
	check?: ReturnType<typeof setTimeout>;
}

export interface VoiceHostDeps {
	platform: NodeJS.Platform;
	hasSession: (sessionId: string) => boolean;
	workspaceName: (sessionId: string) => string | undefined;
	checkUnlocked: (cb: (unlocked: boolean) => void) => void;
	leaseMs: number;
	screenCheckMs: number;
}

const defaultDeps: VoiceHostDeps = {
	platform: process.platform,
	hasSession: (sessionId) => Boolean(getSessionWorkspaceId(sessionId)),
	workspaceName: (sessionId) => {
		const workspace = getSessionAttribution(sessionId);
		return workspace ? getWorkspace(workspace).name : undefined;
	},
	checkUnlocked: (cb) => {
		const session = process.env.XDG_SESSION_ID || "auto";
		execFile(
			"loginctl",
			["show-session", session, "-p", "Active", "-p", "LockedHint"],
			{ timeout: 1500, encoding: "utf8" },
			(error, output) => {
				cb(!error && /^Active=yes$/m.test(output) && /^LockedHint=no$/m.test(output));
			},
		);
	},
	leaseMs: 4500,
	screenCheckMs: 2000,
};

let deps: VoiceHostDeps = defaultDeps;
let current: Selection | undefined;

const bridge = {
	listeners,
	workspace(id: string) {
		return deps.workspaceName(id);
	},
};
(globalThis as typeof globalThis & { [focusKey]: typeof bridge })[focusKey] = bridge;

function notify(target: Selection) {
	listeners.get(target.id)?.(target.unlocked, !target.foreground);
}

function checkScreen(target: Selection) {
	if (deps.platform !== "linux") {
		target.unlocked = true;
		notify(target);
		return;
	}
	deps.checkUnlocked((unlocked) => {
		if (current !== target) return;
		target.unlocked = unlocked;
		if (!target.unlocked) target.foreground = false;
		notify(target);
		target.check = setTimeout(() => checkScreen(target), deps.screenCheckMs);
		target.check.unref?.();
	});
}

export function releaseVoiceClient(client: string): void {
	if (!current || current.client !== client) return;
	const { id, lease, check } = current;
	current = undefined;
	clearTimeout(lease);
	clearTimeout(check);
	listeners.get(id)?.(false);
}

export function voiceFocus(
	client: string,
	{
		sessionId,
		focused,
		background,
	}: {
		sessionId: string;
		focused: boolean;
		background?: boolean;
	},
): Ack {
	const same = current?.client === client && current.id === sessionId;
	if (focused === true && deps.hasSession(sessionId)) {
		if (!same && current) releaseVoiceClient(current.client);
		const target: Selection = current ?? {
			client,
			id: sessionId,
			foreground: true,
			unlocked: deps.platform !== "linux",
		};
		clearTimeout(target.lease);
		target.foreground = true;
		// A minimized webview may suspend timers. Expiry removes free-talk, not ownership.
		target.lease = setTimeout(() => {
			if (current !== target) return;
			target.foreground = false;
			notify(target);
		}, deps.leaseMs);
		target.lease.unref?.();
		if (!current) {
			current = target;
			checkScreen(target);
		} else {
			notify(target);
		}
	} else if (same && current) {
		if (background === true) {
			clearTimeout(current.lease);
			current.foreground = false;
			notify(current);
		} else {
			releaseVoiceClient(client);
		}
	}
	return { ok: true };
}

/** Test-only helper for overriding platform/session dependencies and resetting state. */
export function _resetVoiceHostForTests(overrides?: Partial<VoiceHostDeps>): void {
	if (current) releaseVoiceClient(current.client);
	listeners.clear();
	deps = overrides ? { ...defaultDeps, ...overrides } : defaultDeps;
}
