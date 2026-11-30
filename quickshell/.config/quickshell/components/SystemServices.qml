pragma Singleton

import QtQuick
import Quickshell

// The background programs that General settings turn on: swayidle locks the screen and turns
// it off when nobody is there, wlsunset makes it warmer at night. shell.qml starts this.
Singleton {
    id: services

    readonly property var values: UserSettings.values
    readonly property int lockMinutes: values.lock_minutes ?? 0
    readonly property int screenOffMinutes: values.screen_off_minutes ?? 0
    readonly property string nightMode: values.night_mode ?? "off"
    readonly property string error: idle.error || night.error

    // Returns once the screen is locked, and -w waits for it, so the computer doesn't sleep
    // before that. The lock outlives swayidle and the shell.
    // Fades like Super+Alt+L does; before sleep there is no time for that.
    readonly property string lockCommand: "$HOME/dotfiles/quickshell/.config/quickshell/scripts/lock.sh"

    function begin(): void {
        UserSettings.load();
    }

    Service {
        id: idle
        program: "swayidle"
        wanted: services.lockMinutes > 0 || services.screenOffMinutes > 0
        args: {
            const out = ["-w"];
            if (services.lockMinutes > 0)
                out.push("timeout", String(services.lockMinutes * 60), services.lockCommand, "before-sleep", services.lockCommand + " --now");
            if (services.screenOffMinutes > 0)
                out.push("timeout", String(services.screenOffMinutes * 60), "niri msg action power-off-monitors", "resume", "niri msg action power-on-monitors");
            return out;
        }
    }

    Service {
        id: night
        program: "wlsunset"
        wanted: services.nightMode !== "off"
        args: {
            const warm = services.values.night_temp ?? 4000;
            // "always" means both temperatures are warm; wlsunset wants the day's to be higher.
            const day = services.nightMode === "always" ? warm + 1 : 6500;
            return ["-t", String(warm), "-T", String(day),
                "-S", services.clock(services.values.night_end ?? 420), "-s", services.clock(services.values.night_start ?? 1200)];
        }
    }

    function clock(minutes): string {
        return String(Math.floor(minutes / 60)).padStart(2, "0") + ":" + String(minutes % 60).padStart(2, "0");
    }
}
