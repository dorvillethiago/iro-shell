import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "components"
import "components/pages"

ShellRoot {
    id: root
    property var themeData: ({})

    component FakeDevice: QtObject {
        property string dbusPath
        property string name
        property string deviceName: name
        property string icon: ""
        property bool paired: false
        property bool pairing: false
        property bool trusted: false
        property bool connected: state === BluetoothDeviceState.Connected
        property int state: BluetoothDeviceState.Disconnected
        property bool batteryAvailable: false
        property real battery: 0
        property var did: []
        function connect(): void { did.push("connect"); state = BluetoothDeviceState.Connecting; }
        function disconnect(): void { did.push("disconnect"); state = BluetoothDeviceState.Disconnected; }
        function pair(): void { did.push("pair"); pairing = true; }
        function cancelPair(): void { did.push("cancelPair"); pairing = false; }
        function forget(): void { did.push("forget"); }
    }
    QtObject {
        id: fakeAdapter
        property bool enabled: true
        property bool discovering: false
        property int state: BluetoothAdapterState.Enabled
    }
    FakeDevice { id: phones; dbusPath: "/a"; name: "Phones"; icon: "audio-headset"; paired: true; state: BluetoothDeviceState.Connected; batteryAvailable: true; battery: 0.8 }
    FakeDevice { id: mouse; dbusPath: "/b"; name: "A mouse"; icon: "input-mouse"; paired: true }
    FakeDevice { id: stranger; dbusPath: "/c"; name: "<img src='" + Quickshell.env("HTTP") + "/bt.png'>" }
    FakeDevice { id: nameless; dbusPath: "/d"; name: "00-11"; deviceName: "" }

    FloatingWindow {
        implicitWidth: 500
        implicitHeight: 800
        Item {
            id: stage
            anchors.fill: parent
            PagePopover {
                id: pop
                visible: false
                onRequestClose: close()
                BluetoothPage { id: page; host: pop.host }
            }
            ActionCluster { id: cluster; x: 400 }
            Harness { id: t; cases: root.cases }
        }
    }
    Component { id: deviceMaker; FakeDevice {} }
    readonly property var bt: BluetoothState
    function reset(): void {
        pop.closeInstant();
        t.wait(() => !bt.agentStopping);
        t.run("sh", "-c", "rm -f ~/agent.*; : >~/calls.log");
        t.wait(() => t.read("calls.log") === "");
        for (const d of [phones, mouse, stranger]) { d.did = []; d.pairing = false; d.trusted = false; }
        phones.state = BluetoothDeviceState.Connected;
        mouse.state = BluetoothDeviceState.Disconnected;
        stranger.state = BluetoothDeviceState.Disconnected;
        stranger.paired = false;
        fakeAdapter.state = BluetoothAdapterState.Enabled;
        fakeAdapter.enabled = true;
        bt.hardware = "yes";
        bt.adapter = fakeAdapter;
        bt.devices = [];   // rows built anew: none still saying what an earlier case asked
        t.wait(50);
        bt.devices = [mouse, stranger, nameless, phones];
        bt.error = "";
        pop.open();
        t.wait(() => bt.agentReady);
        t.wait(100);
    }
    function startPairing(): void {
        t.clickText(pop, "Add a device");
        t.wait(100);
        t.clickText(pop, stranger.name);
    }
    // Beside "Phones", where the icon appears once the pointer is over the row.
    function hover(name): void {
        const item = t.textItem(pop, name);
        t.input.mouseMove(item, 4, 4);
        t.input.mouseMove(item, 6, 4);
        t.wait(100);
    }
    function clickBin(): void {
        root.hover("Phones");
        const bin = t.find(pop, i => i.text === "󰆴")[0];
        if (!bin) throw new Error("no bin beside Phones; shown: " + t.find(pop, i => typeof i.text === "string" && i.text !== "").map(i => i.text).join(" | "));
        t.clickText(pop, "󰆴");
    }
    function shows(text): bool { return t.find(pop, i => i.text === text).length > 0; }

    property var cases: ({
        "connected devices come first, with their battery": function () {
            root.reset();
            t.eq(bt.paired.map(d => d.name), ["Phones", "A mouse"]);
            t.ok(root.shows("80%"));
            t.ok(t.textItem(pop, "Phones").mapToItem(pop, 0, 0).y < t.textItem(pop, "A mouse").mapToItem(pop, 0, 0).y);
            root.hover("Phones");
            t.eq(t.find(pop, i => i.text === "󰌸").length, 1, "under the pointer, a way to disconnect");
        },
        "the bar's icon follows the state": function () {
            root.reset();
            t.textItem(cluster, "󰂱");
            phones.state = BluetoothDeviceState.Disconnected;
            t.textItem(cluster, "󰂯");
            fakeAdapter.enabled = false;
            t.textItem(cluster, "󰂲");
        },
        "a click connects, and a failure is told": function () {
            root.reset();
            t.clickText(pop, "A mouse");
            t.eq(mouse.did, ["connect"]);
            t.ok(root.shows("Connecting…"));
            mouse.state = BluetoothDeviceState.Disconnected;
            t.eq(bt.error, "Couldn't connect to A mouse. Is it on and near?");
            t.ok(!root.shows("Connecting…"));
        },
        "a click while connecting stops it, without an error": function () {
            root.reset();
            t.clickText(pop, "A mouse");
            t.clickText(pop, "A mouse");
            t.eq(mouse.did, ["connect", "disconnect"]);
            t.eq(bt.error, "");
        },
        "Disconnect disconnects, and a click beside it does nothing": function () {
            root.reset();
            root.hover("Phones");
            t.clickText(pop, "󰌸");
            t.eq(phones.did, ["disconnect"]);
            t.eq(bt.error, "");
            root.reset();
            t.input.mouseClick(t.textItem(pop, "Phones"), 2, 2);
            t.eq(phones.did, []);
        },
        "forgetting asks first": function () {
            root.reset();
            root.clickBin();
            t.wait(50);
            t.eq(phones.did, []);
            t.clickText(pop, "Forget");
            t.eq(phones.did, ["forget"]);
        },
        "closing takes the question about forgetting back": function () {
            root.reset();
            root.clickBin();
            t.wait(50);
            t.ok(root.shows("Forget"));
            Motion.setSpeed(1.4);   // hiding the row does it too, so reopen during the fade
            pop.close();
            t.wait(30);
            const fading = pop.visible;
            pop.open();
            t.wait(50);
            const left = root.shows("Forget");
            Motion.setSpeed(0);
            t.eq([fading, left], [true, false]);
        },
        "it looks for devices only when asked, and stops on closing": function () {
            root.reset();
            t.eq(fakeAdapter.discovering, false);
            t.clickText(pop, "Add a device");
            t.eq(fakeAdapter.discovering, true);
            t.wait(100);
            t.eq(bt.nearby.map(d => d.dbusPath), ["/c"], "nameless devices are left out");
            t.clickText(pop, "Stop looking");
            t.eq(fakeAdapter.discovering, false);
            t.clickText(pop, "Add a device");
            pop.close();
            t.eq([fakeAdapter.discovering, bt.adding], [false, false]);
        },
        "pairing trusts and connects the device, and doesn't load its name": function () {
            root.reset();
            root.startPairing();
            t.eq(stranger.did, ["pair"]);
            stranger.pairing = false;   // told before its success
            stranger.paired = true;
            t.eq([stranger.trusted, stranger.did], [true, ["pair", "connect"]]);
            t.eq(fakeAdapter.discovering, false);
            stranger.state = BluetoothDeviceState.Connected;
            t.wait(700);
            t.eq([bt.error, bt.asked], ["", {}]);
            t.eq(t.read("http.log"), "");
        },
        "a failed pairing is told and leaves no trust": function () {
            root.reset();
            root.startPairing();
            stranger.pairing = false;
            t.wait(() => bt.error.startsWith("Couldn't pair with"));
            t.eq([stranger.trusted, bt.asked], [false, {}]);
        },
        "the code is shown, and Pair answers yes to it": function () {
            root.reset();
            root.startPairing();
            bt.heard('{"id":7,"kind":"confirm","device":"/c","code":"042137"}');
            t.wait(100);
            t.textItem(pop, "042137");
            t.clickText(pop, "Pair");
            t.wait(() => t.calls("agent-answer").length === 1);
            t.eq(t.calls("agent-answer"), ["agent-answer 7 yes"]);
            t.eq(bt.question, null);
        },
        "Cancel answers no and cancels the pairing": function () {
            root.reset();
            root.startPairing();
            bt.heard('{"id":8,"kind":"confirm","device":"/c","code":"111111"}');
            t.wait(100);
            t.clickText(pop, "Cancel");
            t.wait(() => t.calls("agent-answer").length === 1);
            t.eq(t.calls("agent-answer"), ["agent-answer 8 no"]);
            t.eq(stranger.did, ["pair", "cancelPair"]);
        },
        "closing cancels a pairing": function () {
            root.reset();
            root.startPairing();
            pop.close();
            t.eq(stranger.did, ["pair", "cancelPair"]);
            t.eq([bt.agentReady, bt.asked], [false, {}]);
        },
        "a helper that can't start is told": function () {
            root.reset();
            pop.close();
            t.wait(() => !bt.agentStopping);
            t.run("touch", t.home + "/agent.fail");
            t.wait(200);
            pop.open();
            t.wait(300);
            root.startPairing();
            t.wait(() => bt.error.startsWith("Couldn't start pairing"));
            t.eq([stranger.did, bt.asked], [[], {}]);
        },
        "the switch turns the adapter off and on": function () {
            root.reset();
            bt.togglePower();
            t.eq(fakeAdapter.enabled, false);
            t.wait(100);
            t.ok(!root.shows("Add a device"));
            bt.togglePower();
            t.eq(fakeAdapter.enabled, true);
        },
        "what is missing is said": function () {
            root.reset();
            fakeAdapter.state = BluetoothAdapterState.Blocked;
            t.ok(bt.message.includes("blocked"));
            bt.adapter = null;
            const said = unit => { bt.unit = unit; return bt.message; };
            t.eq(said("not-found\ninactive"), "Bluetooth needs the bluez package.");
            bt.hardware = "yes";
            t.eq(said("loaded\ninactive"), "The Bluetooth service isn't running.");
            t.eq(said("loaded\nactive"), "No Bluetooth adapter found.");
        },
        "without an adapter the message says so, whatever its service does": function () {
            root.reset();
            pop.close();
            bt.adapter = null;
            for (const folder of ["missing", "empty", "odd", "hci"]) {
                t.run("sh", "-c", "mkdir -p ~/empty ~/odd/hci0:256 ~/hci/hci0");
                t.wait(200);
                bt.sysfs = t.home + "/" + folder;
                bt.hardware = "";
                pop.open();
                t.wait(() => bt.hardware !== "");
                bt.unit = "loaded\ninactive";
                t.eq([folder, bt.message], [folder, folder === "hci" ? "The Bluetooth service isn't running." : "This computer has no Bluetooth adapter."]);
                pop.close();
            }
        },
        "the bar's icon is there only with an adapter": function () {
            root.reset();
            const icons = () => t.find(cluster, i => ["󰂯", "󰂱", "󰂲"].includes(i.text)).length;
            const tall = cluster.implicitHeight;
            t.eq(icons(), 1);
            bt.sysfs = t.home + "/missing";
            bt.adapter = null;
            t.wait(300);
            t.eq(icons(), 1, "lost for a moment");
            t.wait(() => bt.hardware === "no");
            t.wait(100);   // laid out a frame later
            t.eq([icons(), cluster.implicitHeight], [0, tall - 34]);
            bt.adapter = fakeAdapter;
            t.wait(100);
            t.eq([icons(), cluster.implicitHeight], [1, tall]);
        },
        "the bar's icon shrinks away, it doesn't jump": function () {
            root.reset();
            const tall = cluster.implicitHeight;
            Motion.setSpeed(5);
            bt.adapter = null;
            bt.hardware = "no";
            t.wait(150);
            const mid = cluster.implicitHeight;
            Motion.setSpeed(0);
            t.ok(mid < tall && mid > tall - 34, "halfway: " + mid + " of " + tall);
        },
        "an adapter that is back in time is never reported lost": function () {
            root.reset();
            bt.hardware = "yes";
            bt.sysfs = t.home + "/missing";
            bt.adapter = null;
            t.wait(300);
            bt.adapter = fakeAdapter;
            t.wait(1800);
            t.eq(bt.hardware, "yes");
        },
        "a line stands in for the devices while there are none": function () {
            root.reset();
            const line = () => { t.wait(50); return root.shows("No devices yet"); };
            t.ok(!line(), "with known devices");
            bt.devices = [stranger];
            t.ok(line(), "without");
            bt.startAdding();
            t.ok(!line(), "while looking");
            bt.stopAdding();
            t.ok(line(), "after looking");
            fakeAdapter.enabled = false;
            t.ok(!line(), "switched off");
        },
        "Escape asks to close": function () {
            root.reset();
            t.input.keyClick(Qt.Key_Escape);
            t.wait(() => !pop.visible);
            t.eq(bt.open, false);
        },
        "a long list of devices scrolls with its edge fading, a short one doesn't": function () {
            root.reset();
            const flick = t.find(page, i => t.isType(i, "QQuickFlickable"))[0];
            t.ok(!flick.interactive && !flick.layer.enabled, "everything fits: no scrolling, no fade");
            const more = [];
            for (let n = 0; n < 12; n++) more.push(deviceMaker.createObject(root, { dbusPath: "/m" + n, name: "Gadget " + n, paired: true }));
            bt.devices = bt.devices.concat(more);
            t.wait(() => flick.interactive && flick.layer.enabled, "a long list scrolls, its edge fading");
            bt.devices = [mouse, stranger, nameless, phones];
            for (const m of more) m.destroy();
        }
    })
}
