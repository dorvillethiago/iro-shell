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
    // A web app is still being added: Settings waits for it before it exits.
    readonly property bool busy: addProc.running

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

    // Form inputs. The name is made by `webapp add` from the title or the site.
    property string appUrl: ""
    property string appTitle: ""
    property string engine: "firefox"    // firefox: glass, its own logins; chromium: opaque
    property bool isIsolated: false      // chromium only

    signal appCreated(string name)

    readonly property string webappBin: Quickshell.env("HOME") + "/.local/bin/webapp"

    Process {
        id: addProc
        stdout: StdioCollector { id: addStdout }
        stderr: StdioCollector { id: addStderr }
        onExited: (code) => {
            modalRoot.isExecuting = false;
            if (code === 0) {
                const made = /^added ([a-z0-9-]+):/m.exec(addStdout.text);
                modalRoot.appCreated(made ? made[1] : "");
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
        urlField.focusInput();
    }

    function close(): void {
        isOpen = false;
        errorMessage = "";
    }

    function resetForm(): void {
        appUrl = "";
        appTitle = "";
        engine = "firefox";
        isIsolated = false;
        errorMessage = "";
    }

    function submit(): void {
        if (isExecuting) return;    // Enter again would kill the running add
        let url = appUrl.trim();

        if (!url) {
            errorMessage = "Application URL is required.";
            urlField.focusInput();
            return;
        }

        if (!url.startsWith("http://") && !url.startsWith("https://")) {
            url = "https://" + url;
        }

        let args = [webappBin, "add", url, "--engine", engine];
        if (appTitle.trim().length > 0) {
            args.push("--title", appTitle.trim());
        }
        if (engine === "chromium" && isIsolated) {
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

    Scrim {
        dim: 0.65
        onClicked: {
            if (!modalRoot.isExecuting) {
                modalRoot.close();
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
                    Label { theme: modalRoot.themeData; role: "caption"; text: "A site in its own window, listed in the launcher" }
                }
                SettingsButton { theme: modalRoot.themeData; icon: "✕"; anchors.right: parent.right; onClicked: modalRoot.close() }
            }

            Row {
                width: parent.width
                spacing: 12
                Field {
                    id: urlField
                    theme: modalRoot.themeData
                    width: (parent.width - 12) / 2
                    label: "Address"
                    face: "mono"
                    placeholder: "www.figma.com"
                    text: modalRoot.appUrl
                    onTextChanged: modalRoot.appUrl = text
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

            // Profile only matters for Chromium: it slides in under Browser, without a jump
            Item {
                id: browserBox
                readonly property bool chromium: modalRoot.engine === "chromium"
                width: parent.width
                height: browserChoice.implicitHeight + (chromium ? 16 + profileChoice.implicitHeight : 0)
                clip: true
                Behavior on height {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                ChoiceSection {
                    id: browserChoice
                    theme: modalRoot.themeData
                    width: parent.width
                    title: "Browser"
                    description: browserBox.chromium ? "A solid window; shares logins with your other Chromium web apps" : "See-through like the terminal, with its own logins"
                    choices: [{ label: "Firefox", value: "firefox" }, { label: "Chromium", value: "chromium" }]
                    current: modalRoot.engine
                    onChosen: v => modalRoot.engine = v
                }
                ChoiceSection {
                    id: profileChoice
                    theme: modalRoot.themeData
                    y: browserChoice.implicitHeight + 16
                    width: parent.width
                    opacity: browserBox.chromium ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }
                    title: "Profile"
                    description: modalRoot.isIsolated ? "Its own logins, for example a second account" : "Shares logins with your other web apps"
                    choices: [{ label: "Shared", value: false }, { label: "Isolated", value: true }]
                    current: modalRoot.isIsolated
                    onChosen: v => modalRoot.isIsolated = v
                }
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
                    enabled: !modalRoot.isExecuting && modalRoot.appUrl.trim() !== ""
                    text: modalRoot.isExecuting ? "Adding..." : "Add app"
                    onClicked: modalRoot.submit()
                }
            }
        }
    }
}
