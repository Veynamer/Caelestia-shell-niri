pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.components
import qs.modules.nexus.common

PageBase {
    id: root
    title: Tr.tr("Updates")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.small

        RowButton {
            objectName: "pacmanUpdateControl"
            first: true
            icon: "terminal"
            text: Tr.tr("System packages — pacman")
            subtext: Tr.tr("Open sudo pacman -Syu in terminal")
            onClicked: PackageUpdates.pacman()
        }
        RowButton {
            objectName: "paruCheckControl"
            last: true
            icon: "refresh"
            text: PackageUpdates.busy && PackageUpdates.action === "aur" ? Tr.tr("Checking…") : Tr.tr("Check AUR updates — paru")
            subtext: Tr.tr("Show available package versions here")
            disabled: PackageUpdates.busy
            onClicked: PackageUpdates.checkAur()
        }
        StatusText {
            text: PackageUpdates.aurError || PackageUpdates.aurWarning || (PackageUpdates.aurChecked
                ? PackageUpdates.aur.length ? Tr.tr("AUR updates: %1").arg(PackageUpdates.aur.length) : Tr.tr("AUR packages are up to date") : "")
        }
        Repeater {
            model: PackageUpdates.aur
            delegate: InfoRow {
                required property var modelData
                required property int index
                first: index === 0
                last: index === PackageUpdates.aur.length - 1
                label: modelData.name
                value: `${modelData.current} → ${modelData.available}`
            }
        }

        SectionHeader { text: Tr.tr("Flatpak") }
        RowButton {
            objectName: "flatpakCheckControl"
            first: true
            last: true
            icon: "refresh"
            text: PackageUpdates.busy && PackageUpdates.action === "flatpak" ? Tr.tr("Checking…") : Tr.tr("Check Flatpak updates")
            subtext: Tr.tr("Applications and runtimes, including Flathub")
            disabled: PackageUpdates.busy
            onClicked: PackageUpdates.checkFlatpak()
        }
        StatusText {
            text: PackageUpdates.updating ? Tr.tr("Updating Flatpak packages…")
                : PackageUpdates.flatpakError || (PackageUpdates.flatpakMessage
                    ? Tr.tr("Updated packages: %1").arg(PackageUpdates.flatpakMessage)
                    : PackageUpdates.flatpakChecked ? PackageUpdates.flatpaks.length
                        ? Tr.tr("Flatpak updates: %1").arg(PackageUpdates.flatpaks.length)
                        : Tr.tr("Flatpak packages are up to date") : "")
        }
        StatusText { text: PackageUpdates.flatpakWarning }
        RowButton {
            objectName: "flatpakUpdateAllControl"
            visible: PackageUpdates.flatpaks.length > 0
            first: true
            last: true
            icon: "system_update"
            text: Tr.tr("Update all listed Flatpak packages")
            disabled: PackageUpdates.busy
            onClicked: PackageUpdates.updateAllFlatpaks()
        }
        Repeater {
            model: PackageUpdates.flatpaks
            delegate: RowButton {
                required property var modelData
                objectName: `flatpakUpdate-${modelData.scope}-${modelData.ref}`
                first: true
                last: true
                icon: "download"
                text: modelData.name
                label.textFormat: Text.PlainText
                subLabel.textFormat: Text.PlainText
                subtext: `${modelData.current} → ${modelData.available}${modelData.current === modelData.available ? ` (${modelData.currentCommit} → ${modelData.availableCommit})` : ""} · ${modelData.origin} · ${modelData.scope}\n${modelData.ref}`
                subLabel.elide: Text.ElideNone
                subLabel.wrapMode: Text.WrapAnywhere
                trailingIcon: "upgrade"
                disabled: PackageUpdates.busy
                onClicked: PackageUpdates.updateFlatpak(modelData)
            }
        }
    }

    component StatusText: StyledText {
        Layout.fillWidth: true
        visible: !!text
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        font: Tokens.font.body.small
    }
}
