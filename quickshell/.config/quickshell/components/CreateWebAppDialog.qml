import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "."
import "webappdialog"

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
        identityRow.focusName();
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
            identityRow.focusName();
            return;
        }

        if (!url) {
            errorMessage = "Application URL is required.";
            urlRow.focusUrl();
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
            DialogHeader {
                id: header
                page: modalRoot // qmllint disable incompatible-type
                width: parent.width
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
                IdentityFields {
                    id: identityRow
                    page: modalRoot // qmllint disable incompatible-type
                    width: parent.width
                }

                // Application URL Field
                UrlField {
                    id: urlRow
                    page: modalRoot // qmllint disable incompatible-type
                    width: parent.width
                }

                // Profile Mode Selector (Shared vs Isolated)
                ProfileModeSelector {
                    id: profileSelector
                    page: modalRoot // qmllint disable incompatible-type
                    width: parent.width
                }
            }

            // Error Strip
            ErrorStrip {
                id: errorStrip
                page: modalRoot // qmllint disable incompatible-type
                width: parent.width
            }

            // Action Buttons Footer
            DialogButtons {
                id: buttonRow
                page: modalRoot // qmllint disable incompatible-type
                width: parent.width
            }
        }
    }
}
