import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

ClipRect {
    id: root
    objectName: "notificationImagePreview"

    required property string source
    property real maximumHeight: 240
    readonly property bool ready: image.status === Image.Ready

    implicitHeight: !source || image.status === Image.Error ? 0 : Math.min(maximumHeight,
        width * (image.implicitWidth > 0 ? image.implicitHeight / image.implicitWidth : 9 / 16))
    radius: Tokens.rounding.medium
    color: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)

    Image {
        id: image

        anchors.fill: parent
        source: Icons.iconSource(root.source)
        fillMode: Image.PreserveAspectFit
        sourceSize: {
            const dpr = (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1;
            return Qt.size(Math.max(1, Math.ceil(root.width * dpr)),
                Math.max(1, Math.ceil(root.maximumHeight * dpr)));
        }
        asynchronous: true
        cache: false
    }
}
