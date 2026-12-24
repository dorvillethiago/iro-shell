import QtQuick
import Quickshell
import "components"
import "components/island"

// The island's bubble coming home to rest (IslandShape): it shrinks and joins the edge in one move,
// a few pixels too far first
ShellRoot {
    id: root
    property string view: "rest"        // "rest", "hover" (on the edge) or "panel" (floats)
    readonly property real bottomEdge: shape.body.y + shape.body.height

    FloatingWindow {
        id: win
        implicitWidth: 800
        implicitHeight: 600
        IslandShape {
            id: shape
            notch: root.view !== "panel"
            margin: 13
            radius: 22
            centerX: 400
            resting: root.view === "rest"
            contentWidth: ({ rest: 110, hover: 480, panel: 340 })[root.view]
            contentHeight: ({ rest: 20, hover: 84, panel: 366 })[root.view]
            padding: root.view === "rest" ? 14 : 24
            verticalPadding: ({ rest: 7, hover: 12, panel: 24 })[root.view]
        }
        Harness {
            id: t
            readonly property var body: shape.body
            function atRest(): bool {
                return !shape.resizing && shape.detach === 0 && body.width === 138 && root.bottomEdge === 34 && shape.paddingNow === 7;
            }
            function floats(): bool {
                return !shape.resizing && shape.detach === 1 && body.y === 13 && body.height === 414 && body.width === 388;
            }
            cases: ({
                "closing, it shrinks and joins the edge together, a few pixels too far, then settles": function () {
                    const pace = Motion.speedFactor;
                    try {
                        t.wait(atRest, "starts on the edge");
                        Motion.setSpeed(2);
                        for (const from of ["panel", "hover"]) {
                            root.view = from;
                            t.wait(() => from === "panel" ? floats() : !shape.resizing && body.width === 528, from);
                            root.view = "rest";
                            let narrow = 999, low = 999, apart = 0, past = 0;
                            t.wait(() => {
                                narrow = Math.min(narrow, body.width);
                                low = Math.min(low, root.bottomEdge);
                                past = Math.min(past, shape.detach);
                                if (from === "panel")
                                    apart = Math.max(apart, Math.abs(shape.detach - Math.max(0, body.width - 138) / 250));
                                return atRest();
                            }, "home from the " + from);
                            t.ok(narrow < 134 && narrow >= 131.9, "the bounce, across: " + narrow);
                            t.ok(low < 31.5 && low >= 29.9, "and down: " + low);
                            t.ok(apart < 0.04, "size and edge move as one: " + apart);
                            t.ok(past > -0.001, "the edge itself isn't overshot: " + past);
                        }
                    } finally {
                        Motion.setSpeed(pace);
                    }
                },
                "opened again on its way home, it floats and stays there": function () {
                    const pace = Motion.speedFactor;
                    try {
                        Motion.setSpeed(2);
                        for (const pause of [0, 100, 600]) {    // at once, while it shrinks, as it bounces
                            root.view = "panel";
                            t.wait(floats, "open");
                            root.view = "rest";
                            t.wait(pause);
                            root.view = "panel";
                            t.wait(1300);
                            t.ok(floats(), "after " + pause + " ms: " + shape.detach + ", " + body.width + "×" + body.height);
                        }
                    } finally {
                        Motion.setSpeed(pace);
                        root.view = "rest";
                        t.wait(atRest);
                    }
                },
                "the hover card never leaves the edge": function () {
                    const pace = Motion.speedFactor;
                    try {
                        Motion.setSpeed(1);
                        root.view = "hover";
                        t.wait(() => !shape.resizing && body.width === 528);
                        root.view = "rest";
                        let off = 0;
                        t.wait(() => { off = Math.max(off, Math.abs(shape.detach)); return atRest(); });
                        t.eq(off, 0);
                    } finally {
                        Motion.setSpeed(pace);
                    }
                },
                "on the bottom edge it comes home to the edge too": function () {
                    shape.edge = "bottom";
                    root.view = "panel";
                    t.wait(() => shape.detach === 1 && !shape.resizing);
                    root.view = "rest";
                    t.wait(() => shape.detach === 0 && !shape.resizing && body.y === win.height - 34);
                    shape.edge = "top";
                }
            })
        }
    }
}
