pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Networking

// The internet for the bar and its popover: wired devices, Wi-Fi and its networks.
Singleton {
    id: net

    // Not readonly, so that tests can hand in their own.
    property var service: Networking
    property var devices: service?.devices?.values ?? []
    property bool settled: false   // the devices arrive a moment after the start

    property bool open: false      // the popover is showing
    property string error: ""
    property var asking: null      // the network whose password is being typed
    property var joining: null     // the network being connected to
    property var made: null        // saved by a first attempt, forgotten again if that fails

    readonly property bool running: service?.backend === NetworkBackendType.NetworkManager
    readonly property var wired: devices.filter(d => d.type === DeviceType.Wired && d.nmManaged)
    readonly property var wifis: devices.filter(d => d.type === DeviceType.Wifi && d.nmManaged)
    readonly property var wifi: wifis.find(d => d.connected) ?? wifis[0] ?? null
    readonly property bool blocked: !(service?.wifiHardwareEnabled ?? true)
    readonly property bool wifiOn: wifi !== null && !blocked && (service?.wifiEnabled ?? false)
    readonly property var networks: wifiOn ? sorted(wifi.networks.values.filter(n => n.name !== "")) : []
    readonly property var current: networks.find(n => n.connected) ?? null
    readonly property var plugged: wired.find(d => d.connected) ?? null
    readonly property string message: !settled ? ""
        : !running ? "NetworkManager isn't running."
        : wired.length + wifis.length === 0 ? "This computer has no network adapter." : ""
    // About the connection in use: the cable's, when there are both.
    readonly property string trouble: !plugged && !current ? ""
        : service?.connectivity === NetworkConnectivity.Portal ? "Sign-in needed"
        : service?.connectivity === NetworkConnectivity.Limited
          || service?.connectivity === NetworkConnectivity.None ? "No internet" : ""
    readonly property string glyph: !settled ? "󰖟"
        : message !== "" ? "󰲛"
        : plugged ? "󰈀"
        : current ? (trouble !== "" ? "󰤩" : bars(current.signalStrength))
        : wifiOn ? "󰤯"
        : wifi ? "󰤭" : "󰈂"

    function bars(strength: real): string {
        return strength >= 0.75 ? "󰤨" : strength >= 0.5 ? "󰤥" : strength >= 0.25 ? "󰤢" : "󰤟";
    }

    // By bars rather than exact strength, so that rows don't keep trading places.
    function sorted(list): var {
        const level = n => Math.min(3, Math.floor(n.signalStrength * 4));
        return list.slice().sort((a, b) => (b.connected - a.connected) || (b.known - a.known)
            || (level(b) - level(a)) || a.name.localeCompare(b.name));
    }

    function speed(mbps: int): string {
        return mbps <= 0 ? "" : mbps >= 1000 ? mbps / 1000 + " Gb/s" : mbps + " Mb/s";
    }

    function isOpen(network): bool {
        return network.security === WifiSecurityType.Open || network.security === WifiSecurityType.Owe;
    }

    function takesPassword(network): bool {
        return [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(network.security);
    }

    function begin(): void {
        open = true;
        error = "";
    }

    function end(): void {
        open = false;
        stopAsking();
    }

    function toggleWifi(): void {
        if (!service || blocked) return;
        error = "";
        stopAsking();
        joining = null;
        service.wifiEnabled = !service.wifiEnabled;
    }

    function toggleWired(device): void {
        error = "";
        if (device.connected || device.state === ConnectionState.Connecting) device.disconnect();
        else if (device.network) device.network.connect();
    }

    function join(network): void {
        error = "";
        stopAsking();
        if (network.known || isOpen(network)) {
            joining = network;
            network.connect();
        } else if (takesPassword(network)) {
            asking = network;
        } else {
            error = network.name + " needs a kind of login that can't be set up here.";
        }
    }

    function submit(password: string): void {
        const network = asking;
        if (!network || password.length < 8) return;   // WPA has no shorter ones
        error = "";
        if (!network.known) made = network;
        asking = null;
        joining = network;
        network.connectWithPsk(password);
    }

    // A failed first attempt leaves a saved network with a wrong password behind.
    function stopAsking(): void {
        const network = asking;
        asking = null;
        if (network && network === made) {
            made = null;
            network.forget();
        }
    }

    function leave(network): void {
        error = "";
        if (joining === network) joining = null;
        network.disconnect();
        if (made === network) {
            made = null;
            network.forget();
        }
    }

    function forget(network): void {
        error = "";
        if (joining === network) joining = null;
        if (made === network) made = null;
        network.forget();
    }

    function sawConnected(network): void {
        if (!network.connected) return;
        if (joining === network) joining = null;
        if (made === network) made = null;
    }

    function sawFailure(network, reason): void {
        if (joining !== network) return;   // it was stopped, or nobody asked for it here
        joining = null;
        if (takesPassword(network) && (reason === ConnectionFailReason.NoSecrets
                || reason === ConnectionFailReason.WifiAuthTimeout
                || reason === ConnectionFailReason.WifiClientDisconnected)) {
            error = "Couldn't connect to " + network.name + ". Is the password right?";
            asking = network;
            if (!open) stopAsking();
        } else {
            error = "Couldn't connect to " + network.name + ".";
            if (made === network) {
                made = null;
                network.forget();
            }
        }
    }

    function signIn(): void {
        // Plain http, which the sign-in page can stand in for. This is the address Fedora checks.
        Quickshell.execDetached(["xdg-open", "http://fedoraproject.org/static/hotspot.txt"]);
    }

    Timer { running: true; interval: 1500; onTriggered: net.settled = true }
    onDevicesChanged: if (devices.length > 0) settled = true

    // Looking for networks costs power and air time, so only while they can be seen.
    Instantiator {
        model: ScriptModel { values: net.wifis }
        delegate: Binding {
            required property var modelData
            target: modelData
            property: "scannerEnabled"
            value: net.open && net.wifiOn && modelData === net.wifi
        }
    }

    Instantiator {
        model: ScriptModel { values: net.networks }
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged(): void { net.sawConnected(modelData); }
            function onConnectionFailed(reason): void { net.sawFailure(modelData, reason); }
        }
    }

    Instantiator {
        model: ScriptModel { values: net.wired.filter(d => d.network).map(d => d.network) }
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectionFailed(reason): void { net.error = "The cable connection couldn't be started."; }
        }
    }
}
