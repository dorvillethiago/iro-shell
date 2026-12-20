pragma Singleton

import QtQuick
import Quickshell

// What the desktop's layout tells the rest of the shell about each screen, so nothing else works
// it out from sidebar_width. Today the chassis in shell.qml reports; later the active preset does.
// A report is any object with:
//   screenName                               the screen it is on
//   insets   { left, top, right, bottom }    what windows keep clear of (niri's zones)
//   opening  { x, y, width, height, radius } where windows show now; it moves as Settings widens the frame
//   settingsArea [x, y, width, height]       where Settings' pages go, or null for nowhere
//   popoverAnchor(name) { x, y, align }      where a side popover opens: beside the edge at x, with
//                                            its top ("top") or bottom ("bottom") at y; null: not here
//   settingsCard: bool                       whether Settings draws its own card there (the layout has no glass behind it)
//   closePanels()                            puts away its own panels
//   handle(target, action): bool             IPC meant for the layout; false if it has no such part.
//                                            Asked first for hub (Mod+S), calendar, launcher, wallpapers, audio,
//                                            network, bluetooth, brightness and notifications; what it
//                                            doesn't take, the shell's own surface does.
// And, optionally (left out: the shell's):
//   toasts: "shell" | "own"                  "own": the layout shows notifications as they come
//                                            (Moments), and the shell's toasts stay away from its screen
//   passwords: "shell" | "own"               "own": the layout asks for passwords (Passwords) in
//                                            its own place on its screen, not PolkitDialog
// What a report leaves out is today's layout, with a warning. Read in a binding, all of it follows.
Singleton {
    id: frame

    property var themeData: ({})
    property var reports: []
    readonly property var parts: ["screenName", "insets", "opening", "settingsArea", "settingsCard", "popoverAnchor", "closePanels", "handle"]

    function attach(report): void {
        if (reports.includes(report))
            return;
        const missing = parts.filter(p => report[p] === undefined);
        if (missing.length > 0)
            console.warn("Frame: a report without " + missing.join(", ") + "; today's layout stands in");
        reports = reports.concat([report]);
    }
    function detach(report): void {
        reports = reports.filter(r => r !== report);
    }
    function reportFor(name: string): var {
        return reports.find(r => r.screenName === name) ?? null;
    }

    // Today's layout: the side bar on the left, the frame all round
    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int side: themeData.sidebar_width ?? 50
    function screenSize(name: string): var {
        const s = Quickshell.screens.find(s => s.name === name);
        return [s?.width ?? 0, s?.height ?? 0];
    }

    function insets(name: string): var {
        return reportFor(name)?.insets ?? { left: side + pad, top: pad, right: pad, bottom: pad };
    }
    function opening(name: string): var {
        const r = reportFor(name);
        if (r?.opening)
            return r.opening;
        const [w, h] = screenSize(name), i = insets(name);
        return { x: i.left, y: i.top, width: w - i.left - i.right, height: h - i.top - i.bottom, radius: themeData.container_radius ?? 16 };
    }
    function settingsArea(name: string): var {
        const r = reportFor(name);
        if (r && r.settingsArea !== undefined)
            return r.settingsArea;
        const [w, h] = screenSize(name), width = SettingsTabs.panelWidth;
        return [w - pad - side - width, pad, width, h - pad * 2];
    }
    function settingsCard(name: string): bool {
        return reportFor(name)?.settingsCard ?? false;
    }
    function popoverAnchor(name: string, popover: string): var {
        const r = reportFor(name);
        if (typeof r?.popoverAnchor === "function")
            return r.popoverAnchor(popover);
        return popover === "calendar" ? { x: side + pad, y: pad * 3 + 12, align: "top" }
                                      : { x: side + pad, y: screenSize(name)[1] - pad, align: "bottom" };
    }
    function ownsToasts(name: string): bool {
        return reportFor(name)?.toasts === "own";
    }
    function ownsPasswords(name: string): bool {
        return reportFor(name)?.passwords === "own";
    }
    function closePanels(): void {
        for (const r of reports)
            if (typeof r.closePanels === "function")
                r.closePanels();
    }
    // On the screen with the focused workspace, as the keys are
    function handle(target: string, action: string): bool {
        const r = reportFor(Niri.focusedScreen()) ?? reports[0] ?? null;
        return typeof r?.handle === "function" && r.handle(target, action) === true;
    }
}
