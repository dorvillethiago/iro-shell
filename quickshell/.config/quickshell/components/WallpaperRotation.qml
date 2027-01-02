import QtQuick
import Quickshell
import Quickshell.Io

// Changes the wallpaper by itself, to another picture of the collection that rotates: every hour,
// day or week, as chosen in Settings > Wallpaper. A new day starts at 5 in the morning, so staying
// up late brings no change, and the first unlock or login of the day does.
// It waits while the screen is locked (niri starts nothing then, so swaybg couldn't change) and
// while a window is full screen. A wallpaper picked by hand stays until the next change is due.
// The lock knows nothing of this: lock.sh's own marker says whether it is locked, and it is only
// looked at when a change is due.
Scope {
    id: changer     // not "rotation": every Item has one of its own

    property var themeData: ({})
    property string marker: Quickshell.env("XDG_RUNTIME_DIR") + "/iro-lock.ready"
    property var now: () => new Date()      // the tests have their own
    property int settle: 3000               // after login, so its own fade is through
    property int afterUnlock: 1500          // the lock has left by then, and the change is seen

    readonly property bool on: store.rotates !== null
    readonly property string every: UserSettings.values.wallpaper_every ?? "day"
    readonly property bool covered: Quickshell.screens.some(s => Compositor.fullscreenOn(s))
    property bool started: false
    property bool working: false            // from the scan until the picture is set
    property string picking: ""
    property int failures: 0                // in a row, for one change

    WallpaperCollections { id: store }
    readonly property alias collections: store

    // Which hour, day or week a moment is in; a change is due when it isn't the last change's
    function slot(date: date): string {
        if (every === "hour") return Qt.formatDateTime(date, "yyyy-MM-dd hh");
        const d = new Date(date.getFullYear(), date.getMonth(), date.getDate() - (date.getHours() < 5 ? 1 : 0));
        if (every === "week") d.setDate(d.getDate() - (d.getDay() + 6) % 7);    // its Monday
        return every + Qt.formatDate(d, "yyyy-MM-dd");
    }
    // Turned on for another collection, it changes at once: you see what you get
    function due(): bool {
        return on && (state.of !== store.rotates || slot(new Date(state.at)) !== slot(now()));
    }
    function locked(): bool {
        markerFile.reload();
        markerFile.waitForJob();
        return markerFile.loaded;
    }
    function check(): void {
        if (!started || working || !UserSettings.ready || !due() || covered || locked()) return;
        const lib = library.item as WallpaperLibrary;
        if (!lib || lib.changing) return;       // the next minute asks again
        working = true;
        lib.reloadList();
        lib.scan();     // what is really there
    }

    onOnChanged: {
        if (!on && started) save({ at: state.at, of: null, used: [] });     // on again, it starts at once
        Qt.callLater(check);     // once the library is there
    }
    onEveryChanged: check()
    onCoveredChanged: if (!covered) check()
    Connections {
        target: store
        function onRotatesChanged(): void { Qt.callLater(changer.check); }
    }
    Connections {
        target: UserSettings
        function onReadyChanged(): void { changer.check(); }
    }
    Timer {
        interval: changer.settle
        running: true
        onTriggered: {
            changer.started = true;
            changer.check();
        }
    }
    SystemClock {
        enabled: changer.on
        precision: SystemClock.Minutes
        onDateChanged: changer.check()
    }
    // There only while locked; watched from the look that found it, so its going is the unlock
    FileView {
        id: markerFile
        path: changer.marker
        watchChanges: true
        printErrors: false
        onFileChanged: unlocked.restart()
    }
    Timer {
        id: unlocked
        interval: changer.afterUnlock
        onTriggered: changer.check()
    }

    // ---- Which one: each once before any comes again, in no order, and never the one in use
    property var state: ({ at: 0, of: null, used: [] })
    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/theme/wallpaper-rotation.json"
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            const s = JSON.parse(stateFile.text());
            if (typeof s.at === "number" && Array.isArray(s.used)) state = { at: s.at, of: s.of ?? null, used: s.used };
        } catch (e) {}      // none yet
    }
    function save(next: var): void {
        state = next;
        stateFile.setText(JSON.stringify(next) + "\n");
    }

    function choose(list: var, active: string): var {
        const file = w => store.fileName(w.path);
        const names = store.rotates === "" ? null : store.find(store.rotates)?.pictures ?? [];
        const all = list.filter(w => file(w) !== store.fileName(active) && (names === null || names.includes(file(w))));
        const fresh = all.filter(w => !state.used.includes(file(w)));
        const from = fresh.length > 0 ? fresh : all;
        return { picture: from[Math.floor(Math.random() * from.length)] ?? null, again: fresh.length === 0 };
    }
    function pick(): void {
        const lib = library.item as WallpaperLibrary;
        if (!lib || !on || lib.changing) {      // turned off, or one picked by hand, meanwhile
            working = false;
            return;
        }
        const next = choose(lib.wallpapersList, lib.activePath);
        // The one in use has had its turn too, whoever picked it
        const shown = store.fileName(lib.activePath);
        save({ at: state.at, of: state.of, used: (next.again ? [] : state.used.filter(n => n !== shown)).concat([shown]) });
        if (next.picture === null) {            // nothing else in it
            done("");
            return;
        }
        picking = next.picture.path;
        lib.selectWallpaper(picking);
    }
    function done(path: string): void {
        working = false;
        picking = "";
        failures = 0;
        save({ at: now().getTime(), of: store.rotates, used: path === "" ? state.used : state.used.concat([store.fileName(path)]) });
    }
    // Another one in a minute; after three, not before the next change is due
    function failed(): void {
        const name = store.fileName(picking);
        working = false;
        picking = "";
        if (++failures >= 3) done("");
        else save({ at: state.at, of: state.of, used: state.used.concat([name]) });
    }

    LazyLoader {
        id: library
        active: changer.on
        WallpaperLibrary {
            id: lib
            themeData: changer.themeData
            property bool wrong: false
            onIsRefreshingChanged: if (!isRefreshing && changer.working && changer.picking === "") changer.pick()
            onFailed: message => wrong = message !== ""
            // `failed` comes right after this turns false
            onSettingChanged: {
                if (setting || changer.picking === "") return;
                Qt.callLater(() => lib.wrong ? changer.failed() : changer.done(changer.picking));
            }
        }
    }
}
