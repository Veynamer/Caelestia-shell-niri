pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import qs.modules.nexus

Singleton {
    id: root

    property var pendingWindows: []

    function create(parent: Item, props: var): void {
        const visible = props?.visible ?? true;
        const incubator = nexusComp.incubateObject(parent ?? dummy, Object.assign({}, props, {
            visible: false
        }), Qt.Asynchronous);
        if (!incubator)
            return;

        pendingWindows = [...pendingWindows, incubator];
        const finish = status => {
            if (status === Component.Ready)
                incubator.object.visible = visible;
            if (status === Component.Ready || status === Component.Error)
                pendingWindows = pendingWindows.filter(pending => pending !== incubator);
        };
        incubator.onStatusChanged = finish;
        finish(incubator.status);
    }

    QtObject {
        id: dummy
    }

    Component {
        id: nexusComp

        FloatingWindow {
            id: win

            property bool wasVisible

            visible: false
            color: Colours.tPalette.m3surface
            surfaceFormat.opaque: false

            onVisibleChanged: {
                if (visible)
                    wasVisible = true;
                else if (wasVisible)
                    destroy();
            }

            implicitWidth: nexus.implicitWidth
            implicitHeight: nexus.implicitHeight

            minimumSize.width: contentItem.Tokens.sizes.nexus.minWidth
            minimumSize.height: contentItem.Tokens.sizes.nexus.minHeight

            contentItem.Config.screen: screen.name
            contentItem.Tokens.screen: screen.name

            title: Tr.tr("Nexus — %1").arg(PageRegistry.pages[nexus.nState.currentPageIdx].label)

            Nexus {
                id: nexus

                anchors.fill: parent
                nState.screen: win.screen
                nState.isWindow: true
                onClose: win.destroy()
            }

            Behavior on color {
                CAnim {}
            }
        }
    }
}
