pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

Singleton {
    id: root

    // Select the backend from the session environment, rather than from the
    // transient connection state.  A reconnect must not silently switch the
    // UI to a different compositor.
    readonly property bool usingNiri: Niri.available
    readonly property bool usingHyprland: !usingNiri
    readonly property bool connected: usingNiri ? Niri.connected : true

    readonly property bool supportsSpecialWorkspaces: !usingNiri
    readonly property bool supportsWindowPreview: !usingNiri
    readonly property bool supportsFullscreenState: !usingNiri

    readonly property var activeWindow: {
        if (usingNiri) {
            const focused = Niri.activeWindow;
            if (focused)
                return focused;

            const workspace = Niri.focusedWorkspace;
            return workspace?.activeWindowId ? Niri.windows.find(w => w.id === workspace.activeWindowId) ?? null : null;
        }

        return normalizeHyprWindow(Hypr.activeToplevel);
    }

    readonly property var focusedWorkspace: usingNiri ? Niri.focusedWorkspace : normalizeHyprWorkspace(Hypr.focusedWorkspace)
    readonly property var focusedOutput: usingNiri ? Niri.activeOutput : normalizeHyprOutput(Hypr.focusedMonitor)
    readonly property string focusedOutputName: String(focusedOutput?.name ?? "")

    function normalizeHyprOutput(monitor: var): var {
        if (!monitor)
            return null;

        return {
            name: monitor.name ?? "",
            make: monitor.make ?? "",
            model: monitor.model ?? "",
            serial: monitor.serial ?? monitor.serialNumber ?? "",
            focused: !!monitor.focused,
            logical: {
                x: monitor.x ?? 0,
                y: monitor.y ?? 0,
                width: monitor.width ?? 0,
                height: monitor.height ?? 0,
                scale: monitor.scale ?? 1,
                transform: monitor.transform ?? ""
            }
        };
    }

    function normalizeHyprWorkspace(workspace: var): var {
        if (!workspace)
            return null;

        const address = String(workspace.address ?? "");
        const outputName = workspace.monitor?.name ?? workspace.monitor ?? "";
        const outputMonitor = Hypr.monitors.values.find(monitor => monitor.name === outputName) ?? null;
        return {
            id: address,
            index: Number.isInteger(Number(address)) ? Number(address) : -1,
            name: workspace.name ?? "",
            output: outputName,
            urgent: false,
            active: outputMonitor?.activeWorkspace?.address === address,
            focused: Hypr.focusedWorkspace?.address === address,
            activeWindowId: "",
            special: Hypr.isSpecialWorkspace(workspace)
        };
    }

    function normalizeHyprWindow(window: var): var {
        if (!window)
            return null;

        const workspace = window.workspace;
        const ipc = window.lastIpcObject ?? {};
        return {
            id: String(window.address ?? ""),
            title: window.title ?? "",
            appId: ipc.class ?? "",
            className: ipc.class ?? "",
            pid: ipc.pid ?? null,
            workspaceId: String(workspace?.address ?? ""),
            focused: !!window.focused,
            floating: !!window.floating,
            fullscreen: Number(ipc.fullscreen ?? 0) > 0,
            urgent: false
        };
    }

    function outputForScreen(screen: ShellScreen): var {
        const name = screen?.name ?? "";
        if (usingNiri)
            return Niri.outputByName(name);
        return normalizeHyprOutput(Hypr.monitorFor(screen));
    }

    function workspaceForId(id: string): var {
        if (!id)
            return null;
        if (usingNiri)
            return Niri.workspaceById(id);

        const workspace = Hypr.workspaceByAddress(id);
        return normalizeHyprWorkspace(workspace);
    }

    function workspaceById(id: string): var {
        return workspaceForId(id);
    }

    function activeWorkspaceFor(screen: ShellScreen): var {
        const output = outputForScreen(screen);
        if (usingNiri)
            return Niri.workspaces.find(w => w.output === output?.name && w.active) ?? null;

        return normalizeHyprWorkspace(Hypr.monitorFor(screen)?.activeWorkspace);
    }

    function workspaceWindows(workspaceId: string, ignoredTags = []): list<var> {
        if (!workspaceId)
            return [];

        if (usingNiri)
            return Niri.windows.filter(w => w.workspaceId === workspaceId);

        return Hypr.toplevelsForWs(workspaceId, ignoredTags).map(window => normalizeHyprWindow(window));
    }

    function workspacesForScreen(screen: ShellScreen, showUnoccupied: bool, perMonitor: bool, ignoredTags = [], shown = 5): list<var> {
        const output = outputForScreen(screen);
        const outputName = output?.name ?? "";

        if (usingNiri) {
            let workspaces = Niri.workspaces.filter(w => (!perMonitor || w.output === outputName) && !w.special);
            workspaces.sort((left, right) => left.index - right.index);
            if (!showUnoccupied) {
                const active = workspaces.find(w => w.output === outputName && w.active)?.id ?? "";
                workspaces = workspaces.filter(w => w.id === active || workspaceWindows(w.id, ignoredTags).length > 0);
                const activePosition = workspaces.findIndex(w => w.id === active);
                if (activePosition < 0)
                    return [];
                workspaces = workspaces.slice(Math.max(0, activePosition + 1 - shown), activePosition + 1);
            } else {
                const activeIndex = workspaces.find(w => w.output === outputName && w.active)?.index ?? 1;
                const firstIndex = Math.floor((Math.max(1, activeIndex) - 1) / shown) * shown + 1;
                workspaces = workspaces.filter(w => w.index >= firstIndex && w.index < firstIndex + shown);
            }
            return workspaces;
        }

        const allMonitors = !perMonitor;
        let workspaces = Hypr.workspaces.values.filter(workspace => {
            const id = String(workspace.address ?? "");
            if (!Number.isInteger(Number(id)) || Hypr.isSpecialWorkspace(workspace))
                return false;
            if (!allMonitors && workspace.monitor !== Hypr.monitorFor(screen))
                return false;
            return showUnoccupied || id === String(Hypr.monitorFor(screen)?.activeWorkspace?.address ?? "") || workspaceWindows(id, ignoredTags).length > 0;
        }).map(workspace => normalizeHyprWorkspace(workspace));

        workspaces.sort((left, right) => left.index - right.index);
        if (showUnoccupied) {
            const existing = new Map(workspaces.map(workspace => [workspace.id, workspace]));
            const result = [];
            const count = Math.max(1, Number(shown) || 1);
            const activeIndex = Hypr.monitorFor(screen)?.activeWorkspace?.address;
            const firstIndex = Math.floor((Math.max(1, Number(activeIndex) || 1) - 1) / count) * count + 1;
            for (let index = firstIndex; index < firstIndex + count; index++)
                result.push(existing.get(String(index)) ?? {
                    id: String(index),
                    index,
                    name: "",
                    output: outputName,
                    urgent: false,
                    active: false,
                    focused: false,
                    activeWindowId: "",
                    special: false
                });
            return result;
        }
        const activeIndex = workspaces.findIndex(workspace => workspace.id === String(Hypr.monitorFor(screen)?.activeWorkspace?.address ?? ""));
        if (activeIndex < 0)
            return [];
        return workspaces.slice(Math.max(0, activeIndex + 1 - shown), activeIndex + 1);
    }

    function focusWorkspace(workspace: var): void {
        if (!workspace)
            return;
        if (usingNiri)
            Niri.focusWorkspace(workspace);
        else
            Hypr.focusWorkspace(workspace.id);
    }

    function focusWorkspaceById(id: string): void {
        if (!id)
            return;
        if (usingNiri) {
            const workspace = Niri.workspaceById(id);
            if (workspace)
                Niri.focusWorkspace(workspace);
        } else {
            Hypr.focusWorkspace(id);
        }
    }

    function cycleWorkspace(screen: ShellScreen, direction: int): void {
        if (!screen || direction === 0)
            return;

        if (!usingNiri) {
            const monitor = Hypr.monitorFor(screen);
            if (!monitor || Hypr.specialWorkspaceFor(monitor)) {
                if (monitor && Hypr.specialWorkspaceFor(monitor))
                    Hypr.toggleSpecial(Hypr.specialWorkspaceFor(monitor).address);
                return;
            }
            if (direction < 0 && monitor.activeWorkspace?.address === "1")
                return;
            Hypr.focusWorkspace(`r${direction < 0 ? "-" : "+"}1`);
            return;
        }

        const workspaces = workspacesForScreen(screen, true, true);
        const active = activeWorkspaceFor(screen);
        const current = workspaces.findIndex(workspace => workspace.id === active?.id);
        const next = current + direction;
        if (current < 0 || next < 0 || next >= workspaces.length)
            return;
        focusWorkspace(workspaces[next]);
    }

    function focusWindow(window: var): void {
        if (!window)
            return;
        if (usingNiri)
            Niri.focusWindow(window);
        else
            Hypr.dispatch(`focuswindow address:${window.id}`);
    }

    function closeWindow(window: var): void {
        if (!window)
            return;
        if (usingNiri)
            Niri.closeWindow(window);
        else
            Hypr.dispatch(`closewindow address:${window.id}`);
    }

    function toggleFloating(window: var): void {
        if (usingNiri)
            Niri.toggleFloating(window?.id ?? "");
        else
            Hypr.dispatch("togglefloating");
    }

    function specialWorkspaceFor(screen: ShellScreen): var {
        if (usingNiri)
            return null;
        return normalizeHyprWorkspace(Hypr.specialWorkspaceFor(Hypr.monitorFor(screen)));
    }

    function toggleSpecial(name: string): void {
        if (!usingNiri)
            Hypr.toggleSpecial(name);
    }

    function workspaceName(name: string): string {
        const value = String(name ?? "");
        return value.startsWith("special:") ? value.slice("special:".length) : value;
    }

    function displayWorkspaceName(workspace: var, fallbackId: string): string {
        if (workspace?.name)
            return workspaceName(workspace.name);
        if (Number.isInteger(workspace?.index) && workspace.index > 0)
            return String(workspace?.index ?? fallbackId);
        return fallbackId;
    }

    function appId(window: var): string {
        return window?.appId ?? window?.className ?? "";
    }

    function windowPreviewSource(): var {
        return usingNiri ? null : Hypr.activeToplevel?.wayland ?? null;
    }
}
