pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Fades to a new wallpaper. swaybg shows the wallpaper and can't fade, so for a change this
// opens a cover on each screen, on the background layer (the one niri's blur reads, above
// the swaybg already there), with the new picture, and:
// 1. fades the cover in over the old swaybg  2. starts a swaybg with the same picture, which
// stops the old one  3. closes the cover. Each handover is between identical pictures.
// The Wallpaper page starts it on a click; wallpaper.py asks over IPC (`wallpaper change`).
// At login (`wallpaper start`) there's no swaybg yet: the picture fades in over niri's own
// background, slowly and evenly, once the shell's chassis has arrived (chassisArriving).
// While the shell runs it alone starts swaybg, so changes can't race: one asked for during
// a fade follows it.
Singleton {
    id: fade

    property string to: ""
    property string shown: ""     // what swaybg shows, as far as this shell knows
    property string pending: ""
    property bool covering: false
    property bool started: false
    property bool faded: false
    property bool loginFade: false
    // The shell's chassis is still coming in; a login fade follows it.
    property bool chassisArriving: false
    onChassisArrivingChanged: checkLoaded()
    // At login the whole screen comes out of black, which reads as a cut when it is quick: never
    // under 800 ms while there is motion at all, and evenly in and out.
    readonly property int duration: loginFade && Motion.durWallpaper > 0 ? Math.max(800, Motion.durWallpaper) : Motion.durWallpaper
    readonly property int easing: loginFade ? Motion.easeInOut : Motion.easeStandard
    property bool showing: false   // our own flag: Process.running turns true late
    readonly property bool busy: covering || showing
    readonly property var covers: perScreen.instances.map(l => l.item).filter(w => w)
    readonly property string script: Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py"
    onCoversChanged: checkLoaded()

    // At login, before any swaybg.
    function start(picture: string): void {
        if (busy || picture === "")
            return;
        shown = "";
        loginFade = true;
        change(picture);
    }


    function change(picture: string): void {
        if (picture === "" || (busy ? picture === to : picture === shown))
            return;
        if (busy) {
            pending = picture;
            return;
        }
        to = picture;
        if (Motion.durWallpaper === 0) {
            show();
            return;
        }
        started = false;
        faded = false;
        covering = true;
        giveUp.restart();
    }

    function show(): void {
        showing = true;
        showProc.command = ["python3", script, "--show", to];
        showProc.running = true;
    }

    // Status, not events: an image reloads once its window has its size, and says Ready again.
    function checkLoaded(): void {
        if (!covering || started || (loginFade && chassisArriving) || covers.length !== Quickshell.screens.length || !covers.every(w => w.loaded && w.drawn))
            return;
        started = true;
        giveUp.stop();
        faded = true;   // 1.
        afterFade.start();
    }

    // A picture that can't be read, or doesn't load in time: no fade, just the new wallpaper.
    function abandon(): void {
        if (!covering || started)
            return;
        started = true;
        giveUp.stop();
        covering = false;
        loginFade = false;
        show();
    }

    function finish(): void {
        covering = false;
        loginFade = false;
        if (pending !== "") {
            const next = pending;
            pending = "";
            Qt.callLater(() => fade.change(next));   // once the old cover is gone
        }
    }

    Timer {
        id: giveUp
        interval: 5000
        onTriggered: fade.abandon()
    }
    // 2. A swaybg with the picture the cover now shows; it stops the old one.
    Timer {
        id: afterFade
        interval: fade.duration + 50
        onTriggered: fade.show()
    }
    Process {
        id: showProc
        onExited: {
            fade.showing = false;
            fade.shown = fade.to;
            if (fade.covering)
                release.start();
            else if (fade.pending !== "")
                fade.finish();
        }
    }
    // 3. --show returns once swaybg has drawn; a moment more, then the cover goes.
    Timer {
        id: release
        interval: 200
        onTriggered: fade.finish()
    }

    Variants {
        id: perScreen
        model: Quickshell.screens

        LazyLoader {
            id: loader
            required property var modelData
            active: fade.covering

            PanelWindow {
                id: win
                readonly property bool loaded: picture.status === Image.Ready
                onLoadedChanged: fade.checkLoaded()
                // Shown on screen at least once, so the fade isn't spent before anyone sees it.
                property bool drawn: false
                onDrawnChanged: fade.checkLoaded()
                readonly property bool broken: picture.status === Image.Error
                onBrokenChanged: if (broken) fade.abandon()
                screen: loader.modelData
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Background
                WlrLayershell.namespace: "iro-wallpaper-fade"
                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                Connections {
                    target: picture.Window.window
                    enabled: !win.drawn
                    ignoreUnknownSignals: true
                    function onFrameSwapped() {
                        win.drawn = true;
                    }
                }

                // Fills the screen as swaybg's "fill" does: scaled to cover, centred.
                Image {
                    id: picture
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    asynchronous: true
                    sourceSize: Qt.size(win.width * loader.modelData.devicePixelRatio, win.height * loader.modelData.devicePixelRatio)
                    source: fade.to === "" ? "" : "file://" + fade.to
                    opacity: fade.faded ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: fade.duration
                            easing.type: fade.easing
                        }
                    }
                }
            }
        }
    }
}
