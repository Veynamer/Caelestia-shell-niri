pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

// Adapted from AyushKr2003/niri-caelestia-shell's NiriThing (GPL-3.0).
Item {
    id: root

    required property ScreenState screenState

    readonly property var activeWorkspace: Niri.workspaces.find(w => w.output === screenState.modelData.name && w.active) ?? null
    readonly property var client: Niri.windows.find(w => w.id === activeWorkspace?.activeWindowId) ?? null
    readonly property bool canControl: Niri.connected && client !== null
    readonly property var workspaceIds: [...Niri.workspaces].sort((a, b) => (a.output ?? "").localeCompare(b.output ?? "") || a.index - b.index).map(w => w.id)

    implicitWidth: 720
    implicitHeight: content.implicitHeight + Tokens.padding.large * 2

    function runAction(action: string): void {
        if (!canControl)
            return;
        const id = client.id;
        if (action === "shortcuts") {
            // Release the layer's exclusive keyboard focus before focusing the app.
            screenState.dashboard = false;
            Qt.callLater(() => Niri.windowAction(action, id));
        } else {
            Niri.windowAction(action, id);
        }
    }

    function moveToWorkspace(id: string): void {
        if (!canControl || !Niri.workspaceById(id) || id === client.workspaceId)
            return;
        Niri.moveWindowToWorkspace(client.id, id, false);
    }

    ColumnLayout {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Window controls")
                    font: Tokens.font.title.medium
                }

                StyledText {
                    Layout.fillWidth: true
                    text: !Niri.connected ? Tr.tr("Niri is disconnected") : root.client ? (root.client.title || root.client.appId || Tr.tr("Untitled window")) : Tr.tr("No active window on this output")
                    elide: Text.ElideRight
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            IconTextButton {
                icon: "overview"
                text: Tr.tr("Overview")
                type: ButtonBase.Tonal
                disabled: !Niri.connected
                onClicked: {
                    if (!Niri.connected)
                        return;
                    root.screenState.dashboard = false;
                    Qt.callLater(() => Niri.toggleOverview());
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 3
            rowSpacing: Tokens.spacing.small
            columnSpacing: Tokens.spacing.small

            ActionButton {
                icon: "fullscreen"
                text: Tr.tr("Fullscreen")
                action: "fullscreen"
            }

            ActionButton {
                icon: "fullscreen_exit"
                text: Tr.tr("Fake fullscreen")
                action: "windowedFullscreen"
            }

            ActionButton {
                icon: "center_focus_strong"
                text: Tr.tr("Center window")
                action: "center"
            }

            ActionButton {
                icon: "block"
                text: Tr.tr("Toggle shortcut inhibition")
                action: "shortcuts"
            }

            ActionButton {
                Layout.columnSpan: 2
                icon: "photo_camera"
                text: Tr.tr("Screenshot window")
                action: "screenshot"
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Shortcut inhibition applies only to apps that request it. This action closes the dashboard.")
            wrapMode: Text.WordWrap
            color: Colours.palette.m3onSurfaceVariant
        }

        StyledText {
            text: Tr.tr("Move window to workspace")
            font: Tokens.font.title.small
        }

        Flickable {
            Layout.fillWidth: true
            implicitHeight: Math.min(workspaceGrid.implicitHeight, 200)
            contentWidth: width
            contentHeight: workspaceGrid.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            GridLayout {
                id: workspaceGrid

                width: parent.width
                columns: 4
                rowSpacing: Tokens.spacing.small
                columnSpacing: Tokens.spacing.small

                Repeater {
                    model: ScriptModel {
                        values: root.workspaceIds
                    }

                    delegate: TextButton {
                        required property string modelData
                        readonly property var workspace: Niri.workspaceById(modelData)

                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        type: ButtonBase.Tonal
                        checked: modelData === root.client?.workspaceId
                        disabled: !root.canControl || !workspace || checked
                        text: (workspace?.output ? workspace.output + " · " : "") + (workspace?.name || String(workspace?.index ?? ""))
                        label.elide: Text.ElideRight
                        label.width: Math.max(0, width - horizontalPadding * 2)
                        onClicked: root.moveToWorkspace(modelData)
                    }
                }
            }
        }
    }

    component ActionButton: StyledRect {
        id: button

        required property string icon
        required property string text
        required property string action

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitWidth: 180
        implicitHeight: 92
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainer
        opacity: root.canControl ? 1 : 0.5

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            spacing: Tokens.spacing.small

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: button.icon
                fontStyle: Tokens.font.icon.large
                color: Colours.palette.m3primary
            }

            StyledText {
                Layout.fillWidth: true
                text: button.text
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        StateLayer {
            disabled: !root.canControl
            onClicked: root.runAction(button.action)
        }
    }
}
