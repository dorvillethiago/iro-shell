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
    FakeNode { id: monitorNode; name: "iro-mic-monitor" }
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
    // The sliders' own mouse areas; a value sits between the knob's half-widths at either end
    function sliders(): var { return t.find(pop.inCard, i => t.isType(i, "QQuickMouseArea") && i.height === 28 && i.width > 200); }
    function at(area, share): real { return 8 + (area.width - 16) * share; }
    function marks(): int { return t.find(cluster, i => t.isType(i, "QQuickRectangle") && i.width === 7 && String(i.color) === String(cluster.urgentColor)).length; }
    function clickListen(): void {
        t.click(t.find(t.textItem(pop.inCard, "Listen to mic").parent, i => t.isType(i, "QQuickMouseArea"))[0]);
    }
    function boostSaved(): var { return JSON.parse(t.read(".config/dotfiles/settings.json")).volume_boost; }
    function clickBoost(): void {
        t.click(t.find(t.textItem(pop.volCard, "Allow above 100%").parent, i => t.isType(i, "QQuickMouseArea"))[0]);
    }
    function track(): var { return t.find(pop.volCard, i => t.isType(i, "QQuickMouseArea") && i.height === 28 && i.width > 200)[0]; }
    function drag(share): void {
        const area = track();
        t.input.mousePress(area, at(area, 0.2), 10);
        t.input.mouseMove(area, at(area, share), 10);
        t.input.mouseRelease(area, at(area, share), 10);
    }
    function fill(): real {
        t.wait(400);
        const slider = track().parent;
        return (slider.place(slider.shown) - slider.knobSize / 2) / (slider.width - slider.knobSize);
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
            const area = root.track();
            t.input.mousePress(area, root.at(area, 0.2), 10);
            t.eq(pop.isDraggingSink, true);
            t.input.mouseMove(area, root.at(area, 0.75), 10);
            t.input.mouseRelease(area, root.at(area, 0.75), 10);
            t.eq(pop.isDraggingSink, false);
            t.eq(speakers.audio.volume.toFixed(2), "0.75");
            t.wait(() => t.calls("wpctl set-volume").length > 0);
        },
        "listening to the mic is off until asked for": function () {
            t.eq(MicMonitor.on, false);
            t.eq(t.calls("setpriv"), []);
            pop.open();
            t.eq(root.sliders().length, 1, "only the mic level");
            t.eq(root.marks(), 0, "mark on the bar");
        },
        "clicking the switch starts one loopback, quietly": function () {
            root.clickListen();
            t.wait(() => t.calls("setpriv").length === 1);
            const cmd = t.calls("setpriv")[0];
            t.ok(cmd.includes("--pdeathsig TERM pw-loopback"), "dies with the shell");
            t.ok(cmd.includes("channelVolumes=[ 0.027000 0.027000 ]"), "starts at 30%");
            t.ok(cmd.includes("state.restore-props=false"), "forgets the last volume");
            t.eq(MicMonitor.on, true);
            t.eq(MicMonitor.volume, 0.3);
            t.eq(root.marks(), 1, "mark on the bar");
        },
        "its slider changes only the loopback": function () {
            MicMonitor.node = monitorNode;
            t.wait(50);
            const before = [mic.audio.volumeChanges, speakers.audio.volumeChanges, t.calls("wpctl").length];
            t.eq(root.sliders().length, 2);
            const area = root.sliders()[1];
            t.input.mousePress(area, root.at(area, 0.2), 10);
            t.input.mouseMove(area, root.at(area, 0.6), 10);
            t.input.mouseRelease(area, root.at(area, 0.6), 10);
            t.eq(monitorNode.audio.volume.toFixed(1), "0.6");
            MicMonitor.setVolume(7);
            t.eq(monitorNode.audio.volume, 1, "capped");
            t.wait(100);
            t.eq([mic.audio.volumeChanges, speakers.audio.volumeChanges, t.calls("wpctl").length], before, "mic and master");
        },
        "closing the popover keeps it on": function () {
            pop.closeInstant();
            t.wait(100);
            t.eq(MicMonitor.on, true);
            pop.open();
        },
        "clicking again stops it without an error": function () {
            root.clickListen();
            t.eq(MicMonitor.on, false);
            t.wait(() => !MicMonitor.stopping);
            t.eq(MicMonitor.error, "");
            t.eq(root.sliders().length, 1);
            t.eq(root.marks(), 0);
        },
        "off and on at once never leaves two running": function () {
            const n = t.calls("setpriv").length;
            MicMonitor.turnOn();
            t.wait(() => t.calls("setpriv").length === n + 1);
            MicMonitor.toggle();
            MicMonitor.toggle();
            t.eq(MicMonitor.on, false, "ignored while the old one stops");
            t.wait(() => !MicMonitor.stopping);
            t.wait(100);
            t.eq(t.calls("setpriv").length, n + 1);
            t.eq(MicMonitor.error, "");
        },
        "if the loopback dies, the switch goes off and says so": function () {
            MicMonitor.turnOn();
            t.wait(200);
            t.run("touch", t.home + "/stop-loopback");
            t.wait(() => !MicMonitor.on);
            t.textItem(pop.inCard, "Listening stopped: the audio server closed it");
        },
        "a missing pw-loopback names the package": function () {
            t.run("sh", "-c", "echo 127 >$HOME/loopback.code; rm -f $HOME/stop-loopback");
            t.wait(() => t.read("loopback.code") !== "");
            root.clickListen();
            t.wait(() => !MicMonitor.on);
            t.textItem(pop.inCard, "pw-loopback is missing: install pipewire-utils");
        },
        "unplugging the mic turns it off": function () {
            t.run("sh", "-c", "rm -f $HOME/loopback.code $HOME/stop-loopback");
            t.wait(() => t.read("loopback.code") === "");
            MicMonitor.turnOn();
            t.eq(MicMonitor.error, "", "old error cleared");
            t.wait(200);
            pop.source = null;
            t.eq(MicMonitor.on, false);
            t.wait(() => !MicMonitor.stopping);
            pop.source = mic;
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
        },
        "above 100% is off until asked for": function () {
            pop.sink = speakers;
            cluster.sink = speakers;
            pop.open();
            UserSettings.load();
            t.wait(() => UserSettings.ready);
            speakers.audio.volume = 0.98;
            pop.stepSinkVolume(0.05);
            t.eq(speakers.audio.volume, 1);
            root.drag(1);
            t.eq(speakers.audio.volume.toFixed(2), "1.00");
        },
        "a step up leaves a louder volume alone, a step down doesn't": function () {
            speakers.audio.volume = 1.53;
            pop.stepSinkVolume(0.05);
            cluster.adjustVolume(0.05);
            t.eq(speakers.audio.volume, 1.53);
            cluster.adjustVolume(-0.05);
            t.eq(speakers.audio.volume, 1);
        },
        "the switch is saved and lets the slider and the bar reach 150%": function () {
            root.clickBoost();
            t.wait(() => !UserSettings.saving);
            t.eq(root.boostSaved(), true);
            root.drag(0.5);
            t.eq(speakers.audio.volume.toFixed(2), "0.75");
            root.drag(1);
            t.eq(speakers.audio.volume.toFixed(2), "1.50");
            t.eq(root.fill().toFixed(2), "1.00", "full at 150%");
            speakers.audio.volume = 1;
            t.eq(root.fill().toFixed(2), "0.67");
            cluster.adjustVolume(0.05);
            t.eq(speakers.audio.volume.toFixed(2), "1.05");
            speakers.audio.volume = 1.48;
            pop.stepSinkVolume(0.05);
            t.eq(speakers.audio.volume.toFixed(2), "1.50");
            t.wait(() => t.calls("wpctl set-volume @DEFAULT_AUDIO_SINK@ 150%").length > 0);
            cluster.sink = null;
            cluster.adjustVolume(0.05);
            t.wait(() => t.calls("wpctl set-volume -l 1.5").length === 1);
            cluster.sink = speakers;
        },
        "the microphone still stops at 100%": function () {
            pop.setSourceVolume(1.4);
            t.eq(mic.audio.volume, 1);
        },
        "turning it off goes back to 100%, and leaves less alone": function () {
            speakers.audio.volume = 1.5;
            root.clickBoost();
            t.eq(speakers.audio.volume, 1);
            t.wait(() => !UserSettings.saving);
            t.eq(root.boostSaved(), undefined);
            root.clickBoost();
            speakers.audio.volume = 0.4;
            root.clickBoost();
            t.eq(speakers.audio.volume, 0.4);
            t.wait(() => !UserSettings.saving);
        },
        "the card slides with its fade, also after it has been closed once": function () {
            const card = pop.cardItem;
            for (let n = 0; n < 2; n++) {
                pop.open();
                pop.close();
            }
            for (const o of [0, 0.5, 1]) {
                card.opacity = o;
                t.eq(card.x, -8 * (1 - o), "at opacity " + o);
            }
        },
        "the volume is the brightness slider: scrolled in steps, marked at 100% above it, gray when muted": function () {
            pop.open();
            if (pop.sinkMuted) pop.toggleSinkMute();
            t.wait(() => !pop.sinkMuted);
            const slider = root.track().parent;
            t.ok(t.isType(slider, "Slider"), "the shared slider");
            speakers.audio.volume = 0.5;
            t.input.mouseWheel(root.track(), 40, 10, 0, 120);
            t.eq(speakers.audio.volume.toFixed(2), "0.55", "up a step");
            t.input.mouseWheel(root.track(), 40, 10, 0, -120);
            t.input.mouseWheel(root.track(), 40, 10, 0, -120);
            t.eq(speakers.audio.volume.toFixed(2), "0.45", "down two");
            const tick = t.find(slider, i => t.isType(i, "QQuickRectangle") && i.width === 2 && i.height === 10 && i.opacity > 0.5);
            t.eq([UserSettings.volumeBoost, tick.length], [false, 0], "no mark up to 100%");
            root.clickBoost();
            t.wait(() => t.find(slider, i => t.isType(i, "QQuickRectangle") && i.width === 2 && i.height === 10 && i.opacity > 0.99).length === 1, "marked");
            const mark = t.find(slider, i => t.isType(i, "QQuickRectangle") && i.width === 2 && i.height === 10 && i.opacity > 0.99)[0];
            t.eq(Math.round(mark.x + 1), Math.round(slider.place(1)), "at 100%");
            root.clickBoost();
            t.wait(() => !UserSettings.saving);
            t.eq(String(slider.accent), String(pop.supportColor));
            pop.toggleSinkMute();
            t.wait(() => String(slider.accent) === String(pop.mutedColor), "gray when muted");
            pop.toggleSinkMute();
        }
    })
}
