pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.components.misc

Singleton {
    id: root

    readonly property bool hyprlandSession: !Quickshell.env("NIRI_SOCKET")
    readonly property var toplevels: hyprlandSession ? Hyprland.toplevels : ({
            values: []
        })
    readonly property var workspaces: hyprlandSession ? Hyprland.workspaces : ({
            values: []
        })
    readonly property var monitors: hyprlandSession ? Hyprland.monitors : ({
            values: []
        })

    readonly property HyprlandWorkspace focusedWorkspace: hyprlandSession ? Hyprland.focusedWorkspace : null
    readonly property HyprlandMonitor focusedMonitor: hyprlandSession ? Hyprland.focusedMonitor : null
    readonly property int activeWsNumber: Math.max(0, Number(focusedWorkspace?.address) || 0)
    readonly property HyprlandToplevel activeToplevel: {
        if (!hyprlandSession)
            return null;
        const t = Hyprland.activeToplevel;
        return isSpecialWorkspace(t?.workspace ?? null) || focusedWorkspace?.toplevels.values.length > 0 ? t : null;
    }

    readonly property HyprKeyboard keyboard: extras?.devices?.keyboards?.find(kb => kb.main) ?? null
    readonly property bool capsLock: keyboard?.capsLock ?? false
    readonly property bool numLock: keyboard?.numLock ?? false
    readonly property string defaultKbLayout: keyboard?.layout.split(",")[0] ?? "??"
    readonly property string kbLayoutFull: keyboard?.activeKeymap ?? Tr.trCtx("Unknown", "keyboard layout")
    readonly property string kbLayout: kbMap.get(kbLayoutFull) ?? "??"
    readonly property var kbMap: new Map()

    readonly property var extras: hyprlandSession ? extrasLoader.item : inactiveExtras
    readonly property var options: extras?.options ?? ({})
    readonly property var devices: extras?.devices ?? ({
            keyboards: []
        })

    readonly property HyprlandWorkspace focusedSpecialWorkspace: specialWorkspaceFor(focusedMonitor)
    property HyprlandWorkspace lastSpecialWorkspace

    signal configReloaded

    function dispatch(request: string): void {
        if (hyprlandSession)
            Hyprland.dispatch(request);
    }

    function workspaceByAddress(ws: string): HyprlandWorkspace {
        return hyprlandSession && ws ? workspaces.values.find(w => w.address === ws) ?? null : null;
    }

    function isSpecialWorkspace(ws: HyprlandWorkspace): bool {
        return hyprlandSession && ws?.lastIpcObject.type === "special";
    }

    function specialWorkspaceFor(mon: HyprlandMonitor): HyprlandWorkspace {
        return hyprlandSession ? workspaceByAddress(mon?.lastIpcObject.specialWorkspace?.address ?? "") : null;
    }

    // Defensive escaping since Hyprland doesn't perform sanitization
    function luaString(value: string): string {
        return '"' + value.replace(/[\x00-\x1f\\"]/g, c => "\\" + c.charCodeAt(0).toString().padStart(3, "0")) + '"';
    }

    function focusWorkspace(ws: var): void {
        dispatch(`hl.dsp.focus({ workspace = ${luaString(String(ws))} })`);
    }

    function toggleSpecial(name: string): void {
        dispatch(`hl.dsp.workspace.toggle_special(${luaString(trimWsName(name))})`);
    }

    function cycleSpecialWorkspace(direction: string): void {
        if (!hyprlandSession)
            return;

        const openSpecials = workspaces.values.filter(w => isSpecialWorkspace(w) && w.lastIpcObject.windows > 0);

        if (openSpecials.length === 0)
            return;

        const activeSpecial = focusedSpecialWorkspace?.address;

        if (!activeSpecial) {
            if (lastSpecialWorkspace && lastSpecialWorkspace.lastIpcObject.windows > 0) {
                focusWorkspace(lastSpecialWorkspace.name);
                return;
            }

            focusWorkspace(openSpecials[0].name);
            return;
        }

        const currentIndex = openSpecials.findIndex(w => w.address === activeSpecial);
        let nextIndex = 0;

        if (currentIndex !== -1) {
            if (direction === "next")
                nextIndex = (currentIndex + 1) % openSpecials.length;
            else
                nextIndex = (currentIndex - 1 + openSpecials.length) % openSpecials.length;
        }

        focusWorkspace(openSpecials[nextIndex].name);
    }

    function monitorFor(screen: ShellScreen): HyprlandMonitor {
        return hyprlandSession ? Hyprland.monitorFor(screen) : null;
    }

    function trimWsName(name: string): string {
        return name.startsWith("special:") ? name.slice("special:".length) : name;
    }

    function toplevelsForWs(ws: string, ignoredTags = []): list<HyprlandToplevel> {
        return hyprlandSession && ws ? toplevels.values.filter(t => t.workspace?.address === ws && !isToplevelIgnored(t, ignoredTags)) : [];
    }

    function isToplevelIgnored(toplevel: HyprlandToplevel, ignoredTags = []): bool {
        const ipc = toplevel?.lastIpcObject;
        if (!ipc?.class || !ipc.mapped)
            return true;

        return ipc.tags?.some(tag => ignoredTags.includes(tag.replace(/\*$/, ""))) ?? false;
    }

    function reloadDynamicConfs(): void {
        if (!hyprlandSession)
            return;
        extras.batchMessage(['eval hl.bind("Caps_Lock", hl.dsp.global("caelestia:refreshDevices"), { locked = true, non_consuming = true, ignore_mods = true, release = true })', 'eval hl.bind("Num_Lock", hl.dsp.global("caelestia:refreshDevices"), { locked = true, non_consuming = true, ignore_mods = true, release = true })', 'eval hl.bind("code:66", hl.dsp.global("caelestia:refreshDevices"), { locked = true, non_consuming = true, ignore_mods = true, release = true })']);
    }

    onFocusedSpecialWorkspaceChanged: {
        if (focusedSpecialWorkspace)
            lastSpecialWorkspace = focusedSpecialWorkspace;
    }
    Component.onCompleted: reloadDynamicConfs()

    Connections {
        function onRawEvent(event: HyprlandEvent): void {
            const n = event.name;
            if (n.endsWith("v2"))
                return;

            if (n === "configreloaded") {
                root.configReloaded();
                root.reloadDynamicConfs();
            } else if (["workspace", "moveworkspace", "activespecial", "focusedmon"].includes(n)) {
                Hyprland.refreshWorkspaces();
                Hyprland.refreshMonitors();
            } else if (["openwindow", "closewindow", "movewindow"].includes(n)) {
                Hyprland.refreshToplevels();
                Hyprland.refreshWorkspaces();
            } else if (n.includes("mon")) {
                Hyprland.refreshMonitors();
            } else if (n.includes("workspace")) {
                Hyprland.refreshWorkspaces();
            } else if (n.includes("window") || n.includes("group") || ["pin", "fullscreen", "changefloatingmode", "minimize"].includes(n)) {
                Hyprland.refreshToplevels();
            }
        }

        target: root.hyprlandSession ? Hyprland : null
    }

    FileView {
        id: kbLayoutFile

        path: Quickshell.env("CAELESTIA_XKB_RULES_PATH") || "/usr/share/X11/xkb/rules/base.lst"
        onLoaded: {
            const layoutMatch = text().match(/! layout\n([\s\S]*?)\n\n/);
            if (layoutMatch) {
                const lines = layoutMatch[1].split("\n");
                for (const line of lines) {
                    if (!line.trim() || line.trim().startsWith("!"))
                        continue;

                    const match = line.match(/^\s*([a-z]{2,})\s+([a-zA-Z() ]+)$/);
                    if (match)
                        root.kbMap.set(match[2], match[1]);
                }
            }

            const variantMatch = text().match(/! variant\n([\s\S]*?)\n\n/);
            if (variantMatch) {
                const lines = variantMatch[1].split("\n");
                for (const line of lines) {
                    if (!line.trim() || line.trim().startsWith("!"))
                        continue;

                    const match = line.match(/^\s*([a-zA-Z0-9_-]+)\s+([a-z]{2,}): (.+)$/);
                    if (match)
                        root.kbMap.set(match[3], match[2]);
                }
            }
        }
    }

    IpcHandler {
        function refreshDevices(): void {
            extras.refreshDevices();
        }

        function cycleSpecialWorkspace(direction: string): void {
            root.cycleSpecialWorkspace(direction);
        }

        function listSpecialWorkspaces(): string {
            return root.workspaces.values.filter(w => root.isSpecialWorkspace(w) && w.lastIpcObject.windows > 0).map(w => w.name).join("\n");
        }

        target: "hypr"
    }

    Loader {
        active: root.hyprlandSession

        sourceComponent: CustomShortcut {
            name: "refreshDevices"
            description: "Reload devices"
            onPressed: root.extras.refreshDevices()
            onReleased: root.extras.refreshDevices()
        }
    }

    Loader {
        id: extrasLoader

        active: root.hyprlandSession
        sourceComponent: HyprExtras {}
    }

    QtObject {
        id: inactiveExtras

        readonly property var options: ({})
        readonly property var devices: ({
                keyboards: []
            })

        function message(_message: string): void {}
        function batchMessage(_messages: list<string>): void {}
        function applyOptions(_options: var): void {}
        function refreshOptions(): void {}
        function refreshDevices(): void {}
    }
}
