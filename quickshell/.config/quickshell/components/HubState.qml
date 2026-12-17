pragma Singleton

import QtQuick
import Quickshell

// The hub: the right frame, widened into a bar with Iro's actions and the apps' tray icons.
// It opens with a click on the right frame, with Mod+S, and with niri's overview;
// touching the edge opens nothing. The bar is HubBar.qml. See docs/quickshell.md ("The hub").
Singleton {
    id: hub

    property bool isOpen: false
    property string screen: ""     // name of the screen it is open on
    // "hover": opened by a click, closes when the pointer leaves; "key": stays until the pointer
    // has come and gone; "overview": stays while niri's overview shows
    property string by: ""
    property string view: ""       // the card beside the bar: "" | "screenshot" | "tray"
    property var trayItem: null    // the app whose menu is shown, when view is "tray"
    property var colors: []        // the last colors picked, newest first, as #rrggbb

    // How long the pointer may be away before a hub opened by hovering closes.
    readonly property int grace: 300

    signal opened()     // the shell closes its other popovers

    function open(screenName: string, how: string): void {
        if (!isOpen || screen !== screenName) {
            view = "";
            trayItem = null;
        }
        screen = screenName ?? "";
        isOpen = true;
        // A hub the user asked for stays; hovering never demotes it.
        by = (how === "hover" && by === "key") ? "key" : how;
        opened();
    }
    // The pointer came to a hub opened with the key: from now on, leaving closes it.
    function adopt(): void {
        if (isOpen && by === "key") by = "hover";
    }
    function close(): void {
        isOpen = false;
        by = "";
        view = "";
        trayItem = null;
    }
    function toggle(screenName: string): void {
        if (isOpen) close();
        else open(screenName, "key");
    }
    // Opens a card beside the bar; asking for the one already shown closes it.
    function show(name: string, item): void {
        if (view === name && trayItem === (item ?? null)) {
            view = "";
            trayItem = null;
        } else {
            view = name;
            trayItem = item ?? null;
        }
    }
    function back(): void {
        view = "";
        trayItem = null;
    }

    // niri's overview opens the hub on the focused screen, and closing it puts away a hub that
    // it opened. A hub open already stays as it was.
    function followOverview(shown: bool): void {
        if (shown && !isOpen) open(focusedScreen(), "overview");
        else if (!shown && isOpen && by === "overview") close();
    }
    Connections {
        target: Niri
        function onOverviewOpenChanged() { hub.followOverview(Niri.overviewOpen); }
    }

    // The screen with the focused workspace, for the key.
    function focusedScreen(): string {
        for (const id in Niri.workspaces) {
            const w = Niri.workspaces[id];
            if (w.is_focused && w.output) return w.output;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
    }

    // The parts of a screen's right edge that are a wall: where no other screen continues past
    // it, so the pointer stops there. Spans run from the top of that screen, in logical pixels.
    // `screens`: [{ name, x, y, width, height }].
    function wallSpans(name: string, screens): var {
        const s = screens.find(o => o.name === name);
        if (!s) return [];
        const right = s.x + s.width;
        let spans = [[s.y, s.y + s.height]];
        for (const o of screens) {
            if (o === s || Math.abs(o.x - right) > 1) continue;
            const next = [];
            for (const [a, b] of spans) {
                if (o.y + o.height <= a || o.y >= b) { next.push([a, b]); continue; }
                if (o.y > a) next.push([a, o.y]);
                if (o.y + o.height < b) next.push([o.y + o.height, b]);
            }
            spans = next;
        }
        return spans.filter(([a, b]) => b - a >= 1).map(([a, b]) => [a - s.y, b - s.y]);
    }
    function isWall(spans, y: real): bool {
        return spans.some(([a, b]) => y >= a && y < b);
    }
    function screenList(): var {
        return Quickshell.screens.map(s => ({ name: s.name, x: s.x, y: s.y, width: s.width, height: s.height }));
    }
}
