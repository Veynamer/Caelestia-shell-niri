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

    function moveWindowToWorkspace(windowId: string, workspaceId: string, follow = true): void {
        if (windowId && workspaceId)
            NiriIpc.moveWindowToWorkspace(windowId, workspaceId, follow);
    }

    function toggleFloating(window: var): void {
        NiriIpc.toggleFloating(window?.id ?? "");
    }

    function setMonitorsPowered(powered: bool): void {
        if (powered)
            NiriIpc.powerOnMonitors();
        else
            NiriIpc.powerOffMonitors();
    }

    function switchKeyboardLayout(index: int): void {
        if (index >= 0 && index < keyboardLayouts.length)
            NiriIpc.switchLayout(String(index));
    }

    function toggleOverview(): void {
        if (connected)
            NiriIpc.toggleOverview();
    }

    function windowAction(action: string, windowId: string): void {
        if (!connected || !windowId || !windows.some(w => w.id === windowId))
            return;
        switch (action) {
        case "fullscreen": NiriIpc.toggleFullscreen(windowId); break;
        case "windowedFullscreen": NiriIpc.toggleWindowedFullscreen(windowId); break;
        case "center": NiriIpc.centerWindow(windowId); break;
        case "screenshot": NiriIpc.screenshotWindow(windowId); break;
        case "shortcuts": NiriIpc.toggleKeyboardShortcutsInhibit(windowId); break;
        }
    }
}
