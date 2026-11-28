import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "."
import "appearance"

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

            // =========================================================
            // 1. Connected Displays Selector & In-Content Detect Action
            // =========================================================
            Column {
                width: parent.width
                spacing: 8

                Item {
                    width: parent.width
                    height: 26

                    // Left: Section Category & Count
                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            text: "CONNECTED MONITORS"
                            font.family: displayRoot.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.8
                            color: displayRoot.mutedColor
                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }

                        Text {
                            text: "•  " + displayRoot.displays.length + (displayRoot.displays.length === 1 ? " display" : " displays")
                            font.family: displayRoot.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: displayRoot.accentColor
                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }
                    }

                    // Right: In-Content Action (Detect / Refresh Displays Button)
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: dispDetectRow.implicitWidth + 14
                        height: 26
                        radius: displayRoot.buttonRadius
                        color: dispDetectMouse.containsMouse ? displayRoot.surfaceColor : "transparent"
                        border.width: 1
                        border.color: dispDetectMouse.containsMouse ? (displayRoot.themeData.foreground_muted ?? Defaults.foregroundMuted) : displayRoot.borderColor

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        Row {
                            id: dispDetectRow
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰑐"
                                font.family: displayRoot.fontFamily
                                font.pixelSize: 12
                                color: displayRoot.isRefreshing ? displayRoot.accentColor : displayRoot.fgColor
                                rotation: displayRoot.isRefreshing ? 360 : 0
                                Behavior on rotation {
                                    NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeStandard }
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Detect"
                                font.family: displayRoot.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                color: displayRoot.fgColor
                            }
                        }

                        MouseArea {
                            id: dispDetectMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: displayRoot.refresh()
                        }
                    }
                }

                // Monitors Cards Row
                Flow {
                    width: parent.width
                    spacing: 10

                    Repeater {
                        model: displayRoot.displays

                        Rectangle {
                            id: monCard
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: displayRoot.selectedIndex === index
                            readonly property bool isFocused: modelData.is_focused ?? false

                            width: Math.max(220, (contentCol.width - 10) / Math.max(1, Math.min(2, displayRoot.displays.length)))
                            height: 84
                            radius: displayRoot.cardRadius
                            color: isSelected
                                   ? Qt.rgba(displayRoot.accentColor.r, displayRoot.accentColor.g, displayRoot.accentColor.b, 0.1)
                                   : (cardMouse.containsMouse ? displayRoot.surfaceColor : displayRoot.cardColor)
                            border.width: isSelected ? 1.5 : 1
                            border.color: isSelected ? displayRoot.accentColor : (cardMouse.containsMouse ? Qt.rgba(displayRoot.accentColor.r, displayRoot.accentColor.g, displayRoot.accentColor.b, 0.4) : displayRoot.borderColor)

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Motion.durFast }
                            }

                            Column {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 12

                                // Top row: icon + name + badges
                                Row {
                                    width: parent.width
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰍹"
                                        font.family: displayRoot.fontFamily
                                        font.pixelSize: 16
                                        color: isSelected ? displayRoot.accentColor : displayRoot.fgColor
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: monCard.modelData.friendly_name || monCard.modelData.name
                                        font.pixelSize: 13
                                        font.bold: isSelected
                                        color: isSelected ? displayRoot.accentColor : displayRoot.fgColor
                                        elide: Text.ElideRight
                                        width: monCard.width - 56 - (monCard.isFocused ? 16 : 0)
                                    }

                                    // Active Dot Badge
                                    Rectangle {
                                        visible: monCard.isFocused
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 8
                                        height: 8
                                        radius: 4
                                        color: displayRoot.successColor
                                    }
                                }

                                // Bottom row: resolution, refresh rate, and scale badge
                                Item {
                                    width: parent.width
                                    height: 18

                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: monCard.modelData.width + " × " + monCard.modelData.height + " @ " + monCard.modelData.refresh_rate + "Hz"
                                        font.pixelSize: 11
                                        color: displayRoot.mutedColor
                                    }

                                    // Current Scale Badge
                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: scalePillText.implicitWidth + 8
                                        height: 18
                                        radius: displayRoot.badgeRadius
                                        readonly property real cardScale: displayRoot.draftScales[monCard.modelData.name] ?? monCard.modelData.scale ?? 1.0
                                        readonly property bool isModified: Math.abs(cardScale - monCard.modelData.scale) > 0.01

                                        color: isSelected ? displayRoot.accentColor : displayRoot.surfaceColor
                                        border.width: 1
                                        border.color: isSelected ? displayRoot.accentColor : (isModified ? displayRoot.accentColor : displayRoot.borderColor)

                                        Behavior on radius {
                                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                        }

                                        Text {
                                            id: scalePillText
                                            anchors.centerIn: parent
                                            text: Math.round(parent.cardScale * 100) + "%"
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: isSelected ? Defaults.accentText : (parent.isModified ? displayRoot.accentColor : displayRoot.fgColor)
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: cardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    displayRoot.selectedIndex = monCard.index;
                                }
                            }
                        }
                    }
                }
            }

            // =========================================================
            // 2. Scale Setting Card
            // =========================================================
            Rectangle {
                width: parent.width
                height: scaleCol.implicitHeight + 28
                radius: displayRoot.cardRadius
                color: displayRoot.cardColor
                border.width: 1
                border.color: displayRoot.borderColor

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Column {
                    id: scaleCol
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 14

                    // Section Title & Readout Row
                    Item {
                        width: parent.width
                        height: Math.max(scaleTitleCol.implicitHeight, scaleReadoutBadge.height)

                        Column {
                            id: scaleTitleCol
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                text: "Display Scale (" + (displayRoot.currentDisplay ? displayRoot.currentDisplay.name : "") + ")"
                                font.pixelSize: 13
                                font.bold: true
                                color: displayRoot.fgColor
                            }

                            Text {
                                text: "Scale windows and content for comfortable viewing on high-resolution screens"
                                font.pixelSize: 11
                                color: displayRoot.mutedColor
                            }
                        }

                        // Large Scale Readout Badge
                        Rectangle {
                            id: scaleReadoutBadge
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            width: scaleReadoutText.implicitWidth + 18
                            height: 28
                            radius: displayRoot.badgeRadius
                            color: Qt.rgba(displayRoot.accentColor.r, displayRoot.accentColor.g, displayRoot.accentColor.b, 0.15)
                            border.width: 1
                            border.color: Qt.rgba(displayRoot.accentColor.r, displayRoot.accentColor.g, displayRoot.accentColor.b, 0.4)

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }

                            Text {
                                id: scaleReadoutText
                                anchors.centerIn: parent
                                text: Math.round(displayRoot.activeScale * 100) + "% (" + displayRoot.activeScale.toFixed(2) + "x)"
                                font.pixelSize: 12
                                font.bold: true
                                color: displayRoot.accentColor
                            }
                        }
                    }

                    // Quick Scale Presets (100%, 125%, 150%, 175%, 200%)
                    Column {
                        width: parent.width
                        spacing: 8

                        Text {
                            text: "PRESETS"
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.8
                            color: displayRoot.mutedColor
                        }

                        Row {
                            spacing: 8
                            width: parent.width

                            Repeater {
                                model: [1.0, 1.25, 1.5, 1.75, 2.0]

                                Rectangle {
                                    id: presetBtn
                                    required property real modelData

                                    readonly property bool isCurrent: Math.abs(displayRoot.activeScale - modelData) < 0.02
                                    width: Math.max(68, (scaleCol.width - 32) / 5)
                                    height: 42
                                    radius: displayRoot.buttonRadius
                                    color: isCurrent
                                           ? displayRoot.accentColor
                                           : (presetMouse.containsMouse ? displayRoot.surfaceColor : "transparent")
                                    border.width: 1
                                    border.color: isCurrent ? displayRoot.accentColor : (presetMouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor)

                                    Behavior on radius {
                                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation { duration: Motion.durFast }
                                    }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 2

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: Math.round(presetBtn.modelData * 100) + "%"
                                            font.pixelSize: 11
                                            font.bold: true
                                            color: presetBtn.isCurrent ? Defaults.accentText : displayRoot.fgColor
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: presetBtn.modelData.toFixed(2) + "x"
                                            font.pixelSize: 9
                                            color: presetBtn.isCurrent ? Defaults.accentTextMuted : displayRoot.mutedColor
                                        }
                                    }

                                    MouseArea {
                                        id: presetMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: displayRoot.setDraftScale(presetBtn.modelData)
                                    }
                                }
                            }
                        }
                    }

                    // Fine Slider Adjustment
                    Column {
                        width: parent.width
                        spacing: 8

                        Text {
                            text: "CUSTOM SCALE SLIDER"
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 0.6
                            color: displayRoot.mutedColor
                        }

                        Row {
                            width: parent.width
                            spacing: 10

                            // Stepper Minus Button (-5%)
                            Rectangle {
                                id: minusBtn
                                width: 32
                                height: 32
                                radius: displayRoot.buttonRadius
                                color: minusMouse.containsMouse ? displayRoot.surfaceColor : "transparent"
                                border.width: 1
                                border.color: minusMouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                anchors.verticalCenter: parent.verticalCenter

                                Behavior on radius {
                                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: Motion.durFast }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰍴"
                                    font.family: displayRoot.fontFamily
                                    font.pixelSize: 14
                                    color: displayRoot.activeScale > 1.0 ? displayRoot.fgColor : displayRoot.mutedColor
                                }

                                MouseArea {
                                    id: minusMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        let next = Math.max(1.0, displayRoot.activeScale - 0.05);
                                        displayRoot.setDraftScale(next);
                                    }
                                }
                            }

                            // Slider Track
                            Rectangle {
                                id: sliderTrack
                                width: parent.width - 84
                                height: 32
                                radius: displayRoot.buttonRadius
                                color: displayRoot.surfaceColor
                                border.width: 1
                                border.color: sliderMouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                anchors.verticalCenter: parent.verticalCenter
                                clip: true

                                Behavior on radius {
                                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: Motion.durFast }
                                }

                                // Fill Progress
                                Rectangle {
                                    id: fillBar
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    // Scale ranges from 1.0 (0%) to 2.25 (100%)
                                    readonly property real ratio: Math.max(0.0, Math.min(1.0, (displayRoot.activeScale - 1.0) / 1.25))
                                    width: Math.max(0, parent.width * ratio)
                                    color: Qt.rgba(displayRoot.accentColor.r, displayRoot.accentColor.g, displayRoot.accentColor.b, 0.22)

                                    Behavior on width {
                                        enabled: !displayRoot.isDraggingSlider
                                        NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                                    }
                                }

                                // Draggable Thumb Handle
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(2, Math.min(sliderTrack.width - width - 2, (sliderTrack.width - width) * fillBar.ratio))
                                    width: 10
                                    height: 22
                                    radius: displayRoot.themeRadius === 0 ? 0 : 3
                                    color: displayRoot.accentColor

                                    Behavior on radius {
                                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                    }
                                }

                                // Min / Max Range Text
                                Item {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12

                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "100%"
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: displayRoot.mutedColor
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "225%"
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: displayRoot.mutedColor
                                    }
                                }

                                MouseArea {
                                    id: sliderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor

                                    function updateFromMouse(mouseX) {
                                        let ratio = Math.max(0.0, Math.min(1.0, mouseX / sliderTrack.width));
                                        let newScale = 1.0 + (ratio * 1.25);
                                        // Round to 0.05 step
                                        newScale = Math.round(newScale / 0.05) * 0.05;
                                        displayRoot.setDraftScale(newScale);
                                    }

                                    onPressed: mouse => {
                                        displayRoot.isDraggingSlider = true;
                                        updateFromMouse(mouse.x);
                                    }

                                    onPositionChanged: mouse => {
                                        if (displayRoot.isDraggingSlider) {
                                            updateFromMouse(mouse.x);
                                        }
                                    }

                                    onReleased: {
                                        displayRoot.isDraggingSlider = false;
                                    }
                                }
                            }

                            // Stepper Plus Button (+5%)
                            Rectangle {
                                id: plusBtn
                                width: 32
                                height: 32
                                radius: displayRoot.buttonRadius
                                color: plusMouse.containsMouse ? displayRoot.surfaceColor : "transparent"
                                border.width: 1
                                border.color: plusMouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                anchors.verticalCenter: parent.verticalCenter

                                Behavior on radius {
                                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: Motion.durFast }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰐕"
                                    font.family: displayRoot.fontFamily
                                    font.pixelSize: 14
                                    color: displayRoot.activeScale < 2.25 ? displayRoot.fgColor : displayRoot.mutedColor
                                }

                                MouseArea {
                                    id: plusMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        let next = Math.min(2.25, displayRoot.activeScale + 0.05);
                                        displayRoot.setDraftScale(next);
                                    }
                                }
                            }
                        }
                    }

                    // Logical Resolution Note
                    Text {
                        text: {
                            if (!displayRoot.currentDisplay) return "";
                            let w = displayRoot.currentDisplay.width ?? 0;
                            let h = displayRoot.currentDisplay.height ?? 0;
                            let s = displayRoot.activeScale || 1.0;
                            let lw = Math.round(w / s);
                            let lh = Math.round(h / s);
                            return "Virtual Desktop: " + lw + " × " + lh + " logical pixels (native " + w + " × " + h + ")";
                        }
                        font.pixelSize: 11
                        color: displayRoot.mutedColor
                    }
                }
            }

            // =========================================================
            // 3. Layout Offset Card
            // =========================================================
            Rectangle {
                width: parent.width
                height: offsetCol.implicitHeight + 28
                radius: displayRoot.cardRadius
                color: displayRoot.cardColor
                border.width: 1
                border.color: displayRoot.borderColor

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Column {
                    id: offsetCol
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 14

                    // Section Title & Readout Row
                    Item {
                        width: parent.width
                        height: Math.max(offsetTitleCol.implicitHeight, offsetReadoutBadge.height)

                        Column {
                            id: offsetTitleCol
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                text: "Layout Offset (" + (displayRoot.currentDisplay ? displayRoot.currentDisplay.name : "") + ")"
                                font.pixelSize: 13
                                font.bold: true
                                color: displayRoot.fgColor
                            }

                            Text {
                                text: "Configure 2D screen coordinate placement relative to adjacent monitors"
                                font.pixelSize: 11
                                color: displayRoot.mutedColor
                            }
                        }

                        // Large Offset Readout Badge
                        Rectangle {
                            id: offsetReadoutBadge
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            width: offsetReadoutText.implicitWidth + 18
                            height: 28
                            radius: displayRoot.badgeRadius
                            color: Qt.rgba(displayRoot.accentColor.r, displayRoot.accentColor.g, displayRoot.accentColor.b, 0.15)
                            border.width: 1
                            border.color: Qt.rgba(displayRoot.accentColor.r, displayRoot.accentColor.g, displayRoot.accentColor.b, 0.4)

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }

                            Text {
                                id: offsetReadoutText
                                anchors.centerIn: parent
                                text: "X: " + displayRoot.activeX + "  •  Y: " + displayRoot.activeY
                                font.pixelSize: 12
                                font.bold: true
                                color: displayRoot.accentColor
                            }
                        }
                    }

                    // Row of Horizontal & Vertical Offset Control Boxes
                    Row {
                        width: parent.width
                        spacing: 12

                        // --- Horizontal (X) Offset Box ---
                        Rectangle {
                            width: (offsetCol.width - 12) / 2
                            height: xCol.implicitHeight + 20
                            radius: displayRoot.buttonRadius
                            color: displayRoot.surfaceColor
                            border.width: 1
                            border.color: displayRoot.borderColor

                            Column {
                                id: xCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                Text {
                                    text: "HORIZONTAL (X)"
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 0.8
                                    color: displayRoot.mutedColor
                                }

                                // Stepper Row
                                Row {
                                    width: parent.width
                                    spacing: 4

                                    // -50 Button
                                    Rectangle {
                                        width: 32; height: 32
                                        radius: displayRoot.buttonRadius
                                        color: xM50Mouse.containsMouse ? displayRoot.cardColor : "transparent"
                                        border.width: 1
                                        border.color: xM50Mouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                        Text { anchors.centerIn: parent; text: "-50"; font.pixelSize: 10; font.bold: true; color: displayRoot.fgColor }
                                        MouseArea {
                                            id: xM50Mouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftX(displayRoot.activeX - 50)
                                        }
                                    }

                                    // -10 Button
                                    Rectangle {
                                        width: 30; height: 32
                                        radius: displayRoot.buttonRadius
                                        color: xM10Mouse.containsMouse ? displayRoot.cardColor : "transparent"
                                        border.width: 1
                                        border.color: xM10Mouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                        Text { anchors.centerIn: parent; text: "󰍴"; font.family: displayRoot.fontFamily; font.pixelSize: 13; color: displayRoot.fgColor }
                                        MouseArea {
                                            id: xM10Mouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftX(displayRoot.activeX - 10)
                                        }
                                    }

                                    // Editable Input
                                    Rectangle {
                                        width: parent.width - (32 * 2 + 30 * 2 + 16)
                                        height: 32
                                        radius: displayRoot.buttonRadius
                                        color: displayRoot.cardColor
                                        border.width: 1
                                        border.color: xInput.activeFocus ? displayRoot.accentColor : displayRoot.borderColor

                                        TextInput {
                                            id: xInput
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            verticalAlignment: TextInput.AlignVCenter
                                            horizontalAlignment: TextInput.AlignHCenter
                                            text: String(displayRoot.activeX)
                                            font.pixelSize: 12
                                            font.bold: true
                                            color: displayRoot.fgColor
                                            selectByMouse: true
                                            onEditingFinished: {
                                                let parsed = parseInt(text.trim(), 10);
                                                if (!isNaN(parsed)) displayRoot.setDraftX(parsed);
                                                else text = String(displayRoot.activeX);
                                            }
                                        }

                                        Connections {
                                            target: displayRoot
                                            function onActiveXChanged() {
                                                if (!xInput.activeFocus) {
                                                    xInput.text = String(displayRoot.activeX);
                                                }
                                            }
                                        }
                                    }

                                    // +10 Button
                                    Rectangle {
                                        width: 30; height: 32
                                        radius: displayRoot.buttonRadius
                                        color: xP10Mouse.containsMouse ? displayRoot.cardColor : "transparent"
                                        border.width: 1
                                        border.color: xP10Mouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                        Text { anchors.centerIn: parent; text: "󰐕"; font.family: displayRoot.fontFamily; font.pixelSize: 13; color: displayRoot.fgColor }
                                        MouseArea {
                                            id: xP10Mouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftX(displayRoot.activeX + 10)
                                        }
                                    }

                                    // +50 Button
                                    Rectangle {
                                        width: 32; height: 32
                                        radius: displayRoot.buttonRadius
                                        color: xP50Mouse.containsMouse ? displayRoot.cardColor : "transparent"
                                        border.width: 1
                                        border.color: xP50Mouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                        Text { anchors.centerIn: parent; text: "+50"; font.pixelSize: 10; font.bold: true; color: displayRoot.fgColor }
                                        MouseArea {
                                            id: xP50Mouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftX(displayRoot.activeX + 50)
                                        }
                                    }
                                }

                                // Quick Alignment Presets
                                Row {
                                    width: parent.width
                                    spacing: 6

                                    Rectangle {
                                        width: (parent.width - 6) / 2
                                        height: 26
                                        radius: displayRoot.badgeRadius
                                        color: displayRoot.activeX === 0 ? displayRoot.accentColor : (xZeroMouse.containsMouse ? displayRoot.cardColor : "transparent")
                                        border.width: 1
                                        border.color: displayRoot.activeX === 0 ? displayRoot.accentColor : displayRoot.borderColor
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Origin (x=0)"
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: displayRoot.activeX === 0 ? Defaults.accentText : displayRoot.fgColor
                                        }
                                        MouseArea {
                                            id: xZeroMouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftX(0)
                                        }
                                    }

                                    Rectangle {
                                        id: xCenterBtn
                                        readonly property int centerOffset: {
                                            if (!displayRoot.displays || displayRoot.displays.length < 2) return 0;
                                            let other = displayRoot.displays.find(d => d.name !== (displayRoot.currentDisplay ? displayRoot.currentDisplay.name : ""));
                                            if (!other) return 0;
                                            let otherScale = displayRoot.draftScales[other.name] ?? other.scale ?? 1.0;
                                            let myScale = displayRoot.activeScale || 1.0;
                                            let otherW = Math.round(other.width / otherScale);
                                            let myW = Math.round((displayRoot.currentDisplay ? displayRoot.currentDisplay.width ?? 0 : 0) / myScale);
                                            return Math.max(0, Math.round((otherW - myW) / 2));
                                        }
                                        width: (parent.width - 6) / 2
                                        height: 26
                                        radius: displayRoot.badgeRadius
                                        color: displayRoot.activeX === centerOffset && centerOffset > 0 ? displayRoot.accentColor : (xCenterMouse.containsMouse ? displayRoot.cardColor : "transparent")
                                        border.width: 1
                                        border.color: displayRoot.activeX === centerOffset && centerOffset > 0 ? displayRoot.accentColor : displayRoot.borderColor
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Center (" + xCenterBtn.centerOffset + "px)"
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: displayRoot.activeX === xCenterBtn.centerOffset && xCenterBtn.centerOffset > 0 ? Defaults.accentText : displayRoot.fgColor
                                        }
                                        MouseArea {
                                            id: xCenterMouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftX(xCenterBtn.centerOffset)
                                        }
                                    }
                                }
                            }
                        }

                        // --- Vertical (Y) Offset Box ---
                        Rectangle {
                            width: (offsetCol.width - 12) / 2
                            height: yCol.implicitHeight + 20
                            radius: displayRoot.buttonRadius
                            color: displayRoot.surfaceColor
                            border.width: 1
                            border.color: displayRoot.borderColor

                            Column {
                                id: yCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                Text {
                                    text: "VERTICAL (Y)"
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 0.8
                                    color: displayRoot.mutedColor
                                }

                                // Stepper Row
                                Row {
                                    width: parent.width
                                    spacing: 4

                                    // -50 Button
                                    Rectangle {
                                        width: 32; height: 32
                                        radius: displayRoot.buttonRadius
                                        color: yM50Mouse.containsMouse ? displayRoot.cardColor : "transparent"
                                        border.width: 1
                                        border.color: yM50Mouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                        Text { anchors.centerIn: parent; text: "-50"; font.pixelSize: 10; font.bold: true; color: displayRoot.fgColor }
                                        MouseArea {
                                            id: yM50Mouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftY(displayRoot.activeY - 50)
                                        }
                                    }

                                    // -10 Button
                                    Rectangle {
                                        width: 30; height: 32
                                        radius: displayRoot.buttonRadius
                                        color: yM10Mouse.containsMouse ? displayRoot.cardColor : "transparent"
                                        border.width: 1
                                        border.color: yM10Mouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                        Text { anchors.centerIn: parent; text: "󰍴"; font.family: displayRoot.fontFamily; font.pixelSize: 13; color: displayRoot.fgColor }
                                        MouseArea {
                                            id: yM10Mouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftY(displayRoot.activeY - 10)
                                        }
                                    }

                                    // Editable Input
                                    Rectangle {
                                        width: parent.width - (32 * 2 + 30 * 2 + 16)
                                        height: 32
                                        radius: displayRoot.buttonRadius
                                        color: displayRoot.cardColor
                                        border.width: 1
                                        border.color: yInput.activeFocus ? displayRoot.accentColor : displayRoot.borderColor

                                        TextInput {
                                            id: yInput
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            verticalAlignment: TextInput.AlignVCenter
                                            horizontalAlignment: TextInput.AlignHCenter
                                            text: String(displayRoot.activeY)
                                            font.pixelSize: 12
                                            font.bold: true
                                            color: displayRoot.fgColor
                                            selectByMouse: true
                                            onEditingFinished: {
                                                let parsed = parseInt(text.trim(), 10);
                                                if (!isNaN(parsed)) displayRoot.setDraftY(parsed);
                                                else text = String(displayRoot.activeY);
                                            }
                                        }

                                        Connections {
                                            target: displayRoot
                                            function onActiveYChanged() {
                                                if (!yInput.activeFocus) {
                                                    yInput.text = String(displayRoot.activeY);
                                                }
                                            }
                                        }
                                    }

                                    // +10 Button
                                    Rectangle {
                                        width: 30; height: 32
                                        radius: displayRoot.buttonRadius
                                        color: yP10Mouse.containsMouse ? displayRoot.cardColor : "transparent"
                                        border.width: 1
                                        border.color: yP10Mouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                        Text { anchors.centerIn: parent; text: "󰐕"; font.family: displayRoot.fontFamily; font.pixelSize: 13; color: displayRoot.fgColor }
                                        MouseArea {
                                            id: yP10Mouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftY(displayRoot.activeY + 10)
                                        }
                                    }

                                    // +50 Button
                                    Rectangle {
                                        width: 32; height: 32
                                        radius: displayRoot.buttonRadius
                                        color: yP50Mouse.containsMouse ? displayRoot.cardColor : "transparent"
                                        border.width: 1
                                        border.color: yP50Mouse.containsMouse ? displayRoot.accentColor : displayRoot.borderColor
                                        Text { anchors.centerIn: parent; text: "+50"; font.pixelSize: 10; font.bold: true; color: displayRoot.fgColor }
                                        MouseArea {
                                            id: yP50Mouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftY(displayRoot.activeY + 50)
                                        }
                                    }
                                }

                                // Quick Alignment Presets
                                Row {
                                    width: parent.width
                                    spacing: 6

                                    Rectangle {
                                        width: (parent.width - 6) / 2
                                        height: 26
                                        radius: displayRoot.badgeRadius
                                        color: displayRoot.activeY === 0 ? displayRoot.accentColor : (yZeroMouse.containsMouse ? displayRoot.cardColor : "transparent")
                                        border.width: 1
                                        border.color: displayRoot.activeY === 0 ? displayRoot.accentColor : displayRoot.borderColor
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Origin (y=0)"
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: displayRoot.activeY === 0 ? Defaults.accentText : displayRoot.fgColor
                                        }
                                        MouseArea {
                                            id: yZeroMouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftY(0)
                                        }
                                    }

                                    Rectangle {
                                        id: yStackBtn
                                        readonly property int stackOffset: {
                                            if (!displayRoot.displays || displayRoot.displays.length < 2) return 0;
                                            let other = displayRoot.displays.find(d => d.name !== (displayRoot.currentDisplay ? displayRoot.currentDisplay.name : ""));
                                            if (!other) return 0;
                                            let otherScale = displayRoot.draftScales[other.name] ?? other.scale ?? 1.0;
                                            return Math.round(other.height / otherScale);
                                        }
                                        width: (parent.width - 6) / 2
                                        height: 26
                                        radius: displayRoot.badgeRadius
                                        color: displayRoot.activeY === stackOffset && stackOffset > 0 ? displayRoot.accentColor : (yStackMouse.containsMouse ? displayRoot.cardColor : "transparent")
                                        border.width: 1
                                        border.color: displayRoot.activeY === stackOffset && stackOffset > 0 ? displayRoot.accentColor : displayRoot.borderColor
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Stack Below (" + yStackBtn.stackOffset + ")"
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: displayRoot.activeY === yStackBtn.stackOffset && yStackBtn.stackOffset > 0 ? Defaults.accentText : displayRoot.fgColor
                                        }
                                        MouseArea {
                                            id: yStackMouse
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: displayRoot.setDraftY(yStackBtn.stackOffset)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // =========================================================
            // 4. Display Technical Information Card
            // =========================================================
            Rectangle {
                width: parent.width
                height: infoCol.implicitHeight + 28
                radius: displayRoot.cardRadius
                color: displayRoot.cardColor
                border.width: 1
                border.color: displayRoot.borderColor

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Column {
                    id: infoCol
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 12

                    Text {
                        text: "TECHNICAL SPECIFICATIONS"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.6
                        color: displayRoot.mutedColor
                    }

                    Grid {
                        width: parent.width
                        columns: 2
                        rowSpacing: 10
                        columnSpacing: 16

                        // Row 1: Model & Connector
                        Column {
                            width: (infoCol.width - 16) / 2
                            spacing: 2
                            Text { text: "Model"; font.pixelSize: 11; color: displayRoot.mutedColor }
                            Text { text: displayRoot.currentDisplay ? displayRoot.currentDisplay.friendly_name : "—"; font.pixelSize: 13; font.bold: true; color: displayRoot.fgColor; elide: Text.ElideRight; width: parent.width }
                        }
                        Column {
                            width: (infoCol.width - 16) / 2
                            spacing: 2
                            Text { text: "Connector"; font.pixelSize: 11; color: displayRoot.mutedColor }
                            Text { text: displayRoot.currentDisplay ? displayRoot.currentDisplay.name : "—"; font.pixelSize: 13; font.bold: true; color: displayRoot.accentColor }
                        }

                        // Row 2: Resolution & Refresh Rate
                        Column {
                            width: (infoCol.width - 16) / 2
                            spacing: 2
                            Text { text: "Native Resolution"; font.pixelSize: 11; color: displayRoot.mutedColor }
                            Text { text: displayRoot.currentDisplay ? (displayRoot.currentDisplay.width + " × " + displayRoot.currentDisplay.height) : "—"; font.pixelSize: 13; font.bold: true; color: displayRoot.fgColor }
                        }
                        Column {
                            width: (infoCol.width - 16) / 2
                            spacing: 2
                            Text { text: "Refresh Rate"; font.pixelSize: 11; color: displayRoot.mutedColor }
                            Text { text: displayRoot.currentDisplay ? (displayRoot.currentDisplay.refresh_rate + " Hz") : "—"; font.pixelSize: 13; font.bold: true; color: displayRoot.fgColor }
                        }

                        // Row 3: Physical Size & Layout Position
                        Column {
                            width: (infoCol.width - 16) / 2
                            spacing: 2
                            Text { text: "Physical Dimensions"; font.pixelSize: 11; color: displayRoot.mutedColor }
                            Text {
                                text: {
                                    if (!displayRoot.currentDisplay) return "—";
                                    let pw = displayRoot.currentDisplay.physical_width_mm;
                                    let ph = displayRoot.currentDisplay.physical_height_mm;
                                    if (!pw || !ph) return "Standard";
                                    let diagInches = Math.round(Math.sqrt(pw*pw + ph*ph) / 25.4);
                                    return pw + " × " + ph + " mm (~" + diagInches + "\")";
                                }
                                font.pixelSize: 13
                                font.bold: true
                                color: displayRoot.fgColor
                            }
                        }
                        Column {
                            width: (infoCol.width - 16) / 2
                            spacing: 2
                            Text { text: "Layout Offset"; font.pixelSize: 11; color: displayRoot.mutedColor }
                            Text {
                                text: displayRoot.currentDisplay ? ("x: " + displayRoot.activeX + ", y: " + displayRoot.activeY) : "—";
                                font.pixelSize: 13
                                font.bold: true
                                color: displayRoot.fgColor
                            }
                        }
                    }
                }
            }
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
