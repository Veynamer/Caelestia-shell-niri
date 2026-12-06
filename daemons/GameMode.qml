import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.State
import qs.services

Scope {
    id: root

    function applyGameMode(): void {
        if (Compositor.supportsGameMode)
            Hypr.extras.applyOptions(GlobalConfig.utilities.gameMode.options);
    }

    function syncState(enableDisable: bool): void {
        if (!Compositor.supportsGameMode)
            return;

        if (RuntimeState.gameMode) {
            root.applyGameMode();
            if (GlobalConfig.utilities.toasts.gameModeChanged)
                Toaster.toast(Tr.tr("Game mode enabled"), Tr.tr("Disabled Hyprland animations, blur, gaps and shadows"), "gamepad");
        } else if (enableDisable) {
            Hypr.extras.message("reload");
            if (GlobalConfig.utilities.toasts.gameModeChanged)
                Toaster.toast(Tr.tr("Game mode disabled"), Tr.tr("Hyprland settings restored"), "gamepad");
        }
    }

    Component.onCompleted: syncState(false)

    Connections {
        function onGameModeChanged(): void {
            root.syncState(true);
        }

        target: RuntimeState
    }

    Connections {
        function onConfigReloaded(): void {
            if (RuntimeState.gameMode)
                root.applyGameMode();
        }

        target: Hypr
    }

    IpcHandler {
        function isEnabled(): bool {
            return Compositor.supportsGameMode && RuntimeState.gameMode;
        }

        function toggle(): void {
            if (Compositor.supportsGameMode)
                RuntimeState.gameMode = !RuntimeState.gameMode;
        }

        function enable(): void {
            if (Compositor.supportsGameMode)
                RuntimeState.gameMode = true;
        }

        function disable(): void {
            if (Compositor.supportsGameMode)
                RuntimeState.gameMode = false;
        }

        target: "gameMode"
    }
}
