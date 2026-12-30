import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "components"

ShellRoot {
    id: root

    SoundMoments {}
    Component { id: again; SoundMoments {} }
    FloatingWindow {
        implicitWidth: 200
        implicitHeight: 200
        Item {
            anchors.fill: parent
            Harness { id: t; cases: root.cases }
        }
    }
    // The names of Iro's sounds played so far
    function sounds(): var { return t.calls("pw-play").map(c => c.replace(/.*\/sounds\/(.*)\.flac$/, "$1")); }
    property var cases: ({
        "what the battery is when the shell starts is no news": function () {
            BatteryState.device = { ready: true, isLaptopBattery: true, isPresent: true, percentage: 0.1, state: 2 };
            t.wait(3200);
            t.eq(root.sounds(), []);
            BatteryState.device = { ready: true, isLaptopBattery: true, isPresent: true, percentage: 0.1, state: 1 };
            t.wait(() => root.sounds().length === 1);
            t.eq(root.sounds(), ["charge"], "from then on it is");
            const another = again.createObject(root);
            t.wait(3600);
            another.destroy();
            t.eq(root.sounds(), ["charge"], "nor is a charger that was in already");
            BatteryState.device = null;
        },
        "a sound for a notification: not with Do Not Disturb, not for a quiet or old one, and one for several": function () {
            const n = more => Object.assign({ urgency: 1, lastGeneration: false, hints: {} }, more);
            const dnd = Notifications.dnd, before = root.sounds().length;
            const send = more => Moments.happened("notification", { notification: n(more) });
            send({ urgency: 0 });
            send({ lastGeneration: true });
            send({ hints: { "suppress-sound": true } });
            t.wait(300);
            t.eq(root.sounds().slice(before), [], "none for these");
            send({});
            send({});
            t.wait(300);
            t.eq(root.sounds().slice(before), ["notification"], "two at once sound once");
            t.wait(1500);
            Notifications.setDnd(true);
            Notifications.handleIncoming(n({ id: 9001 }));
            t.wait(300);
            t.eq(root.sounds().length, before + 1, "Do Not Disturb is silent");
            Notifications.setDnd(false);
            Notifications.handleIncoming(n({ id: 9002 }));
            t.wait(() => root.sounds().length === before + 2, "and without it, not");
            Notifications.setDnd(dnd);
        },
        "the volume ticks where it starts and where it ends, and not when muted or while something plays": function () {
            const before = root.sounds().length, count = () => root.sounds().slice(before).filter(s => s === "volume").length;
            const change = muted => Moments.happened("volume", { value: 0.5, muted: muted });
            AudioSpectrum.playing = false;
            change(false);
            t.wait(400);
            t.eq(count(), 1, "one press, one tick");
            for (let i = 0; i < 8; i++) { change(false); t.wait(30); }
            t.wait(400);
            t.eq(count(), 3, "held: at the start and at the end");
            change(true);
            t.wait(400);
            t.eq(count(), 3, "muted");
            AudioSpectrum.playing = true;
            change(false);
            t.wait(400);
            AudioSpectrum.playing = false;
            t.eq(count(), 3, "something plays");
        },
        "the battery sounds once when it gets low, and the charger when it goes in": function () {
            const before = root.sounds().length, news = () => root.sounds().slice(before);
            const battery = (fraction, state) => ({ ready: true, isLaptopBattery: true, isPresent: true, percentage: fraction, state: state });
            const becomes = (fraction, state) => { BatteryState.device = battery(fraction, state); t.wait(400); };
            BatteryState.device = battery(0, 2);
            t.wait(50);
            becomes(0.2, 2);
            t.eq(news(), [], "not while its values still arrive");
            for (const charge of [0.15, 0.16, 0.15, 0.16, 0.14]) becomes(charge, 2);
            t.eq(news(), ["battery"], "once, though it wavers");
            becomes(0.14, 1);
            t.eq(news(), ["battery", "charge"]);
            becomes(1, 4);
            becomes(1, 0);
            becomes(1, 4);
            BatteryState.device = null;
            t.wait(400);
            becomes(1, 4);
            t.eq(news().length, 2, "full, unknown for a moment, or gone and back: not plugged in again");
            becomes(0.1, 2);
            t.eq(news(), ["battery", "charge", "battery"], "low again after the charger");
            BatteryState.device = null;
            t.wait(400);
            t.eq(news().length, 3, "no battery at all says nothing");
        },
        "Iro's own sounds don't wake the visualizer, and every sound it plays is there": function () {
            const active = PwLinkState.Active, out = { id: 5 };
            const group = name => ({ target: out, state: active, source: { name: name } });
            t.eq([AudioSpectrum.heard([group("iro-sound")], out), AudioSpectrum.heard([group("iro-sound"), group("mpv")], out),
                  AudioSpectrum.heard([], out)], [false, true, false]);
            const calls = t.calls("pw-play");
            t.ok(calls.length > 0 && calls.every(c => c.includes("node.name=iro-sound ")), "each by that name");
            t.eq(["notification", "volume", "battery", "charge", "unlock"].filter(s => !Sounds.file(s).endsWith("/sounds/" + s + ".flac")), []);
        }
    })
}
