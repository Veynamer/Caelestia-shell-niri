pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config

QtObject {
    readonly property int quality: GlobalConfig.appearance.shaderQuality
    readonly property real effectScale: quality === ShaderQuality.Performance ? 0.5 : quality === ShaderQuality.Balanced ? 0.75 : 1

    // textureSize is in device pixels. An empty size preserves Qt's native
    // allocation in Ultra, including output scaling and its original filtering.
    function textureSize(item: Item): size {
        if (effectScale === 1)
            return Qt.size(0, 0);
        const dpr = (item.QsWindow.window as QsWindow)?.devicePixelRatio ?? 1;
        return Qt.size(Math.max(1, Math.ceil(item.width * dpr * effectScale)),
            Math.max(1, Math.ceil(item.height * dpr * effectScale)));
    }
}
