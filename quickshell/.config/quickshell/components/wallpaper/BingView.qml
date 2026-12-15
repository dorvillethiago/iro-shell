pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../settings"

// Find from Bing: Bing's picture of the day for the last two weeks. The newest big, with its
// title and credit; the days before in three columns, each with its day and title. A click
// previews one, as from Wallhaven. Asked for once per Settings, when it first shows.
Item {
    id: bingView

    required property WallpaperPage page
    readonly property var theme: page.themeData
    property var items: []
    property bool loading: false
    property bool asked: false
    property string errorMessage: ""
    readonly property var latest: items.length > 0 ? items[0] : null
    readonly property var earlier: items.slice(1)

    function load(): void {
        if (loading) return;
        loading = true;   // our own flag: Process.running turns true late
        asked = true;
        errorMessage = "";
        proc.running = true;
    }

    function answered(text): void {
        let res;
        try {
            res = JSON.parse(text);
        } catch (e) {
            errorMessage = "Bing sent something unexpected";
            return;
        }
        if (res.error) {
            errorMessage = res.error;
            return;
        }
        items = (res.items ?? []).filter(it => it && typeof it.id === "string" && bingView.page.isBing(it.id));
    }

    onVisibleChanged: if (visible && !asked) load()

    Process {
        id: proc
        command: ["python3", bingView.page.bing, "list"]
        stdout: StdioCollector { id: out }
        onExited: (code) => {
            bingView.loading = false;
            if (code !== 0) bingView.errorMessage = "Couldn't reach Bing";
            else bingView.answered(out.text);
        }
    }

    // Today and yesterday by name, the days before by date. `date` is YYYY-MM-DD.
    function dayName(date): string {
        const now = new Date();
        const key = d => d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
        if (date === key(now)) return "Today";
        if (date === key(new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1))) return "Yesterday";
        const p = String(date ?? "").split("-").map(Number);
        if (p.length !== 3 || p.some(isNaN)) return "";
        return Qt.formatDate(new Date(p[0], p[1] - 1, p[2]), "MMM d");
    }

    Flickable {
        id: list
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: list }
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        opacity: bingView.items.length > 0 ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        Column {
            id: body
            width: parent.width
            spacing: 18

            Column {
                width: parent.width
                spacing: 10
                visible: bingView.latest !== null

                OnlineCard {
                    page: bingView.page // qmllint disable incompatible-type
                    modelData: bingView.latest ?? ({})
                    width: parent.width
                    height: Math.round(width * 0.4)
                    thumbWidth: 1280
                    onPicked: (item) => bingView.page.previewRequested(item)
                }

                Column {
                    width: parent.width
                    spacing: 3
                    Label { theme: bingView.theme; role: "heading"; width: parent.width; elide: Text.ElideRight; text: bingView.latest?.title ?? "" }
                    Label {
                        theme: bingView.theme
                        role: "caption"
                        width: parent.width
                        elide: Text.ElideRight
                        text: [bingView.dayName(bingView.latest?.date), bingView.latest?.about, bingView.latest?.credit].filter(t => t).join("  ·  ")
                    }
                }
            }

            Grid {
                id: grid
                readonly property int cardWidth: Math.floor((width - columnSpacing * (columns - 1)) / columns)
                width: parent.width
                columns: 3
                columnSpacing: 10
                rowSpacing: 14

                Repeater {
                    model: ScriptModel {
                        values: bingView.earlier
                        objectProp: "id"
                    }

                    Column {
                        id: day
                        required property var modelData
                        width: grid.cardWidth
                        spacing: 6

                        OnlineCard {
                            page: bingView.page // qmllint disable incompatible-type
                            modelData: day.modelData
                            width: grid.cardWidth
                            height: Math.round(width * 9 / 16)
                            onPicked: (item) => bingView.page.previewRequested(item)
                        }

                        Row {
                            width: parent.width
                            spacing: 8
                            Label { id: dayLabel; theme: bingView.theme; role: "caption"; face: "mono"; text: bingView.dayName(day.modelData.date) }
                            Label {
                                theme: bingView.theme
                                role: "caption"
                                muted: false
                                width: parent.width - dayLabel.implicitWidth - 8
                                elide: Text.ElideRight
                                text: day.modelData.title ?? ""
                            }
                        }
                    }
                }
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        anchors.rightMargin: -12   // in the dialog's gutter
        view: list
        theme: bingView.theme
    }

    // While it asks: where the pictures will go, pulsing.
    Item {
        id: placeholders
        width: parent.width
        height: parent.height
        opacity: bingView.loading && bingView.items.length === 0 ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        Column {
            width: parent.width
            spacing: 18
            SequentialAnimation on opacity {   // on its own item: the fade above stays a binding
                loops: Animation.Infinite
                running: placeholders.visible && Motion.speedFactor !== 0
                NumberAnimation { from: 1; to: 0.45; duration: Motion.durSlow * 2; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.45; to: 1; duration: Motion.durSlow * 2; easing.type: Easing.InOutSine }
            }

            Rectangle {
                width: parent.width
                height: Math.round(width * 0.4)
                radius: bingView.page.cardRadius
                color: bingView.theme.surface_variant ?? Defaults.surfaceVariant
            }
            Row {
                spacing: 10
                Repeater {
                    model: 3
                    Rectangle {
                        width: grid.cardWidth
                        height: Math.round(width * 9 / 16)
                        radius: bingView.page.cardRadius
                        color: bingView.theme.surface_variant ?? Defaults.surfaceVariant
                    }
                }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 10
        visible: bingView.items.length === 0 && !bingView.loading && bingView.asked
        Label {
            theme: bingView.theme
            role: "heading"
            anchors.horizontalCenter: parent.horizontalCenter
            text: bingView.errorMessage !== "" ? "Couldn't reach Bing" : "No pictures today"
        }
        Label {
            theme: bingView.theme
            role: "caption"
            anchors.horizontalCenter: parent.horizontalCenter
            text: bingView.errorMessage !== "" ? bingView.errorMessage : "Bing sent no pictures"
        }
        SettingsButton {
            theme: bingView.theme
            anchors.horizontalCenter: parent.horizontalCenter
            icon: "󰑐"
            text: "Try again"
            onClicked: bingView.load()
        }
    }
}
