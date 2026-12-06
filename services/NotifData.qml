pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils

QtObject {
    id: notif

    property bool popup
    property bool closed
    property var locks: new Set()

    property date time: new Date()
    property int ageMins: 0
    readonly property string timeStr: {
        if (ageMins < 1)
            return Tr.tr("now");

        const h = Math.floor(ageMins / 60);
        const d = Math.floor(h / 24);

        if (d > 0)
            return Tr.trCtx("%1d", "abbreviated notification age, days").arg(d);
        if (h > 0)
            return Tr.trCtx("%1h", "abbreviated notification age, hours").arg(h);
        return Tr.trCtx("%1m", "abbreviated notification age, minutes").arg(ageMins);
    }

    readonly property Timer timeStrTimer: Timer {
        running: !notif.closed
        repeat: true
        interval: 5000
        onTriggered: notif.updateTimeStr()
    }

    property Notification notification
    property string notificationId
    property string summary
    property string body
    property string appIcon
    property string appName
    property string image
    property var hints // Hints are not persisted across restarts
    readonly property bool isScreenshot: {
        const app = appName.toLowerCase().trim();
        const desktop = String(hints?.["desktop-entry"] ?? "").toLowerCase();
        const category = String(hints?.category ?? "").toLowerCase();
        // image-path/image-data also carry chat avatars. Only known capture
        // senders opt into the large image layout; message titles do not.
        if (app.includes("telegram") || desktop.includes("telegram") || category === "im" || category.startsWith("im."))
            return false;
        const captureApp = /^(?:org\.(?:kde|gnome|flameshot)\.)?(?:spectacle|flameshot|screenshot|gnome-screenshot|ksnip|grim|grimshot)$/;
        return captureApp.test(app) || captureApp.test(desktop)
            || ((app === "caelestia-cli" || app === "caelestia" || app === "niri") && /^screenshot\b/i.test(summary));
    }
    property real expireTimeout: GlobalConfig.notifs.defaultExpireTimeout
    property int urgency: NotificationUrgency.Normal
    property bool resident
    property bool hasActionIcons
    property list<var> actions

    readonly property bool hasFullscreen: {
        return Compositor.hasFullscreenOnFocusedOutput();
    }

    readonly property Timer timer: Timer {
        running: true
        interval: notif.expireTimeout > 0 ? notif.expireTimeout : notif.hasFullscreen ? GlobalConfig.notifs.fullscreenExpireTimeout : GlobalConfig.notifs.defaultExpireTimeout
        onTriggered: {
            // Always expire if the active workspace has a fullscreen window
            if (GlobalConfig.notifs.expire || notif.hasFullscreen)
                notif.popup = false;
        }
    }

    readonly property LazyLoader dummyImageLoader: LazyLoader {
        active: false

        // qmllint disable uncreatable-type
        PanelWindow {
            id: cacheWindow
            // qmllint enable uncreatable-type
            readonly property real imageRatio: cacheImage.implicitWidth / Math.max(1, cacheImage.implicitHeight)
            implicitWidth: notif.isScreenshot ? Math.max(1, Math.floor(Math.min(960, 640 * imageRatio, cacheImage.implicitWidth) / devicePixelRatio)) : TokenConfig.sizes.notifs.image
            implicitHeight: notif.isScreenshot ? Math.max(1, Math.floor(implicitWidth / Math.max(0.001, imageRatio))) : TokenConfig.sizes.notifs.image
            color: "transparent"
            mask: Region {}

            Image {
                id: cacheImage
                property bool saving

                function tryCache(): void {
                    if (saving || status !== Image.Ready || width !== cacheWindow.implicitWidth || height !== cacheWindow.implicitHeight || width <= 0 || height <= 0)
                        return;

                    const cacheKey = (notif.isScreenshot ? "preview-v2:" : "") + notif.appName + notif.summary + notif.notificationId + notif.image;
                    let h1 = 0xdeadbeef, h2 = 0x41c6ce57, ch;
                    for (let i = 0; i < cacheKey.length; i++) {
                        ch = cacheKey.charCodeAt(i);
                        h1 = Math.imul(h1 ^ ch, 2654435761);
                        h2 = Math.imul(h2 ^ ch, 1597334677);
                    }
                    h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507);
                    h1 ^= Math.imul(h2 ^ (h2 >>> 13), 3266489909);
                    h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507);
                    h2 ^= Math.imul(h1 ^ (h1 >>> 13), 3266489909);
                    const hash = (h2 >>> 0).toString(16).padStart(8, 0) + (h1 >>> 0).toString(16).padStart(8, 0);

                    const cache = `${Paths.notifimagecache}/${hash}.png`;
                    const requestedSource = String(Icons.iconSource(notif.image));
                    saving = true;
                    CUtils.saveItem(this, CUtils.localFileUrl(cache), () => {
                        if (String(Icons.iconSource(notif.image)) !== requestedSource) {
                            cacheImage.saving = false;
                            cacheImage.tryCache();
                            return;
                        }
                        notif.image = cache;
                        notif.dummyImageLoader.active = false;
                    }, () => {
                        saving = false;
                    });
                }

                anchors.fill: parent
                source: notif.image ? Icons.iconSource(notif.image) : ""
                // Bound decoding independently of the small app-icon token.
                sourceSize: notif.isScreenshot ? Qt.size(960, 640) : Qt.size(width * cacheWindow.devicePixelRatio, height * cacheWindow.devicePixelRatio)
                fillMode: notif.isScreenshot ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                cache: false
                asynchronous: true
                opacity: 0

                onSourceChanged: saving = false
                onStatusChanged: {
                    if (status === Image.Error)
                        notif.dummyImageLoader.active = false;
                    else
                        tryCache();
                }
                onWidthChanged: tryCache()
                onHeightChanged: tryCache()
            }
        }
    }

    readonly property Connections conn: Connections {
        function onClosed(): void {
            notif.close();
        }

        function onSummaryChanged(): void {
            const screenshot = notif.isScreenshot;
            notif.summary = notif.notification.summary;
            if (screenshot !== notif.isScreenshot)
                notif.refreshImage();
        }

        function onBodyChanged(): void {
            notif.body = notif.notification.body;
        }

        function onAppIconChanged(): void {
            notif.refreshImage();
        }

        function onAppNameChanged(): void {
            const screenshot = notif.isScreenshot;
            notif.appName = notif.notification.appName;
            if (screenshot !== notif.isScreenshot)
                notif.refreshImage();
        }

        function onImageChanged(): void {
            notif.refreshImage();
        }

        function onExpireTimeoutChanged(): void {
            notif.expireTimeout = notif.notification.expireTimeout;
        }

        function onUrgencyChanged(): void {
            notif.urgency = notif.notification.urgency;
        }

        function onResidentChanged(): void {
            notif.resident = notif.notification.resident;
        }

        function onHasActionIconsChanged(): void {
            notif.hasActionIcons = notif.notification.hasActionIcons;
        }

        function onActionsChanged(): void {
            notif.actions = (notif.notification.actions as Array).map(a => ({
                        identifier: a.identifier,
                        text: a.text,
                        invoke: () => a.invoke()
                    }));
        }

        function onHintsChanged(): void {
            notif.hints = notif.notification.hints;
        }

        target: notif.notification
    }

    function updateTimeStr(): void {
        const diff = Date.now() - time.getTime();
        const m = Math.floor(diff / 60000);
        ageMins = m;

        if (m < 1) {
            timeStrTimer.interval = 5000;
        } else {
            const h = Math.floor(m / 60);
            const d = Math.floor(h / 24);

            if (d > 0)
                timeStrTimer.interval = 3600000;
            else if (h > 0)
                timeStrTimer.interval = 300000;
            else
                timeStrTimer.interval = m < 10 ? 30000 : 60000;
        }
    }

    function maybeTriggerDummyImageLoader(): void {
        if (image && !image.startsWith("image://icon/") && !image.startsWith(Paths.notifimagecache)
            && !image.startsWith(CUtils.localFileUrl(Paths.notifimagecache).toString() + "/"))
            dummyImageLoader.active = true;
    }

    function refreshImage(): void {
        const sourceImage = notification ? notification.image : image;
        const sourceIcon = notification ? notification.appIcon : appIcon;
        // Native niri sends the captured file in app_icon, whereas
        // caelestia-cli uses image-path. Neither is a chat avatar.
        const screenshotIcon = isScreenshot && !sourceImage
            && (sourceIcon.startsWith("/") || sourceIcon.startsWith("file:"));
        appIcon = screenshotIcon ? "" : sourceIcon;
        const nextImage = sourceImage ? Icons.iconSource(sourceImage) : screenshotIcon ? Icons.iconSource(sourceIcon) : "";
        if (String(Icons.iconSource(image)) !== String(nextImage))
            image = nextImage;
        maybeTriggerDummyImageLoader();
    }

    function lock(item: Item): void {
        locks.add(item);
    }

    function unlock(item: Item): void {
        locks.delete(item);
        if (closed)
            close();
    }

    function close(): void {
        closed = true;
        if (locks.size === 0 && Notifs.list.includes(this)) {
            Notifs.list = Notifs.list.filter(n => n !== this);
            notification?.dismiss();
            destroy();
        }
    }

    Component.onCompleted: {
        if (!notification) {
            refreshImage();
            return;
        }

        notificationId = notification.id;
        summary = notification.summary;
        body = notification.body;
        appIcon = notification.appIcon;
        appName = notification.appName;
        image = notification.image ? Icons.iconSource(notification.image) : "";
        maybeTriggerDummyImageLoader();
        expireTimeout = notification.expireTimeout;
        hints = notification.hints;
        urgency = notification.urgency;
        resident = notification.resident;
        hasActionIcons = notification.hasActionIcons;

        actions = (notification.actions as Array).map(a => ({
                    identifier: a.identifier,
                    text: a.text,
                    invoke: () => a.invoke()
                }));
        refreshImage();
    }
}
