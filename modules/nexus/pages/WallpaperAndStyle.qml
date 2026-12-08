pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.widgets
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Wallpaper & style")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        ClipRect {
            id: wallWrapper

            Layout.alignment: Qt.AlignHCenter
            implicitWidth: {
                const screen = root.nState.screen;
                return implicitHeight / screen.height * screen.width;
            }
            implicitHeight: {
                const screen = root.nState.screen;
                const cWidth = root.cappedWidth;
                return Math.min(Math.round(cWidth * 0.4), cWidth / screen.width * screen.height);
            }

            color: Colours.tPalette.m3surfaceContainer
            radius: Tokens.rounding.large

            Loader {
                anchors.centerIn: parent
                opacity: Config.background.wallpaperEnabled ? 0 : 1
                active: opacity > 0

                sourceComponent: ColumnLayout {
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "hide_image"
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("Wallpaper disabled")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.large
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }

            WallpaperImpl {
                anchors.fill: parent
                opacity: Config.background.wallpaperEnabled ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }
        }

        ButtonRow {
            Layout.alignment: Qt.AlignHCenter
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: "wallpaper"
                text: Tr.tr("Wallpapers")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                disabled: !Config.background.wallpaperEnabled
                onClicked: root.nState.openSubPage(1) // Wallpaper page
            }

            IconTextButton {
                icon: "palette"
                text: Tr.tr("Colours")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                onClicked: root.nState.openSubPage(3) // Colours page
            }
        }

        ToggleRow {
            first: true
            text: Tr.tr("Display wallpaper")
            checked: Config.background.wallpaperEnabled
            onToggled: GlobalConfig.background.wallpaperEnabled = checked
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            text: Tr.tr("Transparency")
            // TRANSLATORS: %1/%2 = opacity values from 0 to 1 for the base surface and layered surfaces
            subtext: Tr.tr("Base %1, layers %2").arg(Colours.transparency.base).arg(Colours.transparency.layers)
            checked: Colours.transparency.enabled
            onToggled: GlobalConfig.appearance.transparency.enabled = checked
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            last: true
            text: Tr.tr("Dark theme")
            checked: !Colours.light
            onToggled: Colours.setMode(checked ? "dark" : "light")
        }

        ToggleRow {
            first: true
            last: true
            text: Tr.tr("Desktop border")
            objectName: "desktopBorderControl"
            subtext: Tr.tr("Frame the desktop; when disabled, only the bar keeps its curved ends")
            checked: Config.border.enabled
            onToggled: GlobalConfig.border.enabled = checked
        }

        NavRow {
            objectName: "niriPreferencesNavigation"
            visible: Compositor.usingNiri
            first: true
            last: true
            icon: "tune"
            text: Tr.tr("Niri preferences")
            subtext: Tr.tr("Window borders, opacity, blur, animations and overview")
            onClicked: root.nState.openSubPage(4)
        }

        StepperRow {
            objectName: "interfaceScaleSelector"
            first: true
            last: true
            label: Tr.tr("Interface scale (%)")
            subtext: Tr.tr("Panel sizes, text and spacing; 100% is the default")
            from: 75
            to: 150
            stepSize: 5
            value: Math.round(InterfaceScale.value * 100)
            onMoved: v => InterfaceScale.setPercent(v)
        }

        SelectRow {
            objectName: "shaderQualitySelector"
            menuOnTop: true
            first: true
            last: true
            label: Tr.tr("Shader quality")
            subtext: Tr.tr("Effect resolution only; text stays sharp")
            menuItems: [ultraQuality, balancedQuality, performanceQuality]
            active: menuItems.find(item => item.value === GlobalConfig.appearance.shaderQuality) ?? ultraQuality
            onSelected: item => GlobalConfig.appearance.shaderQuality = item.value

            MenuItem {
                id: ultraQuality
                text: Tr.tr("Ultra sharp (100%)")
                value: ShaderQuality.Ultra
                icon: "high_quality"
            }

            MenuItem {
                id: balancedQuality
                text: Tr.tr("Balanced (75%)")
                value: ShaderQuality.Balanced
                icon: "balance"
            }

            MenuItem {
                id: performanceQuality
                text: Tr.tr("Performance (50%)")
                value: ShaderQuality.Performance
                icon: "speed"
            }
        }
    }
}
