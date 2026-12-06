pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.filedialog
import qs.services
import qs.modules.dashboard.dash

GridLayout {
    id: root

    required property ScreenState screenState
    required property FileDialog facePicker
    property bool loadingEnabled: true
    property int nextCard

    readonly property var cards: [clockCard, weatherCard, calendarCard, resourcesCard, userCard, mediaCard]
    readonly property bool loadingComplete: cards.every(card => card.loader.status === Loader.Ready || card.loader.status === Loader.Error)
    readonly property int loadedCards: cards.filter(card => card.loader.status === Loader.Ready).length
    readonly property bool loadingFailed: cards.some(card => card.loader.status === Loader.Error)
    readonly property real weatherHeight: weatherCard.contentItem?.implicitHeight || screenState.dashboardCardSizes.weather?.height || weatherPlaceholder.height + Tokens.padding.largeIncreased * 2
    readonly property real calendarHeight: calendarCard.contentItem?.implicitHeight || screenState.dashboardCardSizes.calendar?.height || calendarPlaceholderHeight
    // Calendar: navigation, weekday row (Controls adds 6 px on each side),
    // six date rows with 3 px spacing, and the surrounding layout/margins.
    readonly property real calendarPlaceholderHeight: {
        const navigation = navigationPlaceholder.implicitHeight + Tokens.padding.small * 2;
        const header = navigation % 2 ? navigation + 1 : navigation;
        return header + Math.ceil(bodyPlaceholder.implicitHeight) * 7 + 12 + 3 * 5
            + Tokens.padding.small * 6 + Tokens.spacing.extraSmall * 2 + Tokens.padding.large * 2;
    }

    rowSpacing: Tokens.spacing.medium
    columnSpacing: Tokens.spacing.medium

    onLoadingEnabledChanged: {
        if (!loadingEnabled)
            for (const card of cards)
                if (card.loader.status === Loader.Loading)
                    card.loader.active = false;
    }

    // Only text metrics are needed to reserve space on the first opening. Later
    // openings reuse the last measured card sizes without retaining their trees.
    StyledText {
        id: bodyPlaceholder
        visible: false
        text: "28"
    }
    MaterialIcon {
        id: weatherPlaceholder
        visible: false
        text: "cloud_alert"
        fontStyle: Tokens.font.icon.builders.extraLarge.scale(1.6).build()
    }
    MaterialIcon {
        id: navigationPlaceholder
        visible: false
        text: "chevron_left"
        fontStyle: Tokens.font.icon.builders.small.weight(Font.Bold).build()
    }

    Timer {
        interval: 16
        repeat: true
        running: root.loadingEnabled && root.nextCard < root.cards.length
        onTriggered: {
            const card = root.cards[root.nextCard];
            if (card.loader.status === Loader.Ready || card.loader.status === Loader.Error) {
                // Leave another event-loop turn between completing one card and
                // starting the next. Never force an incubator to finish here.
                root.nextCard++;
            } else if (card.loader.status === Loader.Null) {
                card.loader.active = true;
            }
        }
    }

    Rect {
        id: userCard
        section: "user"
        Layout.column: 2
        Layout.columnSpan: 3
        Layout.preferredWidth: Tokens.sizes.dashboard.userWidth
        Layout.fillHeight: true
        radius: Tokens.rounding.extraLarge
        content: Item {
            User {
                anchors.fill: parent
                screenState: root.screenState
                facePicker: root.facePicker
            }
        }
    }

    Rect {
        id: weatherCard
        section: "weather"
        Layout.row: 0
        Layout.columnSpan: 2
        Layout.preferredWidth: Tokens.sizes.dashboard.weatherWidth
        Layout.preferredHeight: root.weatherHeight
        radius: Tokens.rounding.extraLarge * 1.5
        content: Item {
            implicitWidth: weather.implicitWidth
            implicitHeight: weather.implicitHeight

            SmallWeather {
                id: weather
            }
        }
    }

    Rect {
        id: clockCard
        section: "clock"
        Layout.row: 1
        Layout.preferredWidth: Tokens.sizes.dashboard.dateTimeWidth
        Layout.fillHeight: true
        radius: Tokens.rounding.large
        content: Item {
            implicitWidth: clock.implicitWidth

            DateTime {
                id: clock
            }
        }
    }

    Rect {
        id: calendarCard
        section: "calendar"
        // Qt's calendar positioners can retain zero delegate sizes when this
        // card is incubated across frames. Create it on its own queue turn.
        asynchronous: false
        Layout.row: 1
        Layout.column: 1
        Layout.columnSpan: 3
        Layout.fillWidth: true
        Layout.preferredHeight: root.calendarHeight
        radius: Tokens.rounding.extraLarge
        content: Item {
            implicitHeight: calendar.implicitHeight

            Calendar {
                id: calendar
                screenState: root.screenState
            }
        }
    }

    Rect {
        id: resourcesCard
        section: "resources"
        Layout.row: 1
        Layout.column: 4
        Layout.preferredWidth: contentItem?.implicitWidth || root.screenState.dashboardCardSizes.resources?.width || (root.calendarHeight - Tokens.padding.large * 2 - Tokens.spacing.medium * 2) / 3 + Tokens.padding.large * 2
        Layout.fillHeight: true
        radius: Tokens.rounding.large
        content: Item {
            implicitWidth: resources.implicitWidth

            Resources {
                id: resources
            }
        }
    }

    Rect {
        id: mediaCard
        section: "media"
        Layout.row: 0
        Layout.column: 5
        Layout.rowSpan: 2
        Layout.preferredWidth: Tokens.sizes.dashboard.mediaWidth
        Layout.fillHeight: true
        radius: Tokens.rounding.extraLarge * 2
        content: Item {
            implicitWidth: media.implicitWidth

            Media {
                id: media
            }
        }
    }

    component Rect: StyledRect {
        id: card

        required property string section
        required property Component content
        property bool asynchronous: true
        readonly property alias loader: contentLoader
        readonly property Item contentItem: contentLoader.status === Loader.Ready ? contentLoader.item : null

        color: Colours.tPalette.m3surfaceContainer

        function rememberSize(): void {
            const item = contentItem;
            if (!item)
                return;

            const previous = root.screenState.dashboardCardSizes[section];
            if (previous?.width === item.implicitWidth && previous?.height === item.implicitHeight)
                return;

            const sizes = Object.assign({}, root.screenState.dashboardCardSizes);
            sizes[section] = {width: item.implicitWidth, height: item.implicitHeight};
            root.screenState.dashboardCardSizes = sizes;
        }

        Connections {
            target: card.contentItem

            function onImplicitWidthChanged(): void {
                card.rememberSize();
            }

            function onImplicitHeightChanged(): void {
                card.rememberSize();
            }
        }

        Loader {
            id: contentLoader

            // The lightweight content root fills the card. Its children retain
            // their original anchors and natural sizes, independently of Loader.
            anchors.fill: parent
            active: false
            asynchronous: card.asynchronous
            sourceComponent: card.content

            onLoaded: card.rememberSize()
            onStatusChanged: {
                if (status === Loader.Error)
                    console.error("Unable to load dashboard card:", card.section);
            }
        }
    }
}
