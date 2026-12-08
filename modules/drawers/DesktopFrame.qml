import QtQuick
import Caelestia.Blobs

Item {
    id: root

    required property BlobGroup group
    required property bool frameEnabled
    required property real barWidth
    required property real thickness
    required property real radius
    property real sdfOffset: 0

    // Keep the same SDF for panel joins and the bar's two concave ends. With
    // the frame disabled, put the right corners outside the visible desktop.
    BlobInvertedRect {
        anchors.fill: parent
        anchors.margins: -50
        group: root.group
        radius: root.frameEnabled ? root.radius : Math.min(root.radius, root.barWidth)
        borderLeft: (!root.frameEnabled && root.barWidth <= 0 ? -1 : root.barWidth) - anchors.margins - root.sdfOffset
        borderRight: (root.frameEnabled ? root.thickness : -root.radius - root.group.smoothing * 2) - anchors.margins - root.sdfOffset
        // Move the zero-width horizontal edges past the antialias fringe so
        // they cannot leave a translucent one-pixel line across the desktop.
        borderTop: (root.frameEnabled ? root.thickness : -1) - anchors.margins - root.sdfOffset
        borderBottom: (root.frameEnabled ? root.thickness : -1) - anchors.margins - root.sdfOffset
    }
}
