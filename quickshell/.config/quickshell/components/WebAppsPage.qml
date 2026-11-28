pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "."

// Web Apps Management Page for Settings Dialog
// Integrates with dotfiles webapp engine (~/.local/bin/webapp)
Item {
    id: webappsRoot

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
    readonly property int themeRadius: webappsRoot.themeData.border_radius ?? 16
    readonly property int cardRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.70))
    readonly property int buttonRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.50))
    readonly property int badgeRadius: themeRadius === 0 ? 0 : Math.max(2, Math.round(themeRadius * 0.30))
    readonly property int iconRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.45))

    property var webappsList: []
    property bool isRefreshing: false
    property bool isExecuting: false
    property string statusMessage: ""

    signal requestCreate()

    // -------------------------------------------------------------
    // CLI Integration: list, open, add, remove, icon, sync
    // -------------------------------------------------------------
    readonly property string webappBin: Quickshell.env("HOME") + "/.local/bin/webapp"

    Process {
        id: listProc
        command: [webappsRoot.webappBin, "list", "--json"]
        stdout: StdioCollector {
            id: listOut
        }
        onExited: (code) => {
            webappsRoot.isRefreshing = false;
            if (code === 0 && listOut.text.trim().length > 0) {
                try {
                    let parsed = JSON.parse(listOut.text.trim());
                    webappsRoot.webappsList = parsed || [];
                } catch (e) {
                    console.warn("[WebAppsPage] Failed to parse webapp list:", e);
                }
            }
        }
    }

    Process {
        id: actionProc
        stderr: StdioCollector {
            id: actionErr
        }
        onExited: (code) => {
            webappsRoot.isExecuting = false;
            webappsRoot.refresh();
            if (code === 0) {
                webappsRoot.statusMessage = "Operation completed successfully";
            } else {
                webappsRoot.statusMessage = "Error: " + (actionErr.text.trim().split("\n").pop() || "operation finished with code " + code);
            }
            statusClearTimer.restart();
        }
    }

    // Separate from actionProc, so opening an app can't kill a running sync or removal.
    Process {
        id: openProc
        stderr: StdioCollector {
            id: openErr
        }
        onExited: (code) => {
            if (code !== 0) {
                webappsRoot.statusMessage = "Error: " + (openErr.text.trim().split("\n").pop() || "couldn't open the app (exit " + code + ")");
                statusClearTimer.restart();
            }
            webappsRoot.refresh();
        }
    }

    Timer {
        id: statusClearTimer
        interval: 3500
        onTriggered: webappsRoot.statusMessage = ""
    }

    function refresh(): void {
        if (isRefreshing) return;
        isRefreshing = true;
        listProc.running = false;
        listProc.running = true;
    }

    function openApp(name): void {
        openProc.command = [webappBin, "open", name];
        openProc.running = true;
    }

    function syncAll(): void {
        if (isExecuting) return;
        isExecuting = true;
        statusMessage = "Syncing web applications...";
        actionProc.command = [webappBin, "sync"];
        actionProc.running = false;
        actionProc.running = true;
    }

    function refreshIcon(name): void {
        if (isExecuting) return;
        isExecuting = true;
        statusMessage = "Re-fetching icon for " + name + "...";
        actionProc.command = [webappBin, "icon", name];
        actionProc.running = false;
        actionProc.running = true;
    }

    function removeApp(name): void {
        if (isExecuting) return;
        isExecuting = true;
        statusMessage = "Removing " + name + "...";
        actionProc.command = [webappBin, "remove", name];
        actionProc.running = false;
        actionProc.running = true;
    }

    Component.onCompleted: refresh()

    onVisibleChanged: {
        if (visible) refresh();
    }

    // -------------------------------------------------------------
    // Page Content Layout
    // -------------------------------------------------------------

    // -------------------------------------------------------------
    // Page Content Layout: Standardized Section Header & In-Content Actions
    // -------------------------------------------------------------
    Item {
        id: sectionHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        height: 26

        // Left: Section Category & Count
        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                text: "INSTALLED APPLICATIONS"
                font.family: webappsRoot.fontFamily
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
                color: webappsRoot.mutedColor
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }

            Text {
                text: {
                    let total = webappsRoot.webappsList.length;
                    let running = 0;
                    for (let i = 0; i < total; i++) {
                        if (webappsRoot.webappsList[i].running) running++;
                    }
                    return "•  " + total + " installed" + (running > 0 ? (" (" + running + " running)") : "");
                }
                font.family: webappsRoot.fontFamily
                font.pixelSize: 10
                font.bold: true
                color: webappsRoot.accentColor
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }
        }

        // Right: In-Content Actions (Sync Launchers & Add App)
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Sync Desktop Launchers Button
            Rectangle {
                width: syncRow.implicitWidth + 14
                height: 26
                radius: webappsRoot.buttonRadius
                color: syncMouse.containsMouse ? webappsRoot.surfaceColor : "transparent"
                border.width: 1
                border.color: syncMouse.containsMouse ? (webappsRoot.themeData.foreground_muted ?? Defaults.foregroundMuted) : webappsRoot.borderColor

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Row {
                    id: syncRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰑐"
                        font.family: webappsRoot.fontFamily
                        font.pixelSize: 11
                        color: webappsRoot.fgColor
                        rotation: (webappsRoot.isRefreshing || webappsRoot.isExecuting) ? 360 : 0
                        Behavior on rotation {
                            NumberAnimation { duration: 800; loops: Animation.Infinite }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Sync"
                        font.family: webappsRoot.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: webappsRoot.fgColor
                    }
                }

                MouseArea {
                    id: syncMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: webappsRoot.syncAll()
                }
            }

            // Add Web App Button (Accent Fill)
            Rectangle {
                width: addBtnRow.implicitWidth + 14
                height: 26
                radius: webappsRoot.buttonRadius
                color: addMouse.containsMouse ? Qt.lighter(webappsRoot.accentColor, 1.1) : webappsRoot.accentColor

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Row {
                    id: addBtnRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰐕"
                        font.family: webappsRoot.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: Defaults.accentText
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Add App"
                        font.family: webappsRoot.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: Defaults.accentText
                    }
                }

                MouseArea {
                    id: addMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: webappsRoot.requestCreate()
                }
            }
        }
    }

    // App Cards List
    Item {
        id: listContainer
        anchors.top: sectionHeader.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right

        ListView {
            id: appsListView
            anchors.fill: parent
            spacing: 8
            clip: true
            model: webappsRoot.webappsList

            delegate: Rectangle {
                id: appCard
                required property var modelData
                width: appsListView.width
                height: 70
                radius: webappsRoot.cardRadius
                color: webappsRoot.cardColor
                border.width: 1
                border.color: cardMouse.containsMouse ? Qt.rgba(webappsRoot.accentColor.r, webappsRoot.accentColor.g, webappsRoot.accentColor.b, 0.4) : webappsRoot.borderColor

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on border.color {
                    ColorAnimation { duration: Motion.durFast }
                }

                MouseArea {
                    id: cardMouse
                    anchors.fill: parent
                    hoverEnabled: true
                }

                Item {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12

                    // Left cluster: Icon + Info
                    Row {
                        anchors.left: parent.left
                        anchors.right: buttonsRow.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        // App Icon + Running Indicator Dot
                        Item {
                            width: 44
                            height: 44
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                anchors.fill: parent
                                radius: webappsRoot.iconRadius
                                color: Qt.rgba(0, 0, 0, 0.25)
                                border.width: 1
                                border.color: webappsRoot.borderColor

                                Behavior on radius {
                                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                }

                                Image {
                                    id: appIconImg
                                    anchors.centerIn: parent
                                    width: 30
                                    height: 30
                                    source: appCard.modelData.icon ? ("file://" + appCard.modelData.icon) : ""
                                    sourceSize.width: 60
                                    sourceSize.height: 60
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: appIconImg.status !== Image.Ready
                                    text: {
                                        let t = appCard.modelData.title || appCard.modelData.name || "W";
                                        return t.charAt(0).toUpperCase();
                                    }
                                    font.family: webappsRoot.fontFamily
                                    font.pixelSize: 16
                                    font.bold: true
                                    color: webappsRoot.accentColor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: webappsRoot.openApp(appCard.modelData.name)
                                }
                            }

                            // Glowing Running Indicator Dot
                            Rectangle {
                                width: 9
                                height: 9
                                radius: webappsRoot.themeRadius === 0 ? 0 : 4.5
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: -2
                                color: appCard.modelData.running ? webappsRoot.successColor : webappsRoot.mutedColor
                                border.width: 1.5
                                border.color: webappsRoot.cardColor

                                Behavior on radius {
                                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                }
                            }
                        }

                        // App Info Column
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            width: parent.width - 56

                            Row {
                                spacing: 8
                                width: parent.width

                                Text {
                                    text: appCard.modelData.title || appCard.modelData.name
                                    font.family: webappsRoot.fontFamily
                                    font.pixelSize: 13
                                    font.bold: true
                                    color: webappsRoot.fgColor
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                // Identifier tag
                                Text {
                                    text: "(" + appCard.modelData.name + ")"
                                    font.family: webappsRoot.fontFamily
                                    font.pixelSize: 11
                                    color: webappsRoot.mutedColor
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Text {
                                text: appCard.modelData.url
                                font.family: webappsRoot.fontFamily
                                font.pixelSize: 11
                                color: webappsRoot.mutedColor
                                elide: Text.ElideRight
                                width: parent.width
                            }

                            // Meta Badges (Running, Profile, Source)
                            Row {
                                spacing: 6

                                // Running Badge
                                Rectangle {
                                    width: runBadgeText.implicitWidth + 8
                                    height: 16
                                    radius: webappsRoot.badgeRadius
                                    color: appCard.modelData.running
                                           ? Qt.rgba(webappsRoot.successColor.r, webappsRoot.successColor.g, webappsRoot.successColor.b, 0.2)
                                           : Qt.rgba(webappsRoot.mutedColor.r, webappsRoot.mutedColor.g, webappsRoot.mutedColor.b, 0.15)

                                    Behavior on radius {
                                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                    }

                                    Text {
                                        id: runBadgeText
                                        anchors.centerIn: parent
                                        text: appCard.modelData.running ? "Running" : "Idle"
                                        font.family: webappsRoot.fontFamily
                                        font.pixelSize: 9
                                        font.bold: true
                                        color: appCard.modelData.running ? webappsRoot.successColor : webappsRoot.mutedColor
                                    }
                                }

                                // Profile Badge
                                Rectangle {
                                    width: profBadgeText.implicitWidth + 8
                                    height: 16
                                    radius: webappsRoot.badgeRadius
                                    color: appCard.modelData.isolated
                                           ? Qt.rgba(webappsRoot.accentColor.r, webappsRoot.accentColor.g, webappsRoot.accentColor.b, 0.15)
                                           : Qt.rgba(webappsRoot.mutedColor.r, webappsRoot.mutedColor.g, webappsRoot.mutedColor.b, 0.1)

                                    Behavior on radius {
                                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                    }

                                    Text {
                                        id: profBadgeText
                                        anchors.centerIn: parent
                                        text: appCard.modelData.isolated ? "Isolated Profile" : "Shared Profile"
                                        font.family: webappsRoot.fontFamily
                                        font.pixelSize: 9
                                        color: appCard.modelData.isolated ? webappsRoot.accentColor : webappsRoot.mutedColor
                                    }
                                }

                                // Default Source Badge
                                Rectangle {
                                    visible: appCard.modelData.source && appCard.modelData.source.indexOf("default") !== -1
                                    width: defBadgeText.implicitWidth + 8
                                    height: 16
                                    radius: webappsRoot.badgeRadius
                                    color: Qt.rgba(webappsRoot.mutedColor.r, webappsRoot.mutedColor.g, webappsRoot.mutedColor.b, 0.1)

                                    Behavior on radius {
                                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                    }

                                    Text {
                                        id: defBadgeText
                                        anchors.centerIn: parent
                                        text: "Default"
                                        font.family: webappsRoot.fontFamily
                                        font.pixelSize: 9
                                        color: webappsRoot.mutedColor
                                    }
                                }
                            }
                        }
                    }

                    // Action Buttons Row (Re-fetch Icon, Delete)
                    Row {
                        id: buttonsRow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        // Re-fetch Icon Button
                        Rectangle {
                            width: 32
                            height: 32
                            radius: webappsRoot.buttonRadius
                            color: iconMouse.containsMouse ? webappsRoot.surfaceColor : "transparent"
                            border.width: 1
                            border.color: webappsRoot.borderColor

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }
                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "󰑐"
                                font.family: webappsRoot.fontFamily
                                font.pixelSize: 13
                                color: iconMouse.containsMouse ? webappsRoot.accentColor : webappsRoot.mutedColor
                            }

                            MouseArea {
                                id: iconMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: webappsRoot.refreshIcon(appCard.modelData.name)
                            }
                        }

                        // Remove App Button
                        Rectangle {
                            width: 32
                            height: 32
                            radius: webappsRoot.buttonRadius
                            color: removeMouse.containsMouse ? Qt.rgba(webappsRoot.urgentColor.r, webappsRoot.urgentColor.g, webappsRoot.urgentColor.b, 0.2) : "transparent"
                            border.width: 1
                            border.color: removeMouse.containsMouse ? webappsRoot.urgentColor : webappsRoot.borderColor

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }
                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Motion.durFast }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "󰆴"
                                font.family: webappsRoot.fontFamily
                                font.pixelSize: 14
                                color: removeMouse.containsMouse ? webappsRoot.urgentColor : webappsRoot.mutedColor
                            }

                            MouseArea {
                                id: removeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: webappsRoot.removeApp(appCard.modelData.name)
                            }
                        }
                    }
                }
            }

            // Empty State
            Item {
                anchors.centerIn: parent
                width: 260
                height: 140
                visible: webappsRoot.webappsList.length === 0 && !webappsRoot.isRefreshing

                Column {
                    anchors.centerIn: parent
                    spacing: 10

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "󰖟"
                        font.family: webappsRoot.fontFamily
                        font.pixelSize: 32
                        color: webappsRoot.mutedColor
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "No Web Apps Installed"
                        font.family: webappsRoot.fontFamily
                        font.pixelSize: 14
                        font.bold: true
                        color: webappsRoot.fgColor
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Click below to install your first web application."
                        font.family: webappsRoot.fontFamily
                        font.pixelSize: 11
                        color: webappsRoot.mutedColor
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: emptyAddText.implicitWidth + 20
                        height: 30
                        radius: webappsRoot.buttonRadius
                        color: webappsRoot.accentColor

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }

                        Text {
                            id: emptyAddText
                            anchors.centerIn: parent
                            text: "+ Add Web App"
                            font.family: webappsRoot.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                            color: Defaults.accentText
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: webappsRoot.requestCreate()
                        }
                    }
                }
            }
        }
    }
}
