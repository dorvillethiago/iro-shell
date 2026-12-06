import QtQuick
import ".."

// Tab title, status line and close button.
// State and actions stay in SettingsDialog; this is its layout.
Item {
    id: contentHeader

    required property SettingsDialog page
    height: 38

    readonly property var tab: page.tabs.find(t => t.id === page.currentTab) ?? null

    // Left: the tab's icon, its title and a line under it
    Text {
        id: tabIcon
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        horizontalAlignment: Text.AlignHCenter
        text: contentHeader.tab?.icon ?? ""
        font.family: Type.glyphs
        font.pixelSize: Type.pageIcon
        color: contentHeader.page.themeData.accent ?? Defaults.accent
        opacity: activeTabTitle.opacity   // fades with the title when the tab changes
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
    }

    Column {
        anchors.left: tabIcon.right
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            id: activeTabTitle
            text: contentHeader.tab?.name ?? ""
            font.family: Type.sans
            font.pixelSize: Type.title
            font.weight: Type.strong
            color: contentHeader.page.themeData.foreground ?? Defaults.foreground

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }

            property string trackedTab: contentHeader.page.currentTab
            onTrackedTabChanged: {
                titleFadeAnim.restart();
            }

            SequentialAnimation {
                id: titleFadeAnim
                NumberAnimation { target: activeTabTitle; property: "opacity"; from: 0.35; to: 1.0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
        }

        Text {
            id: activeTabSubtitle
            font.family: Type.sans
            font.pixelSize: Type.caption
            color: text.startsWith("Error") ? (contentHeader.page.themeData.urgent ?? Defaults.urgent)
                                            : (contentHeader.page.themeData.foreground_muted ?? Defaults.foregroundMuted)
            width: Math.min(implicitWidth, 440)
            elide: Text.ElideRight
            text: contentHeader.page.tabSubtitle

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }
    }

    // Right: Close Button ✕ (Clean Header - Actions belong in page content)
    Rectangle {
        id: closeBtn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        radius: (contentHeader.page.themeData.border_radius ?? 16) === 0 ? 0 : 14
        readonly property color hoverFill: contentHeader.page.themeData.surface_variant ?? Defaults.surfaceVariant
        color: closeMouse.containsMouse ? hoverFill : Qt.rgba(hoverFill.r, hoverFill.g, hoverFill.b, 0)   // not "transparent": black, it darkens midway

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }

        Text {
            anchors.centerIn: parent
            text: "✕"
            font.family: Type.glyphs
            font.pixelSize: Type.body
            font.bold: true
            color: closeMouse.containsMouse ? (contentHeader.page.themeData.foreground ?? Defaults.foreground) : (contentHeader.page.themeData.foreground_muted ?? Defaults.foregroundMuted)

            rotation: closeMouse.containsMouse ? 90 : 0
            Behavior on rotation {
                NumberAnimation {
                    duration: Motion.durNormal
                    easing.type: Motion.easeStandard
                }
            }
            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: contentHeader.page.close()
        }
    }
}
