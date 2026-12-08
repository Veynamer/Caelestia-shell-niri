import QtQuick
import QtQuick.Effects
import Caelestia.Multimedia

Visual {
    required property bool blurred

    // Keep the overview static even for live wallpapers. Visual reuses the media
    // cache at native output resolution; no desktop transition is duplicated.
    playing: false
    animate: false
    layer.enabled: blurred

    layer.effect: MultiEffect {
        blurEnabled: true
        blur: 1
        blurMax: 32
        autoPaddingEnabled: false
    }

}
