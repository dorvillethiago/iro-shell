pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The choices made in Settings that settings/settings.py keeps. Changes show at once and are
// saved one command at a time; if one is refused, the saved values come back.
Singleton {
    id: settings

    property var values: ({})
    property var defaults: ({})
    property var groups: ({})
    property bool hasTouchpad: false
    property string systemLayout: ""
    property string defaultScreenshotDir: ""
    property var layouts: []
    property string error: ""
    readonly property bool ready: Object.keys(defaults).length > 0
    property bool busy: false   // a save is running; Process.running turns true too late to tell
    readonly property bool saving: busy || Object.keys(pending).length > 0

    property var pending: ({})   // changed while a save was running

    readonly property var script: ["python3", Quickshell.env("HOME") + "/dotfiles/settings/settings.py"]

    function set(key, value): void {
        if (!ready || values[key] === value) return;
        error = "";
        values = Object.assign({}, values, { [key]: value });
        pending = Object.assign({}, pending, { [key]: value });
        flush();
    }

    // How many settings of a group differ from the defaults.
    function changes(group): int {
        return (groups[group] ?? []).filter(k => values[k] !== defaults[k]).length;
    }

    function reset(group): void {
        if (busy) return;
        error = "";
        pending = {};
        run(["reset", group]);
    }

    function flush(): void {
        const keys = Object.keys(pending);
        if (busy || keys.length === 0) return;
        const args = keys.map(k => k + "=" + pending[k]);
        pending = {};
        run(["set"].concat(args));
    }

    function run(args): void {
        busy = true;
        saveProc.command = script.concat(args);
        saveProc.running = true;
    }

    function load(): void {
        getProc.running = true;
        if (layouts.length === 0) layoutsProc.running = true;
    }

    // How loud the output may be set: 1 is 100%. Chosen in the audio popover.
    readonly property real boostLimit: 1.5
    readonly property bool volumeBoost: values.volume_boost ?? false
    readonly property real volumeLimit: volumeBoost ? boostLimit : 1.0

    // Where a step from `volume` ends. Something else may have set it above the limit:
    // a step up leaves that alone instead of lowering it.
    function stepVolume(volume, delta): real {
        if (delta > 0 && volume >= volumeLimit) return volume;
        return Math.max(0, Math.min(volumeLimit, volume + delta));
    }

    // 24-hour or 12-hour, as chosen in Settings. `minutes` after midnight.
    readonly property bool clock24: values.clock_24h ?? true
    function formatTime(minutes): string {
        const h = Math.floor(minutes / 60) % 24, mm = String(minutes % 60).padStart(2, "0");
        return clock24 ? String(h).padStart(2, "0") + ":" + mm : (h % 12 || 12) + ":" + mm + (h < 12 ? " AM" : " PM");
    }

    // The same for a clock that sets AM or PM apart, smaller: "14:30" and "", or "2:30" and "PM".
    function clockTime(date: date): string {
        return formatTime(date.getHours() * 60 + date.getMinutes()).split(" ")[0];
    }
    function clockHalf(date: date): string {
        return formatTime(date.getHours() * 60 + date.getMinutes()).split(" ")[1] ?? "";
    }

    function layoutName(id): string {
        return layouts.find(l => l.id === id)?.name ?? id;
    }

    // Settings runs as its own process (settings.qml), and the shell sets some of these too
    // (volume boost): each reads the file again when the other has saved something new.
    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/dotfiles/settings.json"
        blockLoading: true
        watchChanges: true
        printErrors: false   // no settings.json until something is saved
        onFileChanged: reload()
        onLoaded: settings.fileChanged(text())
    }

    // The file keeps what differs from the defaults. Before settings.py has answered, take its
    // values as they stand so the island starts on the saved edge and shape from its first frame.
    function fileChanged(text): void {
        if (saving)
            return;
        let chosen;
        try {
            chosen = JSON.parse(text);
        } catch (e) {
            return;   // half written; the rest comes with the next change
        }
        if (!chosen || typeof chosen !== "object")
            return;
        if (!ready) {
            values = chosen;
            return;
        }
        const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
        if (Object.keys(defaults).some(k => !same(values[k], k in chosen ? chosen[k] : defaults[k])))
            load();
    }

    Process {
        id: getProc
        command: settings.script.concat(["get"])
        stdout: StdioCollector { id: getOut }
        onExited: code => {
            if (settings.saving) return;   // its answer is newer
            settingsFile.reload();   // a file that didn't exist isn't watched until it's opened again
            try {
                const data = JSON.parse(getOut.text);
                settings.values = data.values;
                settings.defaults = data.defaults;
                settings.groups = data.groups;
                settings.defaultScreenshotDir = data.screenshot_dir;
                settings.hasTouchpad = data.touchpad;
                settings.systemLayout = data.system_layout;
            } catch (e) {
                settings.error = "Error: couldn't read the settings";
            }
        }
    }

    Process {
        id: layoutsProc
        command: settings.script.concat(["layouts"])
        stdout: StdioCollector { id: layoutsOut }
        onExited: code => {
            try { settings.layouts = JSON.parse(layoutsOut.text); } catch (e) { settings.layouts = []; }
        }
    }

    Process {
        id: saveProc
        stdout: StdioCollector { id: saveOut }
        stderr: StdioCollector { id: saveErr }
        onExited: code => {
            settings.busy = false;
            if (code !== 0) {
                settings.pending = {};
                settings.error = saveErr.text.trim().split("\n").pop() || "Error: the settings weren't saved";
                getProc.running = true;
                return;
            }
            try {
                settings.values = Object.assign({}, JSON.parse(saveOut.text).values, settings.pending);
            } catch (e) {
                getProc.running = true;
            }
            Qt.callLater(settings.flush);   // once this process can be started again
        }
    }
}
