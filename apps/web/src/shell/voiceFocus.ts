import { useEffect } from "react";
import { selectAttentionCenterTab, selectChatAttended, useAppStore } from "../store";
import { getTransport } from "../transport";

export function useVoiceFocus(): void {
	const sessionId = useAppStore((s) => {
		const id = s.activeWorkspaceId;
		if (s.status !== "connected" || !id) return null;
		const tab = selectAttentionCenterTab(s, id);
		return tab?.kind === "chat" &&
			s.sessions[tab.sessionId] &&
			selectChatAttended(s, id, tab.sessionId)
			? tab.sessionId
			: null;
	});
	useEffect(() => {
		if (!sessionId) return;
		let claimed = false;
		let background = false;
		const report = (focused: boolean, standby = false) => {
			void getTransport()
				.request("session.voiceFocus", { sessionId, focused, background: standby })
				.catch(() => {});
		};
		const blur = () => {
			if (!claimed || background) return;
			background = true;
			report(false, true);
		};
		const refresh = () => {
			if (document.hidden || !document.hasFocus()) return blur();
			claimed = true;
			background = false;
			report(true);
		};
		window.addEventListener("focus", refresh);
		window.addEventListener("blur", blur);
		document.addEventListener("visibilitychange", refresh);
		const timer = window.setInterval(refresh, 1500);
		refresh();
		return () => {
			window.clearInterval(timer);
			window.removeEventListener("focus", refresh);
			window.removeEventListener("blur", blur);
			document.removeEventListener("visibilitychange", refresh);
			if (claimed) report(false);
		};
	}, [sessionId]);
}
