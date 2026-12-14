import QtQuick
import Quickshell.Io
import "."
import "general"
import "settings"

// Clock, notifications, screenshots, locking and night light. Every change applies at once.
Item {
    id: page
    property var themeData: ({})
    readonly property string statusMessage: UserSettings.error || (serviceError ? "Error: " + serviceError : "")
    // swayidle and wlsunset run in the shell (SystemServices.qml), not in Settings: their
    // error is asked for there, also a moment after a change, when they may fail.
    property string serviceError: ""
    readonly property alias flickable: flick
    readonly property var minutes: [{ label: "Never", value: 0 }, { label: "5 min", value: 5 }, { label: "10 min", value: 10 }, { label: "15 min", value: 15 }, { label: "30 min", value: 30 }]

    function refresh(): void {
        footer.confirming = false;
        folder.show();
        UserSettings.load();
        askServices();
    }

    function askServices(): void {
        if (!servicesProc.running)
            servicesProc.running = true;
    }

    Process {
        id: servicesProc
        command: ["qs", "ipc", "call", "services", "error"]
        stdout: StdioCollector {
            id: servicesOut
        }
        onExited: code => page.serviceError = code === 0 ? servicesOut.text.trim() : ""
    }

    Timer {
        interval: 2000
        repeat: true
        running: page.visible
        onTriggered: page.askServices()
    }

    Flickable {
        id: flick
        anchors.top: parent.top
        anchors.bottom: footer.top
        anchors.left: parent.left
        anchors.right: parent.right
        contentWidth: width
        contentHeight: sections.implicitHeight
        bottomMargin: 20   // so the last row doesn't end on the footer's line
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        visible: UserSettings.ready
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: flick }

        Column {
            id: sections
            width: parent.width - 12
            spacing: 24

            ChoiceSection {
                theme: page.themeData
                title: "Lock the screen after"
                description: "Also before the computer sleeps. Not while an app, such as a video, keeps the screen on"
                choices: page.minutes
                current: UserSettings.values.lock_minutes
                onChosen: v => UserSettings.set("lock_minutes", v)
            }
            ChoiceSection {
                theme: page.themeData
                title: "Turn the screen off after"
                choices: page.minutes
                current: UserSettings.values.screen_off_minutes
                onChosen: v => UserSettings.set("screen_off_minutes", v)
            }
            NightSection {
                theme: page.themeData
            }
            ChoiceSection {
                theme: page.themeData
                title: "Clock"
                choices: [{ label: "24-hour", value: true }, { label: "12-hour", value: false }]
                current: UserSettings.values.clock_24h
                onChosen: v => UserSettings.set("clock_24h", v)
            }
            ChoiceSection {
                theme: page.themeData
                title: "First day of the week"
                choices: [{ label: "Monday", value: "monday" }, { label: "Sunday", value: "sunday" }]
                current: UserSettings.values.week_start
                onChosen: v => UserSettings.set("week_start", v)
            }
            SliderSection {
                theme: page.themeData
                title: "Notifications stay for"
                description: "Unless the app asks for something else. Urgent ones stay until dismissed"
                value: Math.round(shown) + " s"
                from: 2
                to: 20
                step: 1
                current: UserSettings.values.toast_seconds ?? 5
                onChosen: v => UserSettings.set("toast_seconds", v)
            }
            FolderSection {
                id: folder
                theme: page.themeData
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        view: flick
        theme: page.themeData
    }

    ResetFooter {
        id: footer
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.bottomMargin: -8
        theme: page.themeData
        changes: UserSettings.changes("general")
        busy: UserSettings.saving
        question: "Restore every general setting?"
        onRestored: UserSettings.reset("general")
    }
}
