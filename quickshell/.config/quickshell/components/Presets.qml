pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Which layout (preset) the desktop has, and that preset's options, as chosen in Settings.
// Read straight from the saved settings, before anything else has started, so the first
// windows built are the right ones. A preset is presets/NAME: Preset.qml, the windows, and
// preset.json, its name and options (see settings/settings.py).
Singleton {
    id: presets

    readonly property string fallback: "frame"
    property var saved: ({})       // settings.json as saved; settings.py keeps it valid
    property string broken: ""     // a preset that didn't load: the fallback stands in for it
    property var info: ({})        // a preset's preset.json: the chosen one's once infoOf is its name
    property string infoOf: ""

    readonly property string name: {
        const wanted = saved.preset;
        return typeof wanted === "string" && /^[a-z0-9]+$/.test(wanted) && wanted !== broken ? wanted : fallback;
    }
    readonly property url source: Qt.resolvedUrl("../presets/" + name + "/Preset.qml")

    // The chosen preset's options with its defaults filled in: { shape: "short", ... }
    // (Until its preset.json has loaded, none: the preset's own defaults stand, never another's.)
    readonly property var options: resolve(infoOf === name ? info.options : [], saved, name)

    function resolve(list, values, preset): var {
        const out = {};
        for (const o of Array.isArray(list) ? list : []) {
            const v = values["preset_" + preset + "_" + o.key];
            const ok = o.switch ? typeof v === "boolean" : (o.choices ?? []).some(c => c[0] === v);
            out[o.key] = ok ? v : o.default;
        }
        return out;
    }

    // Called when the chosen preset can't be built: the desktop gets the fallback instead.
    property string brokenWhy: ""   // why the broken one couldn't be loaded, for the log and the tests
    function fail(preset, why): void {
        console.warn("Layout " + preset + " couldn't be loaded, using " + fallback + " instead: " + why);
        if (preset !== fallback) broken = preset;
        brokenWhy = why;
    }

    function parse(text): var {
        try {
            const v = JSON.parse(text);
            return v && typeof v === "object" ? v : {};
        } catch (e) {
            return {};
        }
    }

    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/dotfiles/settings.json"
        blockLoading: true
        watchChanges: true
        printErrors: false   // no settings.json until something is saved
        onFileChanged: reload()
        onLoaded: presets.saved = presets.parse(text())   // settings.py replaces it whole
        onLoadFailed: presets.saved = {}
    }
    // A file that didn't exist isn't watched: the first save ever is seen when the shell reads
    // the settings again (UserSettings, when Settings exits)
    Connections {
        target: UserSettings
        function onValuesChanged(): void {
            settingsFile.reload();
        }
    }

    FileView {
        id: infoFile
        readonly property string of: presets.name
        path: Quickshell.shellPath("presets/" + of + "/preset.json")
        blockLoading: true
        onLoaded: {
            presets.info = presets.parse(text());
            presets.infoOf = of;
        }
        onLoadFailed: {
            presets.info = {};
            presets.infoOf = of;
            if (presets.name !== presets.fallback) presets.fail(presets.name, "it has no preset.json");
        }
    }
}
