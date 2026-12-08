import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    title: Tr.tr("Plugins")
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.small
        InfoRow {
            first: true
            last: true
            label: Tr.tr("Third-party extensions")
            subtext: Tr.tr("This shell does not yet provide a third-party plugin loader or plugin store. Native modules below are bundled dependencies managed with the shell package.")
        }
        SectionHeader {
            text: Tr.tr("Bundled native modules")
        }
        Repeater {
            model: ["Caelestia", "Settings", "Components", "Config", "State", "Models", "Services", "Blobs", "Images", "I18n", "Multimedia", "Shaders"]
            InfoRow {
                required property string modelData
                first: true
                last: true
                label: modelData === "Caelestia" ? modelData : `Caelestia.${modelData}`
                value: Tr.tr("Bundled")
            }
        }
    }
}
