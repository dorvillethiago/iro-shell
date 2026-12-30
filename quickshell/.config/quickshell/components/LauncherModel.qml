pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What the launcher knows, apart from how it looks: the apps, the search, and what launching
// does. Any launcher view (launcher/AppLauncher.qml, or a layout's own) keeps only its query
// and its selection, and asks this for results.
Singleton {
    id: model

    // The installed apps, by name, without hidden or duplicate entries
    property var apps: []

    // Settings and its pages, found by searching only: without a search the list is just apps.
    readonly property var settingsEntries: [{ tab: "", name: "Settings", genericName: "Change how the desktop looks and works",
                                              glyph: "󰒓", comment: "preferences options" }]
        .concat(SettingsTabs.list.map(t => ({ tab: t.id, name: t.name, genericName: "Settings · " + t.about, glyph: t.icon, comment: t.words ?? "" })))

    // A Settings entry was chosen: the shell opens Settings there
    signal settingsRequested(string tab, var screen)

    Component.onCompleted: reload()

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged(): void {
            model.reload();
        }
    }

    function reload(): void {
        try {
            const raw = DesktopEntries.applications.values;
            if (!raw) return;
            const seen = new Set();
            const list = [];
            for (let i = 0; i < raw.length; i++) {
                const entry = raw[i];
                if (!entry || entry.noDisplay) continue;
                if (!entry.name || entry.name.trim().length === 0) continue;
                if (!entry.id || entry.id.trim().length === 0) continue;
                if (seen.has(entry.id)) continue;
                seen.add(entry.id);
                list.push(entry);
            }
            list.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }));
            apps = list;
        } catch (e) {
            console.warn("Failed to load applications:", e);
        }
    }

    // The name and icon of the app a window belongs to, from the id the window gives itself
    function appOf(windowId: string): var {
        void apps;                   // read again when apps come or go
        let entry = DesktopEntries.heuristicLookup(windowId);
        if (!entry && windowId.startsWith("chrome-")) {
            // a web app's window is named after its site, its entry after the app
            const site = windowId.slice(7).split("__")[0].split(".");
            entry = apps.find(a => a.id.startsWith("webapp-") && site.includes(a.id.slice(7)));
        }
        if (entry) return { name: entry.name, icon: entry.icon ?? "" };
        const last = windowId.split(".").pop();
        return { name: last.charAt(0).toUpperCase() + last.slice(1), icon: last.toLowerCase() };
    }

    // The sites a search can go to: a key and a slash before the words ("yt/cats") ask that site,
    // instead of the apps
    readonly property var sites: [
        { name: "Google", keys: ["google", "g"], mark: Qt.resolvedUrl("../icons/google.svg"), url: "https://www.google.com/search?q=" },
        { name: "YouTube", keys: ["youtube", "yt"], mark: Qt.resolvedUrl("../icons/youtube.svg"), url: "https://www.youtube.com/results?search_query=" }
    ]
    // Which site a query asks, and for what; null when it asks for apps
    function webQuery(query: string): var {
        const asked = /^\s*(\w+)\/(.*)$/.exec(query);
        const site = asked ? sites.find(s => s.keys.includes(asked[1].toLowerCase())) : undefined;
        return site ? { site: site, words: asked[2].trim() } : null;
    }
    function searchWeb(site: var, words: string): void {
        Quickshell.execDetached(["xdg-open", site.url + encodeURIComponent(words)]);
    }

    // The results for a query, best first: all apps for none; apps and Settings for one
    function search(query: string): var {
        if (!query || query.trim().length === 0)
            return apps;
        const q = query.trim().toLowerCase();
        const scored = [];
        for (const app of apps.concat(settingsEntries)) {
            const score = scoreOf(app, q);
            if (score > 0)
                scored.push({ app: app, score: score });
        }
        scored.sort((a, b) => b.score - a.score);
        return scored.map(item => item.app);
    }

    function scoreOf(app, q: string): int {
        const name = (app.name ?? "").toLowerCase();
        if (name === q) return 1000;                                // the name
        if (name.startsWith(q)) return 600 - (name.length - q.length);
        const words = name.split(/[\s\-_]+/);                      // a word of it ("Zen Browser" for "br")
        for (let w = 0; w < words.length; w++)
            if (words[w].startsWith(q)) return 400 - w * 10;
        const generic = (app.genericName ?? "").toLowerCase();
        const id = (app.id ?? "").toLowerCase();
        if (name.includes(q)) return 300 - name.indexOf(q);
        if (generic.startsWith(q)) return 250;
        if (generic.includes(q)) return 200;
        if (id.startsWith(q)) return 180;
        if (id.includes(q)) return 150;
        if ((app.comment ?? "").toLowerCase().includes(q)) return 100;
        return -1;
    }

    Process {
        id: fallbackProc
    }

    // Starts an app, or asks for Settings for one of its entries (on the screen given)
    function launch(app, screen): void {
        if (!app) return;
        if (app.tab !== undefined) {
            settingsRequested(app.tab, screen ?? null);
            return;
        }
        try {
            if (typeof app.execute === "function") {
                app.execute();
            } else if (app.command && app.command.length > 0) {
                fallbackProc.command = app.command;
                fallbackProc.running = false;
                fallbackProc.running = true;
            }
        } catch (e) {
            console.error("Failed to execute app:", e);
        }
    }
}
