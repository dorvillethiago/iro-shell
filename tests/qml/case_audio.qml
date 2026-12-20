import QtQuick
import Quickshell
import "components"
import "components/pages"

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
            PagePopover {
                id: pop
                visible: false
                onRequestClose: close()
                SoundPage { id: page; host: pop.host; sink: speakers; source: mic; sinks: [speakers]; sources: [mic] }
            }
            ActionCluster { id: cluster; x: 400; sink: speakers }
            Harness { id: t; cases: root.cases }
        }
    }
    // The levels shown: the sound's, the microphone's, and Listen's while it is on
    function levels(): var { return t.find(page, i => i.objectName === "levelPill"); }
    function areaOf(level): var { return t.find(level, i => t.isType(i, "QQuickMouseArea"))[0]; }
    function at(area, share): real { return area.width * share; }
    function marks(): int { return t.find(cluster, i => t.isType(i, "QQuickRectangle") && i.width === 7 && String(i.color) === String(cluster.urgentColor)).length; }
    function clickListen(): void { t.clickText(page, "Listen"); }
    function boostSaved(): var { return JSON.parse(t.read(".config/dotfiles/settings.json")).volume_boost; }
    function clickBoost(): void { t.clickText(page, "Boost"); }
    function drag(level, share): void {
        const area = areaOf(level);
        t.input.mousePress(area, at(area, 0.2), 10);
        t.input.mouseMove(area, at(area, share), 10);
        t.input.mouseRelease(area, at(area, share), 10);
    }
    function clickIcon(level): void { t.input.mouseClick(areaOf(level), 10, 10); }
    function wheel(level, up): void { t.input.mouseWheel(areaOf(level), 60, 10, 0, up ? 120 : -120); }
    property var cases: ({
        "output mute toggles exactly once, by its icon": function () {
            pop.open();
            const n = speakers.audio.muteChanges;
            root.clickIcon(root.levels()[0]);
            t.wait(200);
            t.eq(speakers.audio.muteChanges - n + t.calls("wpctl set-mute").length, 1, "toggles");
            t.eq(speakers.audio.muted, true);
            root.clickIcon(root.levels()[0]);
            t.eq(speakers.audio.muted, false);
        },
        "microphone mute toggles exactly once, by its icon": function () {
            const n = mic.audio.muteChanges, w = t.calls("wpctl set-mute").length;
            root.clickIcon(root.levels()[1]);
            t.wait(200);
            t.eq(mic.audio.muteChanges - n + t.calls("wpctl set-mute").length - w, 1, "toggles");
            t.eq(mic.audio.muted, true);
            root.clickIcon(root.levels()[1]);
        },
        "sidebar mute toggles exactly once": function () {
            const n = speakers.audio.muteChanges, w = t.calls("wpctl set-mute").length;
            cluster.toggleMute();
            t.wait(200);
            t.eq(speakers.audio.muteChanges - n + t.calls("wpctl set-mute").length - w, 1, "toggles");
            cluster.toggleMute();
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
        "dragging the volume follows the mouse": function () {
            const area = root.areaOf(root.levels()[0]);
            t.input.mousePress(area, root.at(area, 0.2), 10);
            t.eq(root.levels()[0].dragging, true);
            t.input.mouseMove(area, root.at(area, 0.75), 10);
            t.input.mouseRelease(area, root.at(area, 0.75), 10);
            t.eq(root.levels()[0].dragging, false);
            t.eq(speakers.audio.volume.toFixed(2), "0.75");
        },
        "listening to the mic is off until asked for": function () {
            t.eq(MicMonitor.on, false);
            t.eq(t.calls("setpriv"), []);
            t.eq(root.levels().length, 2, "the sound's and the mic's level only");
            t.eq(root.marks(), 0, "mark on the bar");
        },
        "clicking Listen starts one loopback, quietly": function () {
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
        "its level changes only the loopback": function () {
            MicMonitor.node = monitorNode;
            t.wait(() => root.levels().length === 3, "Listen's level unfolds");
            const before = [mic.audio.volumeChanges, speakers.audio.volumeChanges, t.calls("wpctl").length];
            const lv = root.levels()[2];
            t.wait(() => lv.mapToItem(lv.parent.parent.parent, 0, lv.height).y <= lv.parent.parent.parent.height, "and its card has grown round it");
            // what it changes, not how it is dragged (the sound's level shows that); a press
            // there right after it unfolds didn't reach it in the headless test
            lv.moved(0.6);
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
            t.wait(() => root.levels().length === 2, "Listen's level folds away");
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
        "if the loopback dies, Listen goes off and says so": function () {
            MicMonitor.turnOn();
            t.wait(200);
            t.run("touch", t.home + "/stop-loopback");
            t.wait(() => !MicMonitor.on);
            t.textItem(page, "Listening stopped: the audio server closed it");
        },
        "a missing pw-loopback names the package": function () {
            t.run("sh", "-c", "echo 127 >$HOME/loopback.code; rm -f $HOME/stop-loopback");
            t.wait(() => t.read("loopback.code") !== "");
            root.clickListen();
            t.wait(() => !MicMonitor.on);
            t.textItem(page, "pw-loopback is missing: install pipewire-utils");
        },
        "unplugging the mic turns it off": function () {
            t.run("sh", "-c", "rm -f $HOME/loopback.code $HOME/stop-loopback");
            t.wait(() => t.read("loopback.code") === "");
            MicMonitor.turnOn();
            t.eq(MicMonitor.error, "", "old error cleared");
            t.wait(200);
            page.source = null;
            t.eq(MicMonitor.on, false);
            t.wait(() => !MicMonitor.stopping);
            page.source = mic;
        },
        "without a device, the side bar falls back to wpctl": function () {
            cluster.sink = null;
            const w = t.calls("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle").length;
            cluster.toggleMute();
            t.wait(() => t.calls("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle").length === w + 1);
            cluster.adjustVolume(0.05);
            t.wait(() => t.calls("wpctl set-volume -l 1.0").length === 1);
            cluster.sink = speakers;
        },
        "device names never load remote images": function () {
            t.wait(500);
            t.eq(t.read("http.log"), "");
        },
        "above 100% is off until asked for": function () {
            UserSettings.load();
            t.wait(() => UserSettings.ready);
            speakers.audio.volume = 0.98;
            root.wheel(root.levels()[0], true);
            t.eq(speakers.audio.volume, 1);
            root.drag(root.levels()[0], 1);
            t.eq(speakers.audio.volume.toFixed(2), "1.00");
        },
        "a step up leaves a louder volume alone, a step down doesn't": function () {
            speakers.audio.volume = 1.53;
            root.wheel(root.levels()[0], true);
            cluster.adjustVolume(0.05);
            t.eq(speakers.audio.volume, 1.53);
            root.wheel(root.levels()[0], false);
            t.eq(speakers.audio.volume, 1);
        },
        "Boost is saved and lets the level and the bar reach 150%": function () {
            root.clickBoost();
            t.wait(() => !UserSettings.saving);
            t.eq(root.boostSaved(), true);
            const level = root.levels()[0];
            root.drag(level, 0.5);
            t.eq(speakers.audio.volume.toFixed(2), "0.75");
            root.drag(level, 1);
            t.eq(speakers.audio.volume.toFixed(2), "1.50");
            t.eq(level.shown.toFixed(2), "1.00", "full at 150%");
            speakers.audio.volume = 1;
            t.eq(level.shown.toFixed(2), "0.67");
            cluster.adjustVolume(0.05);
            t.eq(speakers.audio.volume.toFixed(2), "1.05");
            speakers.audio.volume = 1.48;
            root.wheel(level, true);
            t.eq(speakers.audio.volume.toFixed(2), "1.50");
            cluster.sink = null;
            cluster.adjustVolume(0.05);
            t.wait(() => t.calls("wpctl set-volume -l 1.5").length === 1);
            cluster.sink = speakers;
        },
        "the microphone still stops at 100%": function () {
            mic.audio.volume = 0.98;
            root.wheel(root.levels()[1], true);
            root.drag(root.levels()[1], 1);
            t.eq(mic.audio.volume, 1);
        },
        "turning Boost off goes back to 100%, and leaves less alone": function () {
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
            card.opacity = 1;
        },
        "the volume is the shared pill: scrolled in steps, marked at 100% above it, gray when muted": function () {
            pop.open();
            speakers.audio.muted = false;
            const level = root.levels()[0];
            speakers.audio.volume = 0.5;
            root.wheel(level, true);
            t.eq(speakers.audio.volume.toFixed(2), "0.55", "up a step");
            root.wheel(level, false);
            root.wheel(level, false);
            t.eq(speakers.audio.volume.toFixed(2), "0.45", "down two");
            const marks = () => t.find(level, i => t.isType(i, "QQuickRectangle") && i.width === 2 && i.height === 10);
            t.eq([UserSettings.volumeBoost, marks().length], [false, 0], "no mark up to 100%");
            root.clickBoost();
            t.wait(() => marks().length === 1, "marked");
            const track = marks()[0].parent;
            t.eq(Math.round(marks()[0].x), Math.round(track.width / 1.5), "at 100%");
            root.clickBoost();
            t.wait(() => !UserSettings.saving);
            const fill = track.children[0];
            t.ok(Qt.colorEqual(fill.color, pop.host.fg), "the level in the text's colour");
            speakers.audio.muted = true;
            t.wait(() => Qt.colorEqual(fill.color, pop.host.idle), "gray when muted");
            speakers.audio.muted = false;
        }
    })
}
