import QtQuick
import Quickshell
import Quickshell.Networking
import "components"

ShellRoot {
    id: root
    property var themeData: ({})

    component FakeNetwork: QtObject {
        property string name
        property bool known: false
        property int state: ConnectionState.Disconnected
        property bool connected: state === ConnectionState.Connected
        property real signalStrength: 0.9
        property int security: WifiSecurityType.Wpa2Psk
        property var did: []
        signal connectionFailed(int reason)
        function connect(): void { did.push("connect"); state = ConnectionState.Connecting; }
        function connectWithPsk(psk): void { did.push("psk " + psk); state = ConnectionState.Connecting; }
        function disconnect(): void { did.push("disconnect"); state = ConnectionState.Disconnected; }
        function forget(): void { did.push("forget"); known = false; }
        function fail(reason): void { state = ConnectionState.Disconnected; connectionFailed(reason); }
    }
    component FakeDevice: QtObject {
        property string name
        property int type
        property bool nmManaged: true
        property int state: ConnectionState.Connected
        property bool connected: state === ConnectionState.Connected
        property var did: []
        function disconnect(): void { did.push("disconnect"); state = ConnectionState.Disconnected; }
    }
    FakeNetwork { id: home; name: "Home"; known: true; state: ConnectionState.Connected }
    FakeNetwork { id: garden; name: "Garden"; signalStrength: 0.3 }
    FakeNetwork { id: cafe; name: "<img src='" + Quickshell.env("HTTP") + "/wifi.png'>"; security: WifiSecurityType.Open }
    FakeNetwork { id: office; name: "Office"; known: true; signalStrength: 0.1 }
    FakeNetwork { id: corp; name: "Corp"; security: WifiSecurityType.Wpa2Eap }
    FakeNetwork { id: hidden; name: "" }
    FakeNetwork { id: lan; name: "Wired"; known: true }
    FakeDevice {
        id: radio
        name: "wlan0"
        type: DeviceType.Wifi
        property bool scannerEnabled: false
        property var networks: ({ values: [corp, garden, hidden, cafe, office, home] })
    }
    FakeDevice {
        id: cable
        name: "eth0"
        type: DeviceType.Wired
        property bool hasLink: true
        property int linkSpeed: 2500
        property var network: lan
    }
    FakeDevice { id: foreign; name: "eth9"; type: DeviceType.Wired; nmManaged: false; property bool hasLink: true; property int linkSpeed: 10; property var network: null }
    QtObject {
        id: fakeService
        property int backend: NetworkBackendType.NetworkManager
        property bool wifiEnabled: true
        property bool wifiHardwareEnabled: true
        property int connectivity: NetworkConnectivity.Full
    }

    FloatingWindow {
        implicitWidth: 500
        implicitHeight: 800
        Item {
            id: stage
            anchors.fill: parent
            NetworkPopover { id: pop; visible: false; onRequestClose: close() }
            ActionCluster { id: cluster; x: 400 }
            Harness { id: t; cases: root.cases }
        }
    }
    readonly property var net: NetworkState
    function reset(devices): void {
        pop.closeInstant();
        for (const n of [home, garden, cafe, office, corp, lan]) { n.state = ConnectionState.Disconnected; n.known = [home, office, lan].includes(n); }
        home.state = ConnectionState.Connected;
        for (const d of [radio, cable]) { d.state = ConnectionState.Connected; d.did = []; }
        cable.hasLink = true;
        fakeService.backend = NetworkBackendType.NetworkManager;
        fakeService.wifiEnabled = fakeService.wifiHardwareEnabled = true;
        fakeService.connectivity = NetworkConnectivity.Full;
        net.joining = net.made = net.asking = null;
        net.service = fakeService;
        net.devices = devices ?? [radio];
        net.settled = true;
        pop.open();
        t.wait(150);
        for (const n of [home, garden, cafe, office, corp, lan]) n.did = [];
    }
    function shows(text): bool { return t.find(pop, i => i.text === text).length > 0; }
    function typePassword(text): void {
        t.clickText(pop, "Garden");
        t.wait(100);
        t.type(t.inputs(pop)[0], text);
    }

    property var cases: ({
        "each kind of hardware gets its card, and only then": function () {
            const cards = devices => { root.reset(devices); return [pop.wifiCard.visible, pop.wiredCard.visible, pop.noteCard.visible]; };
            t.eq(cards([radio]), [true, false, false]);
            t.eq(cards([cable]), [false, true, false]);
            t.eq(cards([radio, cable]), [true, true, false]);
            t.ok(pop.wiredCard.y > pop.wifiCard.y, "the cable stays at the bottom");
            t.eq(cards([foreign]), [false, false, true], "devices that aren't managed");
            t.ok(root.shows("This computer has no network adapter."));
        },
        "without NetworkManager it says so": function () {
            root.reset([]);
            fakeService.backend = NetworkBackendType.None;
            t.eq(net.message, "NetworkManager isn't running.");
        },
        "the bar's icon follows the state": function () {
            const icon = g => t.textItem(cluster, String.fromCodePoint(g));
            root.reset([radio, cable]);
            icon(0xF01E7);
            cable.state = ConnectionState.Disconnected;
            icon(0xF0928);
            fakeService.connectivity = NetworkConnectivity.Limited;
            icon(0xF0929);
            home.state = ConnectionState.Disconnected;
            icon(0xF092F);
            fakeService.wifiEnabled = false;
            icon(0xF092D);
            net.devices = [cable];
            icon(0xF0202);
            net.devices = [];
            icon(0xF0C9B);
            net.settled = false;
            icon(0xF059F);
        },
        "networks: connected, then known, then by signal, none without a name": function () {
            root.reset();
            t.eq(net.networks.map(n => n.name), ["Home", "Office", cafe.name, "Corp", "Garden"]);
        },
        "it scans only while open, with Wi-Fi on": function () {
            root.reset();
            t.eq(radio.scannerEnabled, true);
            fakeService.wifiEnabled = false;
            t.eq(radio.scannerEnabled, false);
            fakeService.wifiEnabled = true;
            t.eq(radio.scannerEnabled, true);
            pop.close();
            t.eq(radio.scannerEnabled, false);
        },
        "known and open networks connect at once, and names aren't loaded": function () {
            root.reset();
            t.clickText(pop, "Office");
            t.eq(office.did, ["connect"]);
            t.ok(root.shows("Connecting…"));
            office.state = ConnectionState.Connected;
            t.eq(net.joining, null);
            t.clickText(pop, cafe.name);
            t.eq(cafe.did, ["connect"]);
            t.eq(t.read("http.log"), "");
        },
        "a click while connecting stops it, without an error": function () {
            root.reset();
            t.clickText(pop, "Office");
            t.clickText(pop, "Office");
            office.fail(ConnectionFailReason.WifiClientDisconnected);
            t.eq([office.did, net.error, net.asking], [["connect", "disconnect"], "", null]);
        },
        "a new network asks for its password, hidden, and sends it": function () {
            root.reset();
            root.typePassword("secret99");
            t.eq(garden.did, []);
            t.eq(t.inputs(pop)[0].echoMode, TextInput.Password);
            t.input.keyClick(Qt.Key_Return);
            t.eq(garden.did, ["psk secret99"]);
            garden.known = true;
            garden.state = ConnectionState.Connected;
            t.eq([net.asking, net.made, net.joining], [null, null, null]);
            pop.close();
            t.eq(garden.did, ["psk secret99"], "it stays saved");
        },
        "a password that is too short isn't sent": function () {
            root.reset();
            root.typePassword("short77");
            t.input.keyClick(Qt.Key_Return);
            t.eq([garden.did, net.asking === garden], [[], true]);
        },
        "a wrong password asks again with an empty field, and giving up forgets the network": function () {
            root.reset();
            root.typePassword("wrong-one");
            t.input.keyClick(Qt.Key_Return);
            garden.known = true;   // saved before it was tried
            garden.fail(ConnectionFailReason.NoSecrets);
            t.wait(100);
            t.ok(root.shows("Couldn't connect to Garden. Is the password right?"));
            t.eq(t.inputs(pop)[0].text, "");
            t.clickText(pop, "Cancel");
            t.eq(garden.did, ["psk wrong-one", "forget"]);
        },
        "closing after a wrong password forgets the network too": function () {
            root.reset();
            root.typePassword("wrong-one");
            t.input.keyClick(Qt.Key_Return);
            garden.known = true;
            garden.fail(ConnectionFailReason.WifiAuthTimeout);
            pop.close();
            t.eq([garden.did, net.made], [["psk wrong-one", "forget"], null]);
        },
        "a saved network whose password changed is asked for, never forgotten": function () {
            root.reset();
            t.clickText(pop, "Office");
            office.fail(ConnectionFailReason.NoSecrets);
            t.eq(net.asking, office);
            pop.close();
            t.eq(office.did, ["connect"]);
        },
        "a network that went away isn't blamed on the password": function () {
            root.reset();
            t.clickText(pop, "Office");
            office.fail(ConnectionFailReason.WifiNetworkLost);
            t.eq([net.error, net.asking], ["Couldn't connect to Office.", null]);
        },
        "company networks are told, not tried": function () {
            root.reset();
            t.clickText(pop, "Corp");
            t.eq([corp.did, net.asking], [[], null]);
            t.ok(net.error.startsWith("Corp needs a kind of login"));
        },
        "Disconnect and Forget": function () {
            root.reset();
            t.clickText(pop, "Disconnect");
            t.eq(home.did, ["disconnect"]);
            root.reset();
            const name = t.textItem(pop, "Home");
            t.input.mouseMove(name, 4, 4);
            t.input.mouseMove(name, 6, 4);
            t.wait(100);
            t.click(t.find(pop, i => i.text === String.fromCodePoint(0xF01B4))[0]);
            t.wait(50);
            t.eq(home.did, [], "it asks first");
            t.clickText(pop, "Forget");
            t.eq(home.did, ["forget"]);
        },
        "Wi-Fi can be switched off, unless it is blocked": function () {
            root.reset();
            net.toggleWifi();
            t.eq([fakeService.wifiEnabled, net.networks.length], [false, 0]);
            net.toggleWifi();
            fakeService.wifiHardwareEnabled = false;
            net.toggleWifi();
            t.eq([fakeService.wifiEnabled, net.wifiOn], [true, false]);
            t.wait(50);
            t.ok(root.shows("Wi-Fi is blocked by a switch or airplane mode."));
        },
        "the cable's switch and its line": function () {
            root.reset([cable]);
            t.ok(root.shows("Connected, 2.5 Gb/s"));
            net.toggleWired(cable);
            t.eq(cable.did, ["disconnect"]);
            t.ok(root.shows("Disconnected"));
            net.toggleWired(cable);
            t.eq(lan.did, ["connect"]);
            lan.fail(ConnectionFailReason.Unknown);
            t.wait(50);
            t.ok(root.shows("The cable connection couldn't be started."));
            cable.hasLink = false;
            t.ok(root.shows("No cable plugged in"));
        },
        "trouble is told once, where the connection in use is": function () {
            root.reset([radio, cable]);
            fakeService.connectivity = NetworkConnectivity.None;
            const said = () => t.find(pop, i => i.text === "No internet").map(i => i.mapToItem(pop, 0, 0).y > pop.wiredCard.y);
            t.eq(said(), [true]);
            cable.state = ConnectionState.Disconnected;
            t.wait(50);
            t.eq(said(), [false]);
            fakeService.connectivity = NetworkConnectivity.Portal;
            t.wait(50);
            t.ok(root.shows("Sign in"));
        },
        "Escape cancels the password first, then closes": function () {
            root.reset();
            root.typePassword("secret99");
            t.input.keyClick(Qt.Key_Escape);
            t.eq([net.asking, pop.visible], [null, true]);
            t.input.keyClick(Qt.Key_Escape);
            t.wait(() => !pop.visible);
            t.eq(net.open, false);
        },
        "a saved network isn't forgotten after a wrong new password either": function () {
            root.reset();
            t.clickText(pop, "Office");
            office.fail(ConnectionFailReason.NoSecrets);
            t.wait(100);
            net.submit("also-wrong");
            office.fail(ConnectionFailReason.NoSecrets);
            t.wait(100);
            pop.close();
            t.eq(office.did, ["connect", "psk also-wrong"]);
        },
        "a closed popover makes no room for cards this computer doesn't need": function () {
            root.reset([cable]);
            const tall = pop.height;
            pop.close();
            t.wait(100);
            t.eq([pop.height, pop.wiredCard.y], [tall, 0]);
        },
        "a list too long for the popover gets a scroll marker in the card's padding, a short one none": function () {
            root.reset([radio]);
            const list = t.find(pop, i => t.isType(i, "QQuickFlickable"))[0];
            const pill = Array.from(list.parent.children).find(c => t.isType(c, "ScrollPill"));
            t.ok(!pill.scrollable && !pill.visible, "everything fits: no marker");
            pop.maxHeight = 380;
            t.wait(() => pill.scrollable && pill.visible);
            const x = (i, at) => i.mapToItem(pop, at, 0).x;
            t.ok(x(pill, 0) - x(list, list.width) >= 4, "beside the list: " + (x(pill, 0) - x(list, list.width)));
            t.ok(x(pill, pill.width) <= pop.width - 4, "inside the card");
            const grab = Array.from(pill.children)[0];
            t.ok(x(grab, 0) >= x(list, list.width), "its grip covers no network");
            t.wait(600);   // the list has unfolded
            for (let c = pill.parent; c && c !== pop; c = c.parent)
                if (c.clip) t.ok(x(pill, pill.width) <= x(c, c.width), "cut off by " + c);
            pop.maxHeight = 700;
        }
    })
}
