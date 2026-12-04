pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Services

Singleton {
    id: root

    readonly property bool available: NiriIpc.available
    readonly property bool connected: NiriIpc.connected
    readonly property var windows: NiriIpc.windows
    readonly property var workspaces: NiriIpc.workspaces
    readonly property var outputs: NiriIpc.outputs
    readonly property var keyboardLayouts: NiriIpc.keyboardLayouts
    readonly property int keyboardLayoutIndex: Number(NiriIpc.keyboardLayoutIndex ?? -1)
    readonly property string socketPath: NiriIpc.socketPath
    readonly property string lastError: NiriIpc.lastError

    readonly property var activeWindow: windows.find(w => w.focused) ?? null
    readonly property var focusedWorkspace: workspaces.find(w => w.focused) ?? null
    readonly property var activeOutput: outputs.find(o => o.name === focusedWorkspace?.output) ?? null

    function windowsForWorkspace(workspaceId: string): list<var> {
        return windows.filter(w => w.workspaceId === workspaceId);
    }

    function workspaceById(workspaceId: string): var {
        return workspaces.find(w => w.id === workspaceId) ?? null;
    }

    function outputByName(name: string): var {
        return outputs.find(o => o.name === name) ?? null;
    }

    function focusWorkspace(workspace: var): void {
        if (!workspace)
            return;
        NiriIpc.focusWorkspaceById(workspace.id);
    }

    function focusWindow(window: var): void {
        if (window?.id)
            NiriIpc.focusWindow(window.id);
    }

    function closeWindow(window: var): void {
        NiriIpc.closeWindow(window?.id ?? "");
    }

    function toggleFloating(window: var): void {
        NiriIpc.toggleFloating(window?.id ?? "");
    }
}
