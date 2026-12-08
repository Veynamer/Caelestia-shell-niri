import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.launcher.services as Launcher
import qs.modules.nexus.common

PageBase {
    id: root
    title: Tr.tr("Colours")
    isSubPage: true
    property string errorText
    function apply(args: var): void {
        if (applyProcess.running)
            return;
        errorText = "";
        applyProcess.command = [...Wallpapers.colourCommand, "scheme", "set", ...args];
        applyProcess.running = true;
    }
    property Process worker: Process {
        id: applyProcess
        stderr: StdioCollector {
            onStreamFinished: root.errorText = text.trim()
        }
        onExited: (code, status) => {
            if (code !== 0 && !root.errorText)
                root.errorText = Tr.tr("Unable to apply colour scheme");
        }
    }
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.small
        InfoRow {
            first: true
            last: true
            label: Tr.tr("Current scheme")
            value: `${Colours.scheme} ${Colours.flavour}`
        }
        ToggleRow {
            first: true
            last: true
            text: Tr.tr("Dark theme")
            checked: !Colours.light
            enabled: !applyProcess.running
            onToggled: root.apply(["-m", checked ? "dark" : "light"])
        }
        InfoRow {
            visible: !!root.errorText
            label: Tr.tr("Error")
            subtext: root.errorText
        }
        SectionHeader {
            text: Tr.tr("Colour schemes")
        }
        Repeater {
            model: Launcher.Schemes.list
            RowButton {
                required property var modelData
                first: true
                last: true
                icon: "palette"
                text: `${modelData.name} / ${modelData.flavour}`
                disabled: applyProcess.running
                onClicked: root.apply(["-n", modelData.name, "-f", modelData.flavour])
            }
        }
        SectionHeader {
            text: Tr.tr("Material palette variant")
        }
        Repeater {
            model: Launcher.M3Variants.list
            RowButton {
                required property var modelData
                first: true
                last: true
                icon: modelData.icon
                text: modelData.name
                subtext: modelData.description
                disabled: applyProcess.running
                onClicked: root.apply(["-n", "dynamic", "-v", modelData.variant])
            }
        }
    }
}
