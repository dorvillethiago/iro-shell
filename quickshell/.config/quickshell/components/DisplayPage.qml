import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "."
import "appearance"
import "display"

// Display & Scaling Configuration Page for Settings Dialog
// Integrates with Niri Wayland Compositor engine (~/.local/bin/display)
Item {
    id: displayRoot

    property var themeData: ({})
    property string fontFamily: ""

    readonly property color surfaceColor: themeData.surface_variant ?? Defaults.surfaceVariant
    readonly property color cardColor: themeData.surface ?? Defaults.surface
    readonly property color bgCol: themeData.background ?? Defaults.background
    readonly property color borderColor: themeData.border ?? Defaults.border
    readonly property color fgColor: themeData.foreground ?? Defaults.foreground
    readonly property color mutedColor: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accentColor: themeData.accent ?? Defaults.accent
    readonly property color urgentColor: themeData.urgent ?? Defaults.urgent
    readonly property color successColor: Defaults.success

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
    property string statusMessage: ""
    property bool isDraggingSlider: false

    readonly property string displayBin: Quickshell.env("HOME") + "/.local/bin/display"

    function setDraftScale(val: real): void {
        if (!currentDisplay) return;
        let s = Math.round(val * 100) / 100;
        let copy = Object.assign({}, draftScales);
        copy[currentDisplay.name] = s;
        draftScales = copy;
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
                    if (!displayRoot.hasChanges) {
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
        onExited: (code) => {
            displayRoot.isApplying = false;
            // display exits 1 when a change is refused, and still prints why.
            let res = null;
            try {
                res = JSON.parse(applyOut.text.trim());
            } catch (e) {
                console.warn("[DisplayPage] Unreadable apply result:", e);
            }
            const problems = res ? [res.error, res.warning].filter(Boolean).join("; ") : "";
            if (code === 0 && res && res.success && !problems) {
                displayRoot.statusMessage = "Display layout & scaling saved and applied";
            } else {
                // "Error" selects the urgent styling.
                displayRoot.statusMessage = "Error: " + (problems || "couldn't apply display changes (exit " + code + ")");
            }
            statusTimer.restart();
            displayRoot.refresh();
        }
    }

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
        let payload = {
            scales: [],
            positions: []
        };
        for (let i = 0; i < displays.length; i++) {
            let d = displays[i];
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
        if (payload.scales.length === 0 && payload.positions.length === 0) return;
        isApplying = true;
        applyProc.command = [displayBin, "apply", JSON.stringify(payload)];
        applyProc.running = false;
        applyProc.running = true;
    }

    Component.onCompleted: refresh()

    onVisibleChanged: {
        if (visible && !hasChanges) {
            refresh();
        }
    }

    // -------------------------------------------------------------
    // Page Layout: Scrollable Content anchored directly to page top
    // -------------------------------------------------------------
    Flickable {
        id: flick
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
            width: parent.width
            spacing: 16

            MonitorSelector { page: displayRoot } // qmllint disable incompatible-type

            ScaleSection { page: displayRoot } // qmllint disable incompatible-type

            OffsetSection { page: displayRoot } // qmllint disable incompatible-type

            DisplayInfoCard { page: displayRoot } // qmllint disable incompatible-type
        }
    }

    // Subtle Scroll Indicator Pill (Visible when content overflows)
    Rectangle {
        id: scrollIndicator
        anchors.right: parent.right
        anchors.rightMargin: 2
        y: flick.y + (flick.visibleArea.yPosition * flick.height)
        width: 3
        height: Math.max(16, flick.visibleArea.heightRatio * flick.height)
        radius: 1.5
        color: displayRoot.accentColor
        opacity: (flick.moving || flick.dragging) ? 0.7 : (flick.visibleArea.heightRatio < 1.0 ? 0.35 : 0.0)
        visible: opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Motion.durFast }
        }
    }

    // Bottom Action Footer (Save & Discard - matches Appearance tab)
    ActionFooter {
        id: actionFooter
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        themeData: displayRoot.themeData
        fontFamily: displayRoot.fontFamily
        hasChanges: displayRoot.hasChanges
        isApplying: displayRoot.isApplying
        onResetRequested: displayRoot.resetDraft()
        onSaveRequested: displayRoot.saveChanges()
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

            Text {
                text: displayRoot.statusMessage.indexOf("Error") !== -1 ? "󰅚" : "󰄬"
                font.family: displayRoot.fontFamily
                font.pixelSize: 14
                color: displayRoot.statusMessage.indexOf("Error") !== -1 ? displayRoot.urgentColor : displayRoot.successColor
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: displayRoot.statusMessage
                width: Math.min(implicitWidth, statusFooter.width - 48)
                elide: Text.ElideRight
                font.pixelSize: 12
                color: displayRoot.fgColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
