import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "."
import "appearance"
import "display"
import "settings"

// Display & Scaling Configuration Page for Settings Dialog
// Integrates with Niri Wayland Compositor engine (~/.local/bin/display)
Item {
    id: displayRoot

    property var themeData: ({})

    readonly property color surfaceColor: themeData.surface_variant ?? Defaults.surfaceVariant
    readonly property color cardColor: themeData.surface ?? Defaults.surface
    readonly property color bgCol: themeData.background ?? Defaults.background
    readonly property color borderColor: themeData.border ?? Defaults.border
    readonly property color fgColor: themeData.foreground ?? Defaults.foreground
    readonly property color mutedColor: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accentColor: themeData.accent ?? Defaults.accent
    readonly property color urgentColor: themeData.urgent ?? Defaults.urgent
    readonly property color successColor: themeData.success ?? Defaults.success

    // -------------------------------------------------------------
    // Dynamic Theme Geometry & Radius Tokens
    // -------------------------------------------------------------
    readonly property int themeRadius: displayRoot.themeData.border_radius ?? 16
    readonly property int cardRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.70))
    readonly property int buttonRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.50))
    readonly property int badgeRadius: themeRadius === 0 ? 0 : Math.max(2, Math.round(themeRadius * 0.30))
    readonly property int iconRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.45))

    property var displays: []
    property int selectedIndex: 0
    readonly property var currentDisplay: (displays && displays.length > selectedIndex) ? displays[selectedIndex] : null

    // Pure in-memory draft scales: display_name -> scale float (e.g. {"DP-2": 1.5, "HDMI-A-1": 1.0})
    property var draftScales: ({})

    // Pure in-memory draft offsets: display_name -> { x: int, y: int }
    property var draftOffsets: ({})

    readonly property real activeScale: {
        if (!currentDisplay) return 1.0;
        let s = draftScales[currentDisplay.name];
        if (s !== undefined && typeof s === "number") return s;
        return currentDisplay.scale ?? 1.0;
    }

    // Draft modes: display_name -> mode as niri writes it ("2560x1080@74.991")
    property var draftModes: ({})

    readonly property var activeModes: currentDisplay?.modes ?? []
    readonly property var activeMode: modeOf(currentDisplay)

    // The mode a display has or will have, null when it is off.
    function modeOf(d: var): var {
        const mode = draftModes[d?.name] ?? d?.mode;
        return (d?.modes ?? []).find(m => m.mode === mode) ?? null;
    }

    function modeChanged(d: var): bool {
        return draftModes[d.name] !== undefined && draftModes[d.name] !== d.mode;
    }

    readonly property int activeX: {
        if (!currentDisplay) return 0;
        let o = draftOffsets[currentDisplay.name];
        if (o && o.x !== undefined) return o.x;
        return currentDisplay.x ?? 0;
    }

    readonly property int activeY: {
        if (!currentDisplay) return 0;
        let o = draftOffsets[currentDisplay.name];
        if (o && o.y !== undefined) return o.y;
        return currentDisplay.y ?? 0;
    }

    readonly property bool hasChanges: {
        if (!displays || displays.length === 0) return false;
        for (let i = 0; i < displays.length; i++) {
            let d = displays[i];
            if (modeChanged(d)) return true;
            let ds = draftScales[d.name];
            if (ds !== undefined && typeof ds === "number" && Math.abs(ds - d.scale) > 0.01) {
                return true;
            }
            let doff = draftOffsets[d.name];
            if (doff !== undefined) {
                if (doff.x !== undefined && doff.x !== (d.x ?? 0)) return true;
                if (doff.y !== undefined && doff.y !== (d.y ?? 0)) return true;
            }
        }
        return false;
    }

    IpcHandler {
        target: "displaySettings"
        function draft(scaleStr: string): void {
            let val = parseFloat(scaleStr);
            if (!isNaN(val)) displayRoot.setDraftScale(val);
        }
        function draftPosition(xStr: string, yStr: string): void {
            let x = parseInt(xStr, 10);
            let y = parseInt(yStr, 10);
            if (!isNaN(x) && !isNaN(y)) displayRoot.setDraftOffset(x, y);
        }
        function scroll(yPos: string): void {
            let y = parseFloat(yPos);
            if (!isNaN(y)) flick.contentY = y;
        }
        function save(): void {
            displayRoot.saveChanges();
        }
        function reset(): void {
            displayRoot.resetDraft();
        }
    }

    property bool isRefreshing: false
    property bool isApplying: false
    property bool trying: false
    property int keepSeconds: 0
    property string statusMessage: ""

    readonly property string displayBin: Quickshell.env("HOME") + "/.local/bin/display"

    function setDraftScale(val: real): void {
        if (!currentDisplay) return;
        let s = Math.round(val * 100) / 100;
        let copy = Object.assign({}, draftScales);
        copy[currentDisplay.name] = s;
        draftScales = copy;
    }

    function setDraftMode(mode: string): void {
        if (!currentDisplay) return;
        draftModes = Object.assign({}, draftModes, { [currentDisplay.name]: mode });
    }

    // A size keeps the rate as close as it can to the current one.
    function setDraftSize(size: var): void {
        const rate = activeMode?.refresh_rate ?? 60;
        const same = activeModes.filter(m => m.width === size.width && m.height === size.height);
        if (same.length === 0) return;
        setDraftMode(same.reduce((best, m) => Math.abs(m.refresh_rate - rate) < Math.abs(best.refresh_rate - rate) ? m : best).mode);
    }

    function setDraftOffset(xVal: int, yVal: int): void {
        if (!currentDisplay) return;
        let copy = Object.assign({}, draftOffsets);
        copy[currentDisplay.name] = { x: xVal, y: yVal };
        draftOffsets = copy;
    }

    function setDraftX(xVal: int): void {
        setDraftOffset(xVal, activeY);
    }

    function setDraftY(yVal: int): void {
        setDraftOffset(activeX, yVal);
    }

    function resetDraft(): void {
        let copyScales = {};
        let copyOffsets = {};
        for (let i = 0; i < displays.length; i++) {
            let d = displays[i];
            copyScales[d.name] = d.scale;
            copyOffsets[d.name] = { x: d.x ?? 0, y: d.y ?? 0 };
        }
        draftScales = copyScales;
        draftOffsets = copyOffsets;
        draftModes = {};
    }

    function syncDraftFromOutputs(): void {
        let copyScales = Object.assign({}, draftScales);
        let copyOffsets = Object.assign({}, draftOffsets);
        let changed = false;
        for (let i = 0; i < displays.length; i++) {
            let d = displays[i];
            if (copyScales[d.name] === undefined) {
                copyScales[d.name] = d.scale;
                changed = true;
            }
            if (copyOffsets[d.name] === undefined) {
                copyOffsets[d.name] = { x: d.x ?? 0, y: d.y ?? 0 };
                changed = true;
            }
        }
        if (changed) {
            draftScales = copyScales;
            draftOffsets = copyOffsets;
        }
    }

    // -------------------------------------------------------------
    // Process integration: list and set-scales
    // -------------------------------------------------------------
    Process {
        id: listProc
        command: [displayRoot.displayBin, "list"]
        stdout: StdioCollector {
            id: listOut
        }
        onExited: (code) => {
            displayRoot.isRefreshing = false;
            if (code === 0 && listOut.text.trim().length > 0) {
                try {
                    let parsed = JSON.parse(listOut.text.trim());
                    displayRoot.displays = parsed || [];
                    if (displayRoot.selectedIndex >= displayRoot.displays.length) {
                        displayRoot.selectedIndex = 0;
                    }
                    if (!displayRoot.hasChanges || displayRoot.resetAfterRefresh) {
                        displayRoot.resetAfterRefresh = false;
                        displayRoot.resetDraft();
                    } else {
                        displayRoot.syncDraftFromOutputs();
                    }
                } catch (e) {
                    console.warn("[DisplayPage] Error parsing display list:", e);
                }
            }
        }
    }

    Process {
        id: applyProc
        stdout: StdioCollector {
            id: applyOut
        }
        onExited: code => displayRoot.applied(code, applyOut.text)
    }

    // New modes are only tried: the script puts them back by itself unless it is told to
    // keep them, also when the shell ends or the picture is gone.
    Process {
        id: tryProc
        property string reply: ""
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let message = null;
                try { message = JSON.parse(line); } catch (e) {}
                if (message?.confirm) {
                    displayRoot.keepSeconds = message.confirm;
                    displayRoot.trying = true;
                } else {
                    tryProc.reply = line;
                }
            }
        }
        onExited: code => {
            displayRoot.trying = false;
            displayRoot.applied(code, reply);
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: displayRoot.trying && displayRoot.keepSeconds > 0
        onTriggered: displayRoot.keepSeconds--
    }

    function answerTry(answer: string): void {
        if (!trying) return;
        tryProc.write(answer + "\n");
        trying = false;
    }

    function applied(code: int, text: string): void {
        isApplying = false;
        // display exits 1 when a change is refused, and still prints why.
        let res = null;
        try {
            res = JSON.parse(text.trim());
        } catch (e) {
            console.warn("[DisplayPage] Unreadable apply result:", e);
        }
        const problems = res ? [res.error, res.warning].filter(Boolean).join("; ") : "";
        if (code === 0 && res && res.success && !problems) {
            displayRoot.statusMessage = res.reverted ? "Went back to the previous settings" : "Display settings saved and applied";
            displayRoot.resetAfterRefresh = true;
        } else {
            // "Error" selects the urgent styling.
            displayRoot.statusMessage = "Error: " + (problems || "couldn't apply display changes (exit " + code + ")");
        }
        statusTimer.restart();
        displayRoot.refresh();
    }

    // What was saved or put back is no longer a draft, whatever niri rounded it to.
    property bool resetAfterRefresh: false

    Timer {
        id: statusTimer
        interval: 3500
        onTriggered: displayRoot.statusMessage = ""
    }

    function refresh(): void {
        if (isRefreshing) return;
        isRefreshing = true;
        listProc.running = false;
        listProc.running = true;
    }

    function saveChanges(): void {
        if (!hasChanges || isApplying) return;
        const modes = [];
        let payload = {
            scales: [],
            positions: []
        };
        for (let i = 0; i < displays.length; i++) {
            let d = displays[i];
            if (modeChanged(d)) modes.push({ name: d.name, mode: draftModes[d.name] });
            let ds = draftScales[d.name];
            if (ds !== undefined && typeof ds === "number" && Math.abs(ds - d.scale) > 0.01) {
                payload.scales.push({ name: d.name, scale: ds });
            }
            let doff = draftOffsets[d.name];
            if (doff !== undefined) {
                let diffX = (doff.x !== undefined && doff.x !== (d.x ?? 0));
                let diffY = (doff.y !== undefined && doff.y !== (d.y ?? 0));
                if (diffX || diffY) {
                    payload.positions.push({
                        name: d.name,
                        x: doff.x ?? d.x ?? 0,
                        y: doff.y ?? d.y ?? 0
                    });
                }
            }
        }
        if (payload.scales.length === 0 && payload.positions.length === 0 && modes.length === 0) return;
        isApplying = true;
        if (modes.length > 0) {
            tryProc.reply = "";
            tryProc.command = [displayBin, "try", JSON.stringify(Object.assign({ modes: modes }, payload))];
            tryProc.running = true;
            return;
        }
        applyProc.command = [displayBin, "apply", JSON.stringify(payload)];
        applyProc.running = false;
        applyProc.running = true;
    }

    Component.onCompleted: refresh()

    onVisibleChanged: {
        if (visible && !hasChanges && !isApplying) {
            refresh();
        }
    }

    // -------------------------------------------------------------
    // Page Layout: Scrollable Content anchored directly to page top
    // -------------------------------------------------------------
    Flickable {
        id: flick
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: flick }
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: statusFooter.top
        anchors.bottomMargin: 8
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: contentCol.implicitHeight + 20
        clip: true

        WheelHandler {
            target: flick
        }

        Column {
            id: contentCol
            width: parent.width - 12
            spacing: 24

            MonitorSelector { page: displayRoot } // qmllint disable incompatible-type

            ResolutionSection { page: displayRoot } // qmllint disable incompatible-type

            RefreshRateSection { page: displayRoot } // qmllint disable incompatible-type

            ScaleSection { page: displayRoot } // qmllint disable incompatible-type

            OffsetSection { page: displayRoot } // qmllint disable incompatible-type

            DisplayInfoCard { page: displayRoot } // qmllint disable incompatible-type
        }
    }

    // Subtle Scroll Indicator Pill (Visible when content overflows)
    ScrollPill {
        anchors.right: parent.right
        view: flick
        theme: displayRoot.themeData
    }

    // Bottom Action Footer (Save & Discard - matches Appearance tab)
    ActionFooter {
        id: actionFooter
        opacity: displayRoot.trying ? 0 : 1
        enabled: !displayRoot.trying
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 12
        themeData: displayRoot.themeData
        hasChanges: displayRoot.hasChanges
        isApplying: displayRoot.isApplying
        onResetRequested: displayRoot.resetDraft()
        onSaveRequested: displayRoot.saveChanges()
    }

    KeepBar {
        page: displayRoot // qmllint disable incompatible-type
        anchors.fill: actionFooter
    }

    // Status / Persistence Toast Notification
    Rectangle {
        id: statusFooter
        anchors.bottom: actionFooter.top
        anchors.bottomMargin: displayRoot.statusMessage ? 8 : 0
        anchors.left: parent.left
        anchors.right: parent.right
        height: displayRoot.statusMessage ? 34 : 0
        radius: displayRoot.buttonRadius
        color: Qt.rgba(displayRoot.surfaceColor.r, displayRoot.surfaceColor.g, displayRoot.surfaceColor.b, 0.95)
        border.width: displayRoot.statusMessage ? 1 : 0
        border.color: displayRoot.statusMessage.indexOf("Error") !== -1 ? displayRoot.urgentColor : displayRoot.accentColor
        opacity: displayRoot.statusMessage ? 1.0 : 0.0
        visible: height > 0

        Behavior on height {
            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
        }
        Behavior on opacity {
            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
        }

        Row {
            anchors.centerIn: parent
            spacing: 8

            Label {
                theme: displayRoot.themeData
                face: "glyphs"
                text: displayRoot.statusMessage.startsWith("Error") ? "󰅚" : "󰄬"
                color: displayRoot.statusMessage.startsWith("Error") ? displayRoot.urgentColor : displayRoot.successColor
                anchors.verticalCenter: parent.verticalCenter
            }

            Label {
                theme: displayRoot.themeData
                text: displayRoot.statusMessage
                width: Math.min(implicitWidth, statusFooter.width - 48)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
