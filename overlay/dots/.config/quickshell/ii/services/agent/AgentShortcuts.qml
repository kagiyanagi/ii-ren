import qs.services
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

/**
 * The agent's shortcuts and IPC, registered as the shell starts. AgentService itself is only
 * built once one of them, or its tab, first needs it.
 */
Scope {
    GlobalShortcut {
        name: "agentToggle"
        description: "Agent: open its tab"
        onPressed: AgentService.open()
    }

    GlobalShortcut {
        name: "agentStop"
        description: "Agent: stop the current reply"
        onPressed: AgentService.interrupt()
    }

    IpcHandler {
        target: "agent"

        function open(): void {
            AgentService.open();
        }
        function stop(): void {
            AgentService.interrupt();
        }
        function newSession(): void {
            AgentService.newSession();
        }
        /** claude, codex or antigravity: only one that is installed. */
        function backend(id: string): void {
            AgentService.setBackend(id);
        }
        /** Settings changed `id`'s sign-in or install: look again, and restart on it if it answers. */
        function refresh(id: string): void {
            AgentService.refreshFromSettings(id);
        }
    }
}
