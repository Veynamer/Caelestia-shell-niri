import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Niri preferences")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Changes are applied after validation. Only edited settings override your config; application-specific rules can take precedence.")
            wrapMode: Text.Wrap
            font: Tokens.font.body.small
        }

        InfoRow {
            first: true
            last: true
            label: Tr.tr("Active niri configuration")
            value: NiriPreferences.configPath
        }

        ColumnLayout {
            Layout.fillWidth: true
            enabled: NiriPreferences.ready && !NiriPreferences.busy
            spacing: Tokens.spacing.small
            opacity: enabled ? 1 : 0.5

            SectionHeader {
                first: true
                text: Tr.tr("Window appearance")
            }

            ToggleRow {
                objectName: "niriBorderControl"
                first: true
                text: Tr.tr("Window borders")
                subtext: Tr.tr("Niri window outlines; separate from the desktop frame")
                checked: NiriPreferences.values.borderEnabled ?? true
                onToggled: NiriPreferences.edit("borderEnabled", checked)
            }

            StepperRow {
                objectName: "niriBorderWidthControl"
                last: true
                label: Tr.tr("Border width (px)")
                from: 0
                to: 12
                value: NiriPreferences.values.borderWidth ?? 1
                onMoved: (v) => {
                    return NiriPreferences.edit("borderWidth", v);
                }
            }

            StepperRow {
                objectName: "niriOpacityControl"
                first: true
                last: true
                label: Tr.tr("Application opacity (%)")
                subtext: Tr.tr("100 = fully opaque; does not change shell panels")
                from: 20
                to: 100
                stepSize: 5
                value: NiriPreferences.values.opacity ?? 100
                onMoved: (v) => {
                    return NiriPreferences.edit("opacity", v);
                }
            }

            StepperRow {
                objectName: "niriRoundingControl"
                first: true
                last: true
                label: Tr.tr("Window corner radius (px)")
                subtext: Tr.tr("0 = square corners")
                from: 0
                to: 60
                value: NiriPreferences.values.cornerRadius ?? 15
                onMoved: (v) => {
                    return NiriPreferences.edit("cornerRadius", v);
                }
            }

            SectionHeader {
                text: Tr.tr("Blur")
            }

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Native blur does not work with OpenGL below version 3.0. Blur is visible through transparent parts of applications.")
                wrapMode: Text.Wrap
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }

            ToggleRow {
                objectName: "niriBlurControl"
                first: true
                text: Tr.tr("Blur behind application windows")
                checked: NiriPreferences.values.blurEnabled ?? false
                onToggled: NiriPreferences.edit("blurEnabled", checked)
            }

            StepperRow {
                objectName: "niriBlurPassesControl"
                label: Tr.tr("Blur passes")
                subtext: Tr.tr("More passes increase GPU usage")
                from: 1
                to: 5
                value: NiriPreferences.values.blurPasses ?? 3
                onMoved: (v) => {
                    return NiriPreferences.edit("blurPasses", v);
                }
            }

            StepperRow {
                objectName: "niriBlurOffsetControl"
                last: true
                label: Tr.tr("Blur offset")
                subtext: Tr.tr("Increase first to strengthen blur without adding passes")
                from: 1
                to: 10
                value: NiriPreferences.values.blurOffset ?? 3
                onMoved: (v) => {
                    return NiriPreferences.edit("blurOffset", v);
                }
            }

            SectionHeader {
                text: Tr.tr("Animations")
            }

            StepperRow {
                objectName: "niriAnimationSpeedControl"
                first: true
                last: true
                label: Tr.tr("Animation speed (%)")
                subtext: Tr.tr("100 = normal; higher values make niri animations faster")
                from: 25
                to: 300
                stepSize: 25
                value: NiriPreferences.values.animationSpeed ?? 100
                onMoved: (v) => {
                    return NiriPreferences.edit("animationSpeed", v);
                }
            }

            SectionHeader {
                text: Tr.tr("Workspace overview")
            }

            ToggleRow {
                objectName: "niriOverviewWallpaperControl"
                first: true
                text: Tr.tr("Wallpaper behind workspaces")
                subtext: Tr.tr("Also visible between workspaces; follows the current wallpaper")
                checked: NiriPreferences.values.overviewWallpaper ?? false
                onToggled: NiriPreferences.edit("overviewWallpaper", checked)
            }

            ToggleRow {
                objectName: "niriOverviewBlurControl"
                last: true
                text: Tr.tr("Blur overview wallpaper")
                subtext: Tr.tr("Shell effect; desktop wallpaper remains unchanged")
                checked: NiriPreferences.values.overviewBlur ?? false
                onToggled: NiriPreferences.edit("overviewBlur", checked)
            }

        }

        StyledText {
            Layout.fillWidth: true
            visible: NiriPreferences.overridden
            text: Tr.tr("Some preferences are overridden by later rules in your niri configuration.")
            wrapMode: Text.Wrap
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
        }
        RowButton {
            objectName: "niriApplyControl"
            first: true
            last: true
            icon: "check"
            text: NiriPreferences.busy ? Tr.tr("Applying…") : Tr.tr("Apply preferences")
            disabled: !NiriPreferences.ready || NiriPreferences.busy || !NiriPreferences.dirty
            onClicked: NiriPreferences.apply()
        }

        RowButton {
            objectName: "niriResetControl"
            first: true
            last: true
            icon: "restart_alt"
            text: Tr.tr("Use personal config defaults")
            subtext: Tr.tr("Remove all Nexus niri appearance overrides")
            disabled: !NiriPreferences.ready || NiriPreferences.busy
            onClicked: NiriPreferences.reset()
        }

        StyledText {
            Layout.fillWidth: true
            visible: !!text
            text: NiriPreferences.error || (NiriPreferences.message === "Preferences applied" ? Tr.tr("Preferences applied") : NiriPreferences.message === "Using personal config defaults" ? Tr.tr("Using personal config defaults") : "")
            wrapMode: Text.Wrap
            font: Tokens.font.body.small
        }

        RowButton {
            first: true
            last: true
            icon: "refresh"
            text: Tr.tr("Reload values from config")
            subtext: Tr.tr("Discard unapplied edits and read your configuration again")
            disabled: NiriPreferences.busy
            onClicked: NiriPreferences.refresh()
        }

    }

}
