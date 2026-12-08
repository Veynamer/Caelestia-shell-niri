pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config

Singleton {
    id: root

    property var aur: []
    property var flatpaks: []
    property bool aurChecked: false
    property bool flatpakChecked: false
    property string aurError
    property string flatpakError
    property string aurWarning
    property string flatpakWarning
    property string flatpakMessage
    property string action
    property string output
    property string errors
    readonly property bool busy: worker.running
    readonly property bool updating: busy && action === "update-flatpak"

    function pacman(): void {
        Quickshell.execDetached([...GlobalConfig.general.apps.terminal, Quickshell.shellPath("assets/wrap_term_launch.sh"), "sudo", "pacman", "-Syu"]);
    }

    function run(request: string, selection: var): void {
        if (busy)
            return;
        action = request;
        output = "";
        errors = "";
        if (request === "aur") {
            aurError = "";
            aurWarning = "";
            aurChecked = false;
            aur = [];
        } else {
            flatpakError = "";
            flatpakWarning = "";
            flatpakMessage = "";
            flatpakChecked = false;
        }
        worker.command = ["nice", "-n", "10", "python3", Quickshell.shellPath("assets/package-updates.py"), request, JSON.stringify(selection || [])];
        worker.running = true;
    }

    function checkAur(): void { run("aur", []); }
    function checkFlatpak(): void { run("flatpak", []); }
    function updateFlatpak(item: var): void {
        if (!item || !flatpaks.some(entry => entry.ref === item.ref && entry.scope === item.scope))
            return;
        run("update-flatpak", [{ref: item.ref, scope: item.scope}]);
    }
    function updateAllFlatpaks(): void {
        if (flatpaks.length)
            run("update-flatpak", flatpaks.map(item => ({ref: item.ref, scope: item.scope})));
    }

    Process {
        id: worker
        stdout: StdioCollector { onStreamFinished: root.output = text }
        stderr: StdioCollector { onStreamFinished: root.errors = text }
        onExited: (code, status) => {
            const aur = root.action === "aur";
            try {
                const data = JSON.parse(root.output);
                const error = data.error || (code !== 0 ? root.errors || "Update operation failed" : "");
                if (aur) {
                    root.aurError = error;
                    root.aurWarning = data.warning || "";
                    root.aur = data.updates || [];
                    root.aurChecked = !error;
                } else {
                    root.flatpakError = error;
                    root.flatpakWarning = data.warning || "";
                    if (data.updates !== undefined)
                        root.flatpaks = data.updates;
                    root.flatpakChecked = !error;
                    if (root.action === "update-flatpak" && !error)
                        root.flatpakMessage = `${data.completed || 0}`;
                }
            } catch (e) {
                if (aur)
                    root.aurError = root.errors || String(e);
                else
                    root.flatpakError = root.errors || String(e);
            }
        }
    }
}
