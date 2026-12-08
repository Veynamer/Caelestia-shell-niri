pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.utils

Singleton {
    id: root
    property bool lockEnabled: {
        try {
            return JSON.parse(settings.text()).lockEnabled !== false;
        } catch (_) {
            return true;
        }
    }
    readonly property list<string> sleepCommand: ["suspend"]
    function setLockEnabled(value: bool): void {
        lockEnabled = value;
        save.restart();
    }
    function matches(action: var, kind: string): bool {
        if (kind === "lock")
            return action === "lock";
        if (kind === "display")
            return action === "dpms off";
        return typeof action === "object" && action !== null && ["suspend", "suspendThenHibernate", "hibernate"].includes(action[0]);
    }
    function entries(kind: string): var {
        return GlobalConfig.general.idle.timeouts.values.filter(item => matches(item.idleAction, kind));
    }
    function minutes(kind: string): real {
        const item = entries(kind).find(item => item.enabled);
        return item ? item.timeout / 60 : 0;
    }
    function setMinutes(kind: string, minutes: real): void {
        const items = entries(kind);
        for (const item of items) {
            item.enabled = minutes > 0;
            if (minutes > 0)
                item.timeout = Math.round(minutes * 60);
        }
        if (!items.length && minutes > 0) {
            const item = GlobalConfig.general.idle.timeouts.insert({});
            item.timeout = Math.round(minutes * 60);
            item.idleAction = kind === "lock" ? "lock" : kind === "display" ? "dpms off" : root.sleepCommand;
            item.returnAction = kind === "display" ? "dpms on" : "";
        }
    }
    FileView {
        id: settings
        path: `${Paths.config}/power.json`
        preload: true
        printErrors: false
    }
    Timer {
        id: save
        interval: 100
        onTriggered: {
            settings.waitForJob();
            settings.setText(JSON.stringify({
                lockEnabled: root.lockEnabled
            }));
        }
    }
}
