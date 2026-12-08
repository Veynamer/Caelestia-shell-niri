import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root
    title: Tr.tr("Power & locking")
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.cappedWidth
        spacing: Tokens.spacing.small
        ToggleRow {
            objectName: "lockEnabledControl"
            first: true
            last: true
            text: Tr.tr("Enable lock screen")
            subtext: Tr.tr("Applies to automatic locking and lock shortcuts; does not unlock an already locked session")
            checked: PowerSettings.lockEnabled
            onToggled: PowerSettings.setLockEnabled(checked)
        }
        StepperRow {
            objectName: "lockTimeoutControl"
            first: true
            last: true
            label: Tr.tr("Lock after inactivity (minutes)")
            subtext: Tr.tr("0 = never; requires lock screen to be enabled")
            from: 0
            to: 240
            value: PowerSettings.minutes("lock")
            onMoved: v => PowerSettings.setMinutes("lock", v)
        }
        StepperRow {
            objectName: "displayTimeoutControl"
            first: true
            last: true
            label: Tr.tr("Turn off displays after inactivity (minutes)")
            subtext: Tr.tr("0 = never")
            from: 0
            to: 240
            value: PowerSettings.minutes("display")
            onMoved: v => PowerSettings.setMinutes("display", v)
        }
        StepperRow {
            objectName: "sleepTimeoutControl"
            first: true
            last: true
            label: Tr.tr("Sleep after inactivity (minutes)")
            subtext: Tr.tr("0 = never; keeps an existing sleep action")
            from: 0
            to: 240
            value: PowerSettings.minutes("sleep")
            onMoved: v => PowerSettings.setMinutes("sleep", v)
        }
        ToggleRow {
            first: true
            last: true
            text: Tr.tr("Lock before sleep")
            checked: GlobalConfig.general.idle.lockBeforeSleep
            onToggled: GlobalConfig.general.idle.lockBeforeSleep = checked
        }
        ToggleRow {
            first: true
            last: true
            text: Tr.tr("Prevent idle actions while audio is playing")
            checked: GlobalConfig.general.idle.inhibitWhenAudio
            onToggled: GlobalConfig.general.idle.inhibitWhenAudio = checked
        }
        ToggleRow {
            first: true
            last: true
            text: Tr.tr("Prevent idle actions while charging")
            checked: GlobalConfig.general.idle.inhibitWhenCharging
            onToggled: GlobalConfig.general.idle.inhibitWhenCharging = checked
        }
    }
}
