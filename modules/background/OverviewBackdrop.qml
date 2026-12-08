pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components.containers
import qs.services

// Separate from the desktop background: niri places only this surface into the
// overview backdrop. Static media and on-demand rendering avoid an animation loop.
Variants {
    model: Compositor.usingNiri && NiriPreferences.overviewWallpaper
        ? Screens.screens.filter(s => GlobalConfig.forScreen(s.name).background.enabled
            && GlobalConfig.forScreen(s.name).background.wallpaperEnabled) : []

    StyledWindow {
        required property ShellScreen modelData
        screen: modelData
        name: "overview-wallpaper"
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusiveZone: 0
        mask: Region {}
        color: "black"
        anchors { top: true; bottom: true; left: true; right: true }

        OverviewWallpaper {
            anchors.fill: parent
            source: Wallpapers.actualCurrent || Wallpapers.fallback
            blurred: NiriPreferences.overviewBlur
        }
    }
}
