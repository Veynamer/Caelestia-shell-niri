pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Caelestia
import Caelestia.Components
import Caelestia.Config
import qs.components
import qs.services

ClipRect {
    id: root

    required property ShellScreen screen
    required property bool fullscreen

    readonly property var output: Compositor.outputForScreen(screen)
    readonly property bool onSpecial: !!Compositor.specialWorkspaceFor(screen)
    readonly property var activeWorkspace: Compositor.activeWorkspaceFor(screen)
    readonly property string activeWsAddress: activeWorkspace?.id ?? ""
    readonly property int activeWsIdx: activeWsAddress ? workspaceIndex(activeWsAddress) : -1
    readonly property int shown: Math.max(1, Config.bar.workspaces.shown)

    readonly property var wsObjects: Compositor.workspacesForScreen(screen, Config.bar.workspaces.showUnoccupied, Config.bar.workspaces.perMonitor, GlobalConfig.bar.workspaces.ignoredTags, shown)
    readonly property var wsAddresses: wsObjects.map(workspace => workspace.id)

    readonly property var workspaces: {
        CUtils.dependency(workspaces.itemsDirty);
        return wsAddresses.map(ws => workspaces.itemAtIndex(workspaceIndex(ws)));
    }

    // Only relevant for when showUnoccupied is true
    property real blur: onSpecial ? 1 : 0

    function workspaceIndex(ws: string): int {
        return wsAddresses.indexOf(ws);
    }

    function activateWindowAt(x: real, y: real): bool {
        const workspace = workspaces.itemAt(x, y) as Workspace;
        if (!Compositor.usingNiri || !workspace)
            return false;

        const point = workspace.mapFromItem(workspaces, x, y);
        const icon = workspace.windowIconAt(point.x, point.y) as MaterialIcon;
        if (!icon?.window?.id)
            return false;

        Compositor.focusWindow(icon.window);
        return true;
    }

    implicitWidth: Tokens.sizes.bar.innerWidth
    implicitHeight: workspaces.layoutHeight + workspaces.anchors.margins * 2

    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.full

    Item {
        anchors.fill: parent
        scale: root.onSpecial ? 0.8 : 1
        opacity: root.onSpecial ? 0.5 : 1
        visible: !root.fullscreen

        layer.enabled: root.blur > 0
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: root.blur
            blurMax: 32
        }

        Loader {
            asynchronous: true
            opacity: Config.bar.workspaces.occupiedBg ? 1 : 0
            active: opacity > 0

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall

            sourceComponent: OccupiedBg {
                workspaces: root.workspaces
                wsSpacing: workspaces.spacing
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        LazyListView {
            id: workspaces

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.extraSmall
            implicitHeight: contentHeight

            spacing: Tokens.spacing.extraSmall
            removeDuration: Tokens.anim.durations.expressiveDefaultEffects

            model: ScriptModel {
                // IPC snapshots replace objects even when the workspace is unchanged.
                values: root.wsAddresses
            }

            delegate: Workspace {
                activeWsAddress: root.activeWsAddress
                workspace: root.wsObjects.find(workspace => workspace.id === ws) ?? null
                ws: String(modelData)
                monitor: root.output

                displayType: Config.bar.workspaces.displayType
                showWindows: Config.bar.workspaces.showWindows
                iconRules: GlobalConfig.bar.workspaces.workspaceIcons
                activeLabel: Config.bar.workspaces.activeLabel
                occupiedLabel: Config.bar.workspaces.occupiedLabel
                label: Config.bar.workspaces.label
            }
        }

        Loader {
            asynchronous: true
            opacity: Config.bar.workspaces.showUnoccupied ? 0 : 1
            active: opacity > 0

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall

            sourceComponent: GapMarkers {
                workspaces: root.workspaces
                wsSpacing: workspaces.spacing
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        Loader {
            asynchronous: true
            anchors.left: workspaces.left
            anchors.right: workspaces.right
            active: Config.bar.workspaces.activeIndicator

            sourceComponent: ActiveIndicator {
                activeWs: {
                    CUtils.dependency(workspaces.itemsDirty);
                    return workspaces.itemAtIndex(root.activeWsIdx) as Workspace;
                }
                mask: workspaces
            }
        }

        MouseArea {
            anchors.fill: workspaces
            cursorShape: Qt.PointingHandCursor
            onClicked: event => {
                if (root.activateWindowAt(event.x, event.y))
                    return;

                const ws = (workspaces.itemAt(event.x, event.y) as Workspace)?.ws;
                if (!ws)
                    return;
                if (Compositor.focusedWorkspace?.id !== ws)
                    Compositor.focusWorkspaceById(ws);
                else if (Compositor.supportsSpecialWorkspaces)
                    Compositor.toggleSpecial("special");
            }
        }

        Behavior on scale {
            Anim {}
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    Loader {
        id: specialWs

        anchors.fill: parent

        asynchronous: true
        active: Compositor.supportsSpecialWorkspaces && opacity > 0
        opacity: root.onSpecial ? 1 : 0

        sourceComponent: Item {
            StyledRect {
                anchors.fill: parent
                radius: Tokens.rounding.full
                color: Qt.alpha(Colours.palette.m3scrim, Colours.light ? 0 : 0.2)
            }

            SpecialWorkspaces {
                anchors.fill: parent
                anchors.margins: Tokens.padding.extraSmall
                screen: root.screen

                scale: 0.5
                Component.onCompleted: scale = Qt.binding(() => root.onSpecial ? 1 : 0.5)

                Behavior on scale {
                    Anim {}
                }
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    Behavior on blur {
        Anim {
            type: Anim.StandardSmall
        }
    }

    Behavior on implicitHeight {
        Anim {}
    }
}
