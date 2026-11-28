import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "."

// Modal Dialog to Create / Register New Web Applications
Item {
    id: modalRoot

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
    readonly property int themeRadius: modalRoot.themeData.border_radius ?? 16
    readonly property int containerRadius: modalRoot.themeData.container_radius ?? (themeRadius === 0 ? 0 : 16)
    readonly property int cardRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.70))
    readonly property int buttonRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.50))
    readonly property int inputRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.45))
    readonly property int badgeRadius: themeRadius === 0 ? 0 : Math.max(2, Math.round(themeRadius * 0.30))
    readonly property int iconRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.45))

    property bool isOpen: false
    property bool isExecuting: false
    property string errorMessage: ""

    // Form inputs
    property string appName: ""
    property string appUrl: ""
    property string appTitle: ""
    property bool isIsolated: false

    signal appCreated(string name)

    readonly property string webappBin: Quickshell.env("HOME") + "/.local/bin/webapp"

    Process {
        id: addProc
        stdout: StdioCollector { id: addStdout }
        stderr: StdioCollector { id: addStderr }
        onExited: (code) => {
            modalRoot.isExecuting = false;
            if (code === 0) {
                let createdName = modalRoot.appName.trim().toLowerCase();
                modalRoot.appCreated(createdName);
                modalRoot.resetForm();
                modalRoot.close();
            } else {
                let err = addStderr.text.trim() || addStdout.text.trim();
                modalRoot.errorMessage = err.length > 0 ? err : ("Failed with exit code " + code);
            }
        }
    }

    function open(): void {
        resetForm();
        isOpen = true;
        nameField.forceActiveFocus();
    }

    function close(): void {
        isOpen = false;
        errorMessage = "";
    }

    function resetForm(): void {
        appName = "";
        appUrl = "";
        appTitle = "";
        isIsolated = false;
        errorMessage = "";
    }

    function submit(): void {
        if (isExecuting) return;    // Enter again would kill the running add
        let name = appName.trim().toLowerCase().replace(/[^a-z0-9-]/g, "");
        let url = appUrl.trim();

        if (!name) {
            errorMessage = "Identifier is required (lowercase letters, numbers, hyphens).";
            nameField.forceActiveFocus();
            return;
        }

        if (!url) {
            errorMessage = "Application URL is required.";
            urlField.forceActiveFocus();
            return;
        }

        if (!url.startsWith("http://") && !url.startsWith("https://")) {
            url = "https://" + url;
        }

        let args = [webappBin, "add", name, url];
        if (appTitle.trim().length > 0) {
            args.push("--title", appTitle.trim());
        }
        if (isIsolated) {
            args.push("--isolated");
        }

        isExecuting = true;
        errorMessage = "";
        addProc.command = args;
        addProc.running = false;
        addProc.running = true;
    }

    visible: opacity > 0.001
    opacity: isOpen ? 1.0 : 0.0

    Behavior on opacity {
        NumberAnimation {
            duration: modalRoot.isOpen ? Motion.durNormal : Motion.durFast
            easing.type: Motion.easeStandard
        }
    }

    // Modal Scrim (darkens the view behind it)
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.65)

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.ArrowCursor
            onClicked: {
                if (!modalRoot.isExecuting) {
                    modalRoot.close();
                }
            }
        }
    }

    // Central Dialog Card
    Rectangle {
        id: dialogCard
        width: 490
        height: contentCol.implicitHeight + 40
        anchors.centerIn: parent
        radius: modalRoot.containerRadius
        color: modalRoot.cardColor
        border.width: 1
        border.color: modalRoot.borderColor
        clip: true

        scale: modalRoot.isOpen ? 1.0 : 0.94
        transformOrigin: Item.Center

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Motion.durNormal
                easing.type: Motion.easeSpring
                easing.overshoot: Motion.overshootBounce
            }
        }
        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on border.color {
            ColorAnimation { duration: Motion.durFast }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: (mouse) => { mouse.accepted = true; }
        }

        Column {
            id: contentCol
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 20
            spacing: 16

            // Header Row (Icon, Title, Subtitle, Close Button)
            Item {
                width: parent.width
                height: 40

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Rectangle {
                        width: 36
                        height: 36
                        radius: modalRoot.iconRadius
                        color: Qt.rgba(modalRoot.accentColor.r, modalRoot.accentColor.g, modalRoot.accentColor.b, 0.15)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "󰖟"
                            font.family: modalRoot.fontFamily
                            font.pixelSize: 20
                            color: modalRoot.accentColor
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: "Create Web Application"
                            font.family: modalRoot.fontFamily
                            font.pixelSize: 15
                            font.bold: true
                            color: modalRoot.fgColor
                        }

                        Text {
                            text: "Standalone Chromium window managed by dotfiles"
                            font.family: modalRoot.fontFamily
                            font.pixelSize: 11
                            color: modalRoot.mutedColor
                        }
                    }
                }

                // Close ✕ button
                Rectangle {
                    width: 28
                    height: 28
                    radius: modalRoot.themeRadius === 0 ? 0 : 14
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    color: closeMouse.containsMouse ? modalRoot.surfaceColor : "transparent"

                    Behavior on radius {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }
                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        font.family: modalRoot.fontFamily
                        font.pixelSize: 12
                        color: closeMouse.containsMouse ? modalRoot.fgColor : modalRoot.mutedColor
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: modalRoot.close()
                    }
                }
            }

            // Divider
            Rectangle {
                width: parent.width
                height: 1
                color: modalRoot.borderColor
            }

            // Form Inputs Container
            Column {
                width: parent.width
                spacing: 12

                // Row: Identifier & Display Title
                Row {
                    width: parent.width
                    spacing: 12

                    // Identifier Field
                    Column {
                        width: Math.round((parent.width - 12) * 0.48)
                        spacing: 4

                        Row {
                            spacing: 4
                            Text {
                                text: "Identifier"
                                font.family: modalRoot.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                color: modalRoot.fgColor
                            }
                            Text {
                                text: "*"
                                font.family: modalRoot.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                color: modalRoot.urgentColor
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 36
                            radius: modalRoot.inputRadius
                            color: Qt.rgba(0, 0, 0, 0.25)
                            border.width: 1
                            border.color: nameField.activeFocus ? modalRoot.accentColor : modalRoot.borderColor

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Motion.durFast }
                            }

                            TextInput {
                                id: nameField
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: modalRoot.fontFamily
                                font.pixelSize: 12
                                color: modalRoot.fgColor
                                selectByMouse: true
                                text: modalRoot.appName
                                onTextChanged: modalRoot.appName = text
                                Keys.onReturnPressed: modalRoot.submit()

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "e.g. figma"
                                    font.family: modalRoot.fontFamily
                                    font.pixelSize: 12
                                    color: Qt.rgba(modalRoot.mutedColor.r, modalRoot.mutedColor.g, modalRoot.mutedColor.b, 0.4)
                                    visible: !nameField.text && !nameField.activeFocus
                                }
                            }
                        }
                    }

                    // Display Title Field
                    Column {
                        width: Math.round((parent.width - 12) * 0.52)
                        spacing: 4

                        Text {
                            text: "Display Name (optional)"
                            font.family: modalRoot.fontFamily
                            font.pixelSize: 11
                            color: modalRoot.mutedColor
                        }

                        Rectangle {
                            width: parent.width
                            height: 36
                            radius: modalRoot.inputRadius
                            color: Qt.rgba(0, 0, 0, 0.25)
                            border.width: 1
                            border.color: titleField.activeFocus ? modalRoot.accentColor : modalRoot.borderColor

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Motion.durFast }
                            }

                            TextInput {
                                id: titleField
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: modalRoot.fontFamily
                                font.pixelSize: 12
                                color: modalRoot.fgColor
                                selectByMouse: true
                                text: modalRoot.appTitle
                                onTextChanged: modalRoot.appTitle = text
                                Keys.onReturnPressed: modalRoot.submit()

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "e.g. Figma Web"
                                    font.family: modalRoot.fontFamily
                                    font.pixelSize: 12
                                    color: Qt.rgba(modalRoot.mutedColor.r, modalRoot.mutedColor.g, modalRoot.mutedColor.b, 0.4)
                                    visible: !titleField.text && !titleField.activeFocus
                                }
                            }
                        }
                    }
                }

                // Application URL Field
                Column {
                    width: parent.width
                    spacing: 4

                    Row {
                        spacing: 4
                        Text {
                            text: "Application URL"
                            font.family: modalRoot.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                            color: modalRoot.fgColor
                        }
                        Text {
                            text: "*"
                            font.family: modalRoot.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                            color: modalRoot.urgentColor
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 36
                        radius: modalRoot.inputRadius
                        color: Qt.rgba(0, 0, 0, 0.25)
                        border.width: 1
                        border.color: urlField.activeFocus ? modalRoot.accentColor : modalRoot.borderColor

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        Behavior on border.color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        TextInput {
                            id: urlField
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: modalRoot.fontFamily
                            font.pixelSize: 12
                            color: modalRoot.fgColor
                            selectByMouse: true
                            text: modalRoot.appUrl
                            onTextChanged: modalRoot.appUrl = text
                            Keys.onReturnPressed: modalRoot.submit()

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "https://www.figma.com"
                                font.family: modalRoot.fontFamily
                                font.pixelSize: 12
                                color: Qt.rgba(modalRoot.mutedColor.r, modalRoot.mutedColor.g, modalRoot.mutedColor.b, 0.4)
                                visible: !urlField.text && !urlField.activeFocus
                            }
                        }
                    }
                }

                // Profile Mode Selector (Shared vs Isolated)
                Column {
                    width: parent.width
                    spacing: 6

                    Text {
                        text: "Chromium Profile Mode"
                        font.family: modalRoot.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: modalRoot.fgColor
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        // Shared Profile Card
                        Rectangle {
                            width: Math.round((parent.width - 8) * 0.5)
                            height: 52
                            radius: modalRoot.inputRadius
                            color: !modalRoot.isIsolated
                                   ? Qt.rgba(modalRoot.accentColor.r, modalRoot.accentColor.g, modalRoot.accentColor.b, 0.12)
                                   : modalRoot.surfaceColor
                            border.width: 1
                            border.color: !modalRoot.isIsolated ? modalRoot.accentColor : modalRoot.borderColor

                            Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                            Behavior on color { ColorAnimation { duration: Motion.durFast } }
                            Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

                            Row {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 8

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: modalRoot.themeRadius === 0 ? 0 : 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    border.width: 1
                                    border.color: !modalRoot.isIsolated ? modalRoot.accentColor : modalRoot.mutedColor
                                    color: "transparent"

                                    Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                                    Rectangle {
                                        width: 8
                                        height: 8
                                        radius: modalRoot.themeRadius === 0 ? 0 : 4
                                        anchors.centerIn: parent
                                        color: modalRoot.accentColor
                                        visible: !modalRoot.isIsolated

                                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1

                                    Text {
                                        text: "Shared Profile"
                                        font.family: modalRoot.fontFamily
                                        font.pixelSize: 11
                                        font.bold: true
                                        color: !modalRoot.isIsolated ? modalRoot.fgColor : modalRoot.mutedColor
                                    }

                                    Text {
                                        text: "Shares logins & cookies"
                                        font.family: modalRoot.fontFamily
                                        font.pixelSize: 10
                                        color: modalRoot.mutedColor
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: modalRoot.isIsolated = false
                            }
                        }

                        // Isolated Profile Card
                        Rectangle {
                            width: Math.round((parent.width - 8) * 0.5)
                            height: 52
                            radius: modalRoot.inputRadius
                            color: modalRoot.isIsolated
                                   ? Qt.rgba(modalRoot.accentColor.r, modalRoot.accentColor.g, modalRoot.accentColor.b, 0.12)
                                   : modalRoot.surfaceColor
                            border.width: 1
                            border.color: modalRoot.isIsolated ? modalRoot.accentColor : modalRoot.borderColor

                            Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                            Behavior on color { ColorAnimation { duration: Motion.durFast } }
                            Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

                            Row {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 8

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: modalRoot.themeRadius === 0 ? 0 : 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    border.width: 1
                                    border.color: modalRoot.isIsolated ? modalRoot.accentColor : modalRoot.mutedColor
                                    color: "transparent"

                                    Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                                    Rectangle {
                                        width: 8
                                        height: 8
                                        radius: modalRoot.themeRadius === 0 ? 0 : 4
                                        anchors.centerIn: parent
                                        color: modalRoot.accentColor
                                        visible: modalRoot.isIsolated

                                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1

                                    Text {
                                        text: "Isolated Profile"
                                        font.family: modalRoot.fontFamily
                                        font.pixelSize: 11
                                        font.bold: true
                                        color: modalRoot.isIsolated ? modalRoot.fgColor : modalRoot.mutedColor
                                    }

                                    Text {
                                        text: "Separate cookies & cache"
                                        font.family: modalRoot.fontFamily
                                        font.pixelSize: 10
                                        color: modalRoot.mutedColor
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: modalRoot.isIsolated = true
                            }
                        }
                    }
                }
            }

            // Error Strip
            Rectangle {
                width: parent.width
                height: modalRoot.errorMessage !== "" ? errorCol.implicitHeight + 14 : 0
                radius: modalRoot.inputRadius
                color: Qt.rgba(modalRoot.urgentColor.r, modalRoot.urgentColor.g, modalRoot.urgentColor.b, 0.15)
                border.width: 1
                border.color: modalRoot.urgentColor
                clip: true
                visible: height > 0

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on height {
                    NumberAnimation { duration: Motion.durFast }
                }

                Row {
                    id: errorCol
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰅚"
                        font.family: modalRoot.fontFamily
                        font.pixelSize: 14
                        color: modalRoot.urgentColor
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modalRoot.errorMessage
                        font.family: modalRoot.fontFamily
                        font.pixelSize: 11
                        color: modalRoot.urgentColor
                    }
                }
            }

            // Action Buttons Footer
            Item {
                width: parent.width
                height: 36

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    // Cancel Button
                    Rectangle {
                        width: cancelText.implicitWidth + 24
                        height: 34
                        radius: modalRoot.buttonRadius
                        color: cancelMouse.containsMouse ? modalRoot.surfaceColor : "transparent"
                        border.width: 1
                        border.color: modalRoot.borderColor

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        Text {
                            id: cancelText
                            anchors.centerIn: parent
                            text: "Cancel"
                            font.family: modalRoot.fontFamily
                            font.pixelSize: 12
                            color: modalRoot.fgColor
                        }

                        MouseArea {
                            id: cancelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: modalRoot.close()
                        }
                    }

                    // Submit & Install Button
                    Rectangle {
                        id: submitBtn
                        readonly property bool canSubmit: modalRoot.appName.trim().length > 0 && modalRoot.appUrl.trim().length > 0 && !modalRoot.isExecuting
                        width: submitBtnRow.implicitWidth + 24
                        height: 34
                        radius: modalRoot.buttonRadius
                        color: canSubmit
                               ? (submitMouse.containsMouse ? Qt.lighter(modalRoot.accentColor, 1.1) : modalRoot.accentColor)
                               : Qt.rgba(modalRoot.mutedColor.r, modalRoot.mutedColor.g, modalRoot.mutedColor.b, 0.25)

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        Row {
                            id: submitBtnRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                visible: modalRoot.isExecuting
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰑐"
                                font.family: modalRoot.fontFamily
                                font.pixelSize: 12
                                color: Defaults.accentText
                                rotation: modalRoot.isExecuting ? 360 : 0
                                Behavior on rotation {
                                    NumberAnimation { duration: 800; loops: Animation.Infinite }
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modalRoot.isExecuting ? "Installing..." : "Install & Register"
                                font.family: modalRoot.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                                color: submitBtn.canSubmit ? Defaults.accentText : modalRoot.mutedColor
                            }
                        }

                        MouseArea {
                            id: submitMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: submitBtn.canSubmit ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (submitBtn.canSubmit) {
                                    modalRoot.submit();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
