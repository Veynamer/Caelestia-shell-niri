pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Caelestia.Config
import qs.utils

QtObject {
    id: root
    readonly property real value: GlobalConfig.appearance.font.scale
    property var baselines: ({})
    property bool baselinesLoaded: false
    // Keep unrounded dimensions across restarts as well as repeated adjustments.
    property FileView baselineFile: FileView {
        path: `${Paths.config}/interface-scale.json`
        printErrors: false
    }
    readonly property var dimensions: {
        "bar": ["innerWidth", "windowPreviewSize", "trayMenuWidth", "batteryWidth", "networkWidth", "audioWidth", "kbLayoutWidth"],
        "dashboard": ["tabIndicatorHeight", "tabIndicatorSpacing", "userWidth", "logoSize", "uptimeSize", "dateTimeWidth", "mediaWidth", "mediaProgressThickness", "resourceProgressThickness", "weatherWidth", "mediaCoverArtSize", "mediaTabWidth", "mediaTabHeight", "mediaSectionWidth", "perfHeroCardWidth", "perfUsageShapeSize", "perfStorageTextWidth", "perfNetworkCardWidth", "perfNetworkCardHeight", "perfBattWidth", "perfBattWidthSingle", "perfBattHeight", "perfPlaceholderWidth"],
        "launcher": ["itemWidth", "itemHeight", "wallpaperWidth", "wallpaperHeight"],
        "notifs": ["width", "image", "badge"],
        "osd": ["sliderWidth", "sliderHeight"],
        "session": ["button"],
        "sidebar": ["width"],
        "utilities": ["width", "toastWidth"],
        "lock": ["centerWidth", "showWeatherDetailsHeight", "showForecastHeight", "forecastItemWidth", "largeLogoWidth", "largeFontWidth", "fetch4LinesHeight", "fetch3LinesHeight", "showColourBoxRowHeight"],
        "winfo": ["detailsWidth"],
        "nexus": ["minWidth", "minHeight", "maxNavWidth", "maxContentWidth", "popupWidth", "minPopupHeight", "maxPopupHeight", "networkShowEthDetailWidth", "networkShowVpnDetailWidth", "maxDialogWidth", "maxDialogHeight", "textFieldWidth", "smallTextFieldWidth"]
    }

    function setPercent(percent: real): void {
        if (!Number.isFinite(percent))
            return;
        if (!baselinesLoaded) {
            baselineFile.waitForJob();
            try {
                const saved = JSON.parse(baselineFile.text());
                if (saved && typeof saved === "object" && !Array.isArray(saved))
                    baselines = saved;
            } catch (_) {}
            baselinesLoaded = true;
        }
        const next = Math.max(75, Math.min(150, Math.round(percent / 5) * 5)) / 100;
        const previous = Math.max(0.01, value);
        for (const [group, keys] of Object.entries(dimensions)) {
            const node = TokenConfig.sizes[group];
            for (const key of keys) {
                const id = group + "." + key;
                const current = node[key];
                let entry = baselines[id];
                if (!entry || !Number.isFinite(entry.base) || current !== entry.last)
                    entry = {
                        base: current / previous
                    };
                entry.last = Math.round(entry.base * next);
                baselines[id] = entry;
                node[key] = entry.last;
            }
        }
        for (const name of ["rounding", "spacing", "padding"])
            GlobalConfig.appearance[name].scale *= next / previous;
        GlobalConfig.appearance.font.scale = next;
        baselineFile.setText(JSON.stringify(baselines));
    }
}
