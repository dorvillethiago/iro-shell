import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    property var themeData: ({})

    component FakeNode: QtObject {
        property int id: 0
        property string name: "dev"
        property string description: "Device"
        property QtObject audio: QtObject {
            property real volume: 0.5
            property bool muted: false
            property int muteChanges: 0
            property int volumeChanges: 0
            onMutedChanged: muteChanges++
            onVolumeChanged: volumeChanges++
        }
    }
    FakeNode { id: speakers; description: "<img src='" + Quickshell.env("HTTP") + "/device.png'>" }
    FakeNode { id: mic; description: "Mic <img src='" + Quickshell.env("HTTP") + "/mic.png'>" }

    FloatingWindow {
        implicitWidth: 500
        implicitHeight: 700
        Item {
            id: stage
            anchors.fill: parent
            AudioPopover { id: pop; sink: speakers; source: mic; availableSinks: [speakers] }
            ActionCluster { id: cluster; x: 400; sink: speakers }
            Harness { id: t; cases: root.cases }
        }
    }
    property var cases: ({
        "output mute toggles exactly once": function () {
            const n = speakers.audio.muteChanges;
            pop.toggleSinkMute();
            t.wait(200);
            t.eq(speakers.audio.muteChanges - n + t.calls("wpctl set-mute").length, 1, "toggles");
            t.eq(pop.sinkMuted, true);
        },
        "microphone mute toggles exactly once": function () {
            const n = mic.audio.muteChanges, w = t.calls("wpctl set-mute").length;
            pop.toggleSourceMute();
            t.wait(200);
            t.eq(mic.audio.muteChanges - n + t.calls("wpctl set-mute").length - w, 1, "toggles");
            t.eq(pop.sourceMuted, true);
        },
        "sidebar mute toggles exactly once": function () {
            const n = speakers.audio.muteChanges, w = t.calls("wpctl set-mute").length;
            cluster.toggleMute();
            t.wait(200);
            t.eq(speakers.audio.muteChanges - n + t.calls("wpctl set-mute").length - w, 1, "toggles");
        },
        "sidebar scroll stops at 100%": function () {
            speakers.audio.volume = 0.98;
            cluster.adjustVolume(0.05);
            t.wait(200);
            t.eq(speakers.audio.volume, 1);
            t.eq(t.calls("wpctl set-volume"), [], "second step through wpctl");
        },
        "sidebar scroll moves one 5% step": function () {
            speakers.audio.volume = 0.5;
            cluster.adjustVolume(-0.05);
            t.wait(200);
            t.eq(speakers.audio.volume.toFixed(2), "0.45");
            t.eq(t.calls("wpctl set-volume"), []);
        },
        "dragging the volume slider follows the mouse": function () {
            pop.open();
            const area = t.find(pop.volCard, i => t.isType(i, "QQuickMouseArea") && i.height === 32)[0];
            t.input.mousePress(area, area.width * 0.2, 10);
            t.eq(pop.isDraggingSink, true);
            t.input.mouseMove(area, area.width * 0.75, 10);
            t.input.mouseRelease(area, area.width * 0.75, 10);
            t.eq(pop.isDraggingSink, false);
            t.eq(speakers.audio.volume.toFixed(2), "0.75");
            t.wait(() => t.calls("wpctl set-volume").length > 0);
        },
        "without a device, mute falls back to wpctl": function () {
            pop.sink = null;
            cluster.sink = null;
            const w = t.calls("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle").length;
            pop.toggleSinkMute();
            t.wait(() => t.calls("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle").length === w + 1);
            cluster.adjustVolume(0.05);
            t.wait(() => t.calls("wpctl set-volume -l 1.0").length === 1);
        },
        "device names never load remote images": function () {
            t.wait(500);
            t.eq(t.read("http.log"), "");
        }
    })
}
