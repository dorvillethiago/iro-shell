import QtQuick
import Quickshell.Io

Item {
    id: wsRoot

    required property string screenName
    property color accentColor: root.themeData.accent ?? "#e0e0e0"
    property color urgentColor: root.themeData.urgent ?? "#e06c75"
    property color mutedColor: root.themeData.foreground_muted ?? "#777777"
    property color inactiveColor: "#383838"

    ListModel {
        id: wsModel
    }

    // Connect to Niri event-stream for dynamic workspace tracking
    Process {
        id: wsStream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                try {
                    let evt = JSON.parse(data);
                    if (evt.WorkspacesChanged) {
                        let allWs = evt.WorkspacesChanged.workspaces;
                        let myWs = allWs.filter(w => w.output === wsRoot.screenName);
                        myWs.sort((a, b) => a.idx - b.idx);

                        let match = (wsModel.count === myWs.length);
                        if (match) {
                            for (let i = 0; i < myWs.length; i++) {
                                if (wsModel.get(i).wsId !== myWs[i].id) {
                                    match = false;
                                    break;
                                }
                            }
                        }

                        if (!match) {
                            wsModel.clear();
                            for (let i = 0; i < myWs.length; i++) {
                                wsModel.append({
                                    wsId: myWs[i].id,
                                    wsIdx: myWs[i].idx,
                                    isActive: myWs[i].is_active,
                                    isUrgent: myWs[i].is_urgent || false
                                });
                            }
                        } else {
                            for (let i = 0; i < myWs.length; i++) {
                                wsModel.setProperty(i, "isActive", myWs[i].is_active);
                                wsModel.setProperty(i, "isUrgent", myWs[i].is_urgent || false);
                            }
                        }
                    } else if (evt.WorkspaceActivated) {
                        let actId = evt.WorkspaceActivated.id;
                        let isMine = false;
                        for (let i = 0; i < wsModel.count; i++) {
                            if (wsModel.get(i).wsId === actId) {
                                isMine = true;
                                break;
                            }
                        }
                        if (isMine) {
                            for (let i = 0; i < wsModel.count; i++) {
                                let active = (wsModel.get(i).wsId === actId);
                                wsModel.setProperty(i, "isActive", active);
                            }
                        }
                    } else if (evt.WorkspaceUrgencyChanged) {
                        let urgId = evt.WorkspaceUrgencyChanged.id;
                        let urgent = evt.WorkspaceUrgencyChanged.urgent;
                        for (let i = 0; i < wsModel.count; i++) {
                            if (wsModel.get(i).wsId === urgId) {
                                wsModel.setProperty(i, "isUrgent", urgent);
                                break;
                            }
                        }
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: wsSwitcher
        property string targetWs: "1"
        property string targetScreen: wsRoot.screenName
        command: ["sh", "-c", "niri msg action focus-monitor " + targetScreen + " && niri msg action focus-workspace " + targetWs]
    }

    Column {
        anchors.centerIn: parent
        spacing: 10

        Repeater {
            model: wsModel

            Item {
                required property int wsId
                required property int wsIdx
                required property bool isActive
                required property bool isUrgent

                width: 28
                height: pill.height
                anchors.horizontalCenter: parent.horizontalCenter

                Rectangle {
                    id: pill
                    width: 9
                    height: isActive ? 28 : 10
                    radius: 5
                    anchors.centerIn: parent
                    color: isUrgent ? wsRoot.urgentColor : (isActive ? wsRoot.accentColor : (wsMouseArea.containsMouse ? wsRoot.mutedColor : wsRoot.inactiveColor))

                    Behavior on height {
                        NumberAnimation {
                            duration: 220
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 180
                        }
                    }
                }

                MouseArea {
                    id: wsMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        wsSwitcher.targetWs = String(wsIdx);
                        wsSwitcher.targetScreen = wsRoot.screenName;
                        wsSwitcher.running = false;
                        wsSwitcher.running = true;
                    }
                }
            }
        }
    }
}
