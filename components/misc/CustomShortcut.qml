pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: root

    property string name
    property string description
    readonly property bool hyprlandSession: !Quickshell.env("NIRI_SOCKET")

    signal pressed()
    signal released()

    LazyLoader {
        active: root.hyprlandSession
        component: Component {
            GlobalShortcut {
                appid: "caelestia"
                name: root.name
                description: root.description

                onPressed: root.pressed()
                onReleased: root.released()
            }
        }
    }

    IpcHandler {
        enabled: !root.hyprlandSession
        target: `shortcut_${root.name}`

        function press(): void {
            root.pressed();
        }

        function release(): void {
            root.released();
        }
    }
}
