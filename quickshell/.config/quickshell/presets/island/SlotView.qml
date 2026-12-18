pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../../components"

// What sits beside the workspaces at rest: the slot chosen in Settings (time, date, window,
// system, none), and what plays while music plays, whatever was chosen.
Item {
    id: slot

    property string choice: "time"
    property var theme: ({})
    property string screenName: ""

    readonly property bool playing: MediaState.isPlaying
    readonly property string showing: playing ? "music" : choice
    readonly property bool empty: showing === "none"
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.support_color ?? theme.accent ?? Defaults.accent

    implicitWidth: empty ? 0 : content.implicitWidth
    implicitHeight: 20

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // The focused window on this screen, as niri names it
    readonly property string windowTitle: {
        const ws = Object.values(Niri.workspaces).find(w => w.output === slot.screenName && w.is_active);
        const win = Object.values(Niri.windows).find(w => w.workspace_id === ws?.id && w.is_focused)
            ?? Object.values(Niri.windows).find(w => w.id === ws?.active_window_id);
        return win?.app_id ? (DesktopEntries.heuristicLookup(win.app_id)?.name ?? win.app_id) : "";
    }

    Row {
        id: content
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            visible: slot.showing === "time"
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatTime(clock.date, "hh:mm")
            color: slot.fg
            font.family: Type.mono
            font.pixelSize: Type.body
        }
        Text {
            visible: slot.showing === "date"
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDate(clock.date, "ddd d MMM")
            color: slot.fg
            font.family: Type.sans
            font.pixelSize: Type.body
        }
        Text {
            visible: slot.showing === "window"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 160)
            elide: Text.ElideRight
            text: slot.windowTitle || "Desktop"
            color: slot.windowTitle ? slot.fg : slot.muted
            font.family: Type.sans
            font.pixelSize: Type.body
        }
        // Processor and memory, as two short bars
        Row {
            visible: slot.showing === "system"
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Repeater {
                model: [["cpu", load.cpu], ["mem", load.memory]]
                Row {
                    id: meter
                    required property var modelData
                    spacing: 5
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: meter.modelData[0]
                        color: slot.muted
                        font.family: Type.mono
                        font.pixelSize: Type.badge
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 4
                        radius: 2
                        color: Qt.rgba(slot.muted.r, slot.muted.g, slot.muted.b, 0.3)
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, meter.modelData[1]))
                            height: parent.height
                            radius: 2
                            color: slot.accent
                            Behavior on width { NumberAnimation { duration: Motion.durNormal } }
                        }
                    }
                }
            }
        }
        // Music: the cover and the sound's bars
        Row {
            visible: slot.showing === "music"
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                radius: 5
                color: Qt.rgba(slot.muted.r, slot.muted.g, slot.muted.b, 0.25)
                clip: true
                Image {
                    anchors.fill: parent
                    source: MediaState.artUrl
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 64
                    asynchronous: true
                }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2.5
                        height: 3 + 9 * Math.max(0, Math.min(1, AudioSpectrum.levels[index] ?? 0))
                        radius: 1.25
                        color: slot.accent
                        Behavior on height { NumberAnimation { duration: 90 } }
                    }
                }
            }
        }
    }

    // Processor and memory use, read only while shown
    QtObject {
        id: load
        property real cpu: 0
        property real memory: 0
        property var last: null
    }
    FileView {
        id: stat
        path: "/proc/stat"
        printErrors: false
        onLoaded: {
            const f = text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
            const idle = f[3] + (f[4] ?? 0), total = f.reduce((a, b) => a + b, 0);
            if (load.last) {
                const dt = total - load.last.total;
                load.cpu = dt > 0 ? 1 - (idle - load.last.idle) / dt : 0;
            }
            load.last = { idle, total };
        }
    }
    FileView {
        id: mem
        path: "/proc/meminfo"
        printErrors: false
        onLoaded: {
            const get = k => Number((text().match(new RegExp("^" + k + ":\\s+(\\d+)", "m")) ?? [0, 0])[1]);
            const total = get("MemTotal");
            load.memory = total > 0 ? 1 - get("MemAvailable") / total : 0;
        }
    }
    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: slot.showing === "system" && slot.visible
        onTriggered: {
            stat.reload();
            mem.reload();
        }
    }
}
