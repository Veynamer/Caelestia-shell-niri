pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.filedialog
import qs.services

Item {
    id: root

    required property ScreenState screenState
    required property FileDialog facePicker
    property bool loadingEnabled: true

    readonly property bool currentReady: dashboardTabs.length === 0 || (view.currentItem as Loader)?.status === Loader.Ready
    property bool ready

    onCurrentReadyChanged: {
        if (currentReady)
            ready = true;
    }
    Component.onCompleted: ready = currentReady

    readonly property var dashboardTabs: {
        const allTabs = [
            {
                component: dashComponent,
                iconName: "dashboard",
                text: Tr.tr("Dashboard"),
                enabled: Config.dashboard.showDashboard
            },
            {
                component: mediaComponent,
                iconName: "queue_music",
                text: Tr.tr("Media"),
                enabled: Config.dashboard.showMedia
            },
            {
                component: performanceComponent,
                iconName: "speed",
                text: Tr.tr("Performance"),
                enabled: Config.dashboard.showPerformance
            },
            {
                component: weatherComponent,
                iconName: "cloud",
                text: Tr.tr("Weather"),
                enabled: Config.dashboard.showWeather
            },
            {
                component: niriComponent,
                iconName: "view_carousel",
                text: "Niri",
                enabled: Compositor.usingNiri
            }
        ];
        return allTabs.filter(tab => tab.enabled);
    }

    readonly property real nonAnimWidth: dashboardTabs.length > 0 ? view.implicitWidth + viewWrapper.anchors.margins * 2 : 0
    readonly property real nonAnimHeight: dashboardTabs.length > 0 ? tabs.implicitHeight + tabs.anchors.topMargin + view.implicitHeight + viewWrapper.anchors.margins * 2 : 0

    implicitWidth: nonAnimWidth
    implicitHeight: nonAnimHeight

    Tabs {
        id: tabs

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: CUtils.clamp(anchors.margins - Config.border.effectiveThickness, 0, anchors.margins)
        anchors.margins: Tokens.padding.large

        nonAnimWidth: root.nonAnimWidth - anchors.margins * 2
        screenState: root.screenState
        tabs: root.dashboardTabs
    }

    ClipRect {
        id: viewWrapper

        anchors.top: tabs.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large

        radius: Tokens.rounding.large
        color: "transparent"

        Flickable {
            id: view

            readonly property int currentIndex: Math.min(root.screenState.dashboardTab, repeater.count - 1)
            readonly property Item currentItem: {
                // Asynchronous delegates can arrive after count has already changed.
                CUtils.dependency(repeater.count + repeater.itemRevision);
                return repeater.itemAt(currentIndex);
            }
            readonly property real readyWidth: currentItem?.status === Loader.Ready ? currentItem.implicitWidth : 0
            readonly property real readyHeight: currentItem?.status === Loader.Ready ? currentItem.implicitHeight : 0
            property real previousWidth
            property real previousHeight

            onReadyWidthChanged: {
                if (readyWidth > 0)
                    previousWidth = readyWidth;
            }
            onReadyHeightChanged: {
                if (readyHeight > 0)
                    previousHeight = readyHeight;
            }

            anchors.fill: parent

            flickableDirection: Flickable.HorizontalFlick

            // An asynchronous page briefly has no item. Keep the last layout
            // until it is ready instead of animating the dashboard down to zero.
            implicitWidth: readyWidth || previousWidth
            implicitHeight: readyHeight || previousHeight

            contentX: currentItem?.x ?? 0
            contentWidth: row.implicitWidth
            contentHeight: row.implicitHeight

            onContentXChanged: {
                if (!moving || !currentItem)
                    return;

                const x = contentX - currentItem.x;
                if (x > currentItem.implicitWidth / 2)
                    root.screenState.dashboardTab = Math.min(root.screenState.dashboardTab + 1, tabs.count - 1);
                else if (x < -currentItem.implicitWidth / 2)
                    root.screenState.dashboardTab = Math.max(root.screenState.dashboardTab - 1, 0);
            }

            onDragEnded: {
                if (!currentItem)
                    return;

                const x = contentX - currentItem.x;
                if (x > currentItem.implicitWidth / 10)
                    root.screenState.dashboardTab = Math.min(root.screenState.dashboardTab + 1, tabs.count - 1);
                else if (x < -currentItem.implicitWidth / 10)
                    root.screenState.dashboardTab = Math.max(root.screenState.dashboardTab - 1, 0);
                else
                    contentX = Qt.binding(() => currentItem?.x ?? 0);
            }

            RowLayout {
                id: row

                spacing: 0

                Repeater {
                    id: repeater

                    property int itemRevision

                    onItemAdded: itemRevision++
                    onItemRemoved: itemRevision++

                    model: ScriptModel {
                        values: root.dashboardTabs
                    }

                    onCountChanged: {
                        if (root.screenState.dashboardTab >= count)
                            root.screenState.dashboardTab = Math.max(0, count - 1);
                    }

                    delegate: Loader {
                        id: paneLoader

                        required property int index
                        required property var modelData

                        active: false
                        asynchronous: true

                        Layout.alignment: Qt.AlignTop
                        // Keep inactive pages in fixed slots. Loading a page must not
                        // change the geometry used to decide which pages are visible.
                        Layout.preferredWidth: view.width
                        Layout.minimumWidth: view.width
                        Layout.maximumWidth: view.width

                        sourceComponent: modelData.component

                        Component.onCompleted: active = Qt.binding(() => {
                            if (index === view.currentIndex)
                                return true;
                            if (view.width <= 0)
                                return false;
                            const start = index * view.width;
                            return start < view.contentX + view.width && start + view.width > view.contentX;
                        })
                    }
                }
            }

            Component {
                id: dashComponent

                Dash {
                    screenState: root.screenState
                    facePicker: root.facePicker
                    loadingEnabled: root.loadingEnabled && root.dashboardTabs[view.currentIndex]?.component === dashComponent
                }
            }

            Component {
                id: mediaComponent

                Media {
                    screenState: root.screenState
                }
            }

            Component {
                id: performanceComponent

                Performance {}
            }

            Component {
                id: weatherComponent

                WeatherTab {}
            }

            Component {
                id: niriComponent

                NiriThing {
                    screenState: root.screenState
                }
            }

            Behavior on contentX {
                Anim {}
            }
        }
    }

    Behavior on implicitWidth {
        Anim {}
    }

    Behavior on implicitHeight {
        Anim {}
    }
}
