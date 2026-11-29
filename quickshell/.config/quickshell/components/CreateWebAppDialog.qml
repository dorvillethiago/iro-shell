import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "settings"
import "webappdialog"

// Modal Dialog to Create / Register New Web Applications
Item {
    id: modalRoot

    property var themeData: ({})
    property string fontFamily: ""

    readonly property color cardColor: themeData.surface ?? Defaults.surface
    readonly property color borderColor: themeData.border ?? Defaults.border
    readonly property color urgentColor: themeData.urgent ?? Defaults.urgent

    // -------------------------------------------------------------
    // Dynamic Theme Geometry & Radius Tokens
    // -------------------------------------------------------------
    readonly property int themeRadius: modalRoot.themeData.border_radius ?? 16
    readonly property int containerRadius: modalRoot.themeData.container_radius ?? (themeRadius === 0 ? 0 : 16)
    readonly property int inputRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.45))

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
                // command-line advice doesn't help in a window
                err = err.replace(/^webapp: /, "").replace(/; use --force.*| \(retry with.*\)/, "");
                modalRoot.errorMessage = err.length > 0 ? err : ("Failed with exit code " + code);
            }
        }
    }

    function open(): void {
        resetForm();
        isOpen = true;
        nameField.focusInput();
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
            nameField.focusInput();
            return;
        }

        if (!url) {
            errorMessage = "Application URL is required.";
            urlField.focusInput();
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

            Item {
                width: parent.width
                height: heading.implicitHeight

                Column {
                    id: heading
                    spacing: 3
                    Label { theme: modalRoot.themeData; role: "title"; text: "Add web app" }
                    Label { theme: modalRoot.themeData; role: "caption"; text: "Standalone Chromium window managed by Iro Shell" }
                }
                SettingsButton { theme: modalRoot.themeData; icon: "✕"; anchors.right: parent.right; onClicked: modalRoot.close() }
            }

            Row {
                width: parent.width
                spacing: 12
                Field {
                    id: nameField
                    theme: modalRoot.themeData
                    width: (parent.width - 12) / 2
                    label: "Identifier"
                    placeholder: "figma"
                    text: modalRoot.appName
                    onTextChanged: modalRoot.appName = text
                    onSubmitted: modalRoot.submit()
                }
                Field {
                    theme: modalRoot.themeData
                    width: (parent.width - 12) / 2
                    label: "Name (optional)"
                    placeholder: "Figma"
                    text: modalRoot.appTitle
                    onTextChanged: modalRoot.appTitle = text
                    onSubmitted: modalRoot.submit()
                }
            }

            Field {
                id: urlField
                theme: modalRoot.themeData
                width: parent.width
                label: "Address"
                placeholder: "www.figma.com"
                text: modalRoot.appUrl
                onTextChanged: modalRoot.appUrl = text
                onSubmitted: modalRoot.submit()
            }

            ChoiceSection {
                theme: modalRoot.themeData
                title: "Profile"
                description: modalRoot.isIsolated ? "Its own logins, for example a second account" : "Shares logins with your other web apps"
                choices: [{ label: "Shared", value: false }, { label: "Isolated", value: true }]
                current: modalRoot.isIsolated
                onChosen: v => modalRoot.isIsolated = v
            }

            // Error Strip
            ErrorStrip {
                id: errorStrip
                page: modalRoot // qmllint disable incompatible-type
                width: parent.width
            }

            Row {
                anchors.right: parent.right
                spacing: 8
                SettingsButton { theme: modalRoot.themeData; height: 32; text: "Cancel"; onClicked: modalRoot.close() }
                SettingsButton {
                    theme: modalRoot.themeData
                    height: 32
                    kind: "primary"
                    enabled: !modalRoot.isExecuting && modalRoot.appName.trim() !== "" && modalRoot.appUrl.trim() !== ""
                    text: modalRoot.isExecuting ? "Adding..." : "Add app"
                    onClicked: modalRoot.submit()
                }
            }
        }
    }
}
