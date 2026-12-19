pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../components"
import "."

// For tuning the rest view's line: what it hears and decides, live, and a log of it for Claude
// ("@@line" in the shell's log). Off: to use it, uncomment the three places marked "LineDebug"
// (AudioSpectrum.debugView, the "linedebug" IPC in shell.qml, the window in presets/island/
// Preset.qml), reload and run `qs ipc call linedebug toggle`. Nothing is saved.
PanelWindow {
    id: debug
    required property RestView rest
    color: "transparent"
    anchors.top: true
    anchors.right: true
    margins.top: 70
    margins.right: 24
    implicitWidth: 300
    implicitHeight: card.height
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-line-debug"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    readonly property color fg: Defaults.foreground
    readonly property color muted: Defaults.foregroundMuted
    readonly property color accent: Defaults.accent

    component Row1: Item {
        id: row
        property string label
        property real value: 0          // 0 to 1 for the bar
        property string text
        property color tone: debug.fg
        width: parent.width
        height: 20
        Text { text: row.label; color: debug.muted; font.family: Type.sans; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
        Rectangle {
            x: 104
            anchors.verticalCenter: parent.verticalCenter
            width: 120
            height: 6
            radius: 3
            color: Qt.rgba(1, 1, 1, 0.1)
            Rectangle { width: parent.width * Math.max(0, Math.min(1, row.value)); height: parent.height; radius: 3; color: row.tone }
        }
        Text { anchors.right: parent.right; text: row.text; color: debug.fg; font.family: Type.mono; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
    }

    // And a log for Claude, ten lines a second into the shell's log while it shows:
    // grep "@@line" in the newest quickshell log
    Timer {
        interval: 100
        repeat: true
        running: debug.visible
        onTriggered: {
            const r = debug.rest;
            console.warn("@@line " + [Date.now() % 1000000, MediaState.title.slice(0, 24).replace(/ /g, "_"),
                "playing=" + (r.playing ? 1 : 0), "bass=" + AudioSpectrum.bass.toFixed(4), "peak=" + r.bassPeak.toFixed(4),
                "kick=" + (AudioSpectrum.bass / Math.max(1e-6, r.bassPeak)).toFixed(2), "here=" + r.bassHere.toFixed(2),
                "there=" + r.bassThere.toFixed(2), "gone=" + r.absence.toFixed(2), "drop=" + r.drop.toFixed(2), "pace=" + r.speed.toFixed(2), "base=" + (r.lately / Math.max(1e-6, r.peak)).toFixed(2), "beat=" + r.beat.toFixed(2), "snare=" + r.snare.toFixed(2), "snraw=" + AudioSpectrum.snare.toFixed(4),
                "steady=" + r.steady.toFixed(2), "height=" + r.lineHeight.toFixed(2), "lit=" + r.lit.toFixed(2)].join(" "));
        }
    }

    Rectangle {
        id: card
        width: parent.width
        height: column.implicitHeight + 28
        radius: 14
        color: Qt.rgba(0.05, 0.05, 0.06, 0.92)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        Column {
            id: column
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 4
            Text { text: "Music line"; color: debug.fg; font.family: Type.sans; font.pixelSize: 13; font.weight: Type.strong; bottomPadding: 4 }
            Row1 { label: "Playing"; value: debug.rest.playing ? 1 : 0; text: debug.rest.playing ? "yes" : "no" }
            Row1 { label: "Bass, raw"; value: AudioSpectrum.bass / Math.max(1e-6, debug.rest.bassPeak); text: AudioSpectrum.bass.toFixed(4) }
            Row1 { label: "Bass peak"; value: debug.rest.bassPeak / 0.08; text: debug.rest.bassPeak.toFixed(4) }
            Row1 { label: "Bass there"; value: debug.rest.bassThere; text: debug.rest.bassThere.toFixed(2); tone: debug.accent }
            Row1 { label: "Pace"; value: (debug.rest.speed - debug.rest.slowest) / Math.max(1e-6, debug.rest.fastest + debug.rest.dropPace - debug.rest.slowest); text: debug.rest.speed.toFixed(2) + "x"; tone: debug.accent }
            Row1 { label: "Bass gone"; value: debug.rest.absence; text: debug.rest.absence.toFixed(2) }
            Row1 { label: "Drop boost"; value: debug.rest.drop; text: debug.rest.drop.toFixed(2); tone: debug.accent }
            Row1 { label: "Baseline"; value: debug.rest.lately / Math.max(1e-6, debug.rest.peak); text: (debug.rest.lately / Math.max(1e-6, debug.rest.peak)).toFixed(2) + " of peak" }
            Row1 { label: "Beat"; value: debug.rest.beat; text: debug.rest.beat.toFixed(2) }
            Row1 { label: "Snare"; value: debug.rest.snare; text: debug.rest.snare.toFixed(2) + "  raw " + AudioSpectrum.snare.toFixed(4); tone: debug.accent }
            Row1 { label: "Sound there"; value: Math.min(1, debug.rest.steady * 4); text: debug.rest.steady.toFixed(2) }
            Row1 { label: "Wiggle height"; value: debug.rest.lineHeight; text: debug.rest.lineHeight.toFixed(2) + (debug.rest.lineHeight > debug.rest.beat + 0.005 ? " floor" : " beat") }
            Row1 { label: "Lit"; value: debug.rest.lit; text: Math.round(debug.rest.lit * 100) + "%" }
        }
    }
}
