pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property var values: ({})
    property var patch: ({})
    property bool ready: false
    property bool integrated: false
    property bool overridden: false
    property string configPath
    property string error
    property string message
    readonly property bool busy: worker.running
    readonly property bool dirty: Object.keys(patch).length > 0
    readonly property var applied: {
        try {
            return JSON.parse(settings.text());
        } catch (_) {
            return {};
        }
    }
    readonly property bool overviewWallpaper: integrated && applied.overviewWallpaper === true
    readonly property bool overviewBlur: applied.overviewBlur === true
    property string action: "read"
    property string output
    property string errors

    function edit(key: string, value: var): void {
        values = Object.assign({}, values, { [key]: value });
        patch = Object.assign({}, patch, { [key]: value });
        message = "";
    }

    function run(request: string): void {
        if (busy)
            return;
        action = request;
        output = "";
        errors = "";
        error = "";
        message = "";
        worker.command = ["nice", "-n", "10", "python3", Quickshell.shellPath("assets/niri-preferences.py"), request, JSON.stringify(patch)];
        worker.running = true;
    }

    function refresh(): void { run("read"); }
    function apply(): void { run("apply"); }
    function reset(): void { run("reset"); }

    Component.onCompleted: refresh()

    FileView {
        id: settings
        path: `${Paths.config}/niri-preferences.json`
        preload: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
    }

    Process {
        id: worker
        stdout: StdioCollector { onStreamFinished: root.output = text }
        stderr: StdioCollector { onStreamFinished: root.errors = text }
        onExited: (code, status) => {
            try {
                const result = JSON.parse(root.output);
                if (code !== 0 || result.error) {
                    root.error = result.error || root.errors || "Unable to read niri preferences";
                    return;
                }
                root.values = result.values;
                root.configPath = result.configPath;
                root.integrated = result.integrated;
                root.overridden = result.overridden;
                root.patch = ({});
                root.ready = true;
                root.message = result.message || "";
                settings.reload();
            } catch (e) {
                root.error = root.errors || `Unable to read niri preferences: ${e}`;
            }
        }
    }
}
