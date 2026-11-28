import QtQuick
import ".."

// Read-only technical details of the selected monitor.
// State and actions stay in DisplayPage; this is its layout.
Rectangle {
    id: section

    required property DisplayPage page
    width: parent.width
    height: infoCol.implicitHeight + 28
    radius: section.page.cardRadius
    color: section.page.cardColor
    border.width: 1
    border.color: section.page.borderColor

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
            color: section.page.mutedColor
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
                Text { text: "Model"; font.pixelSize: 11; color: section.page.mutedColor }
                Text { text: section.page.currentDisplay ? section.page.currentDisplay.friendly_name : "—"; font.pixelSize: 13; font.bold: true; color: section.page.fgColor; elide: Text.ElideRight; width: parent.width }
            }
            Column {
                width: (infoCol.width - 16) / 2
                spacing: 2
                Text { text: "Connector"; font.pixelSize: 11; color: section.page.mutedColor }
                Text { text: section.page.currentDisplay ? section.page.currentDisplay.name : "—"; font.pixelSize: 13; font.bold: true; color: section.page.accentColor }
            }

            // Row 2: Resolution & Refresh Rate
            Column {
                width: (infoCol.width - 16) / 2
                spacing: 2
                Text { text: "Native Resolution"; font.pixelSize: 11; color: section.page.mutedColor }
                Text { text: section.page.currentDisplay ? (section.page.currentDisplay.width + " × " + section.page.currentDisplay.height) : "—"; font.pixelSize: 13; font.bold: true; color: section.page.fgColor }
            }
            Column {
                width: (infoCol.width - 16) / 2
                spacing: 2
                Text { text: "Refresh Rate"; font.pixelSize: 11; color: section.page.mutedColor }
                Text { text: section.page.currentDisplay ? (section.page.currentDisplay.refresh_rate + " Hz") : "—"; font.pixelSize: 13; font.bold: true; color: section.page.fgColor }
            }

            // Row 3: Physical Size & Layout Position
            Column {
                width: (infoCol.width - 16) / 2
                spacing: 2
                Text { text: "Physical Dimensions"; font.pixelSize: 11; color: section.page.mutedColor }
                Text {
                    text: {
                        if (!section.page.currentDisplay) return "—";
                        let pw = section.page.currentDisplay.physical_width_mm;
                        let ph = section.page.currentDisplay.physical_height_mm;
                        if (!pw || !ph) return "Standard";
                        let diagInches = Math.round(Math.sqrt(pw*pw + ph*ph) / 25.4);
                        return pw + " × " + ph + " mm (~" + diagInches + "\")";
                    }
                    font.pixelSize: 13
                    font.bold: true
                    color: section.page.fgColor
                }
            }
            Column {
                width: (infoCol.width - 16) / 2
                spacing: 2
                Text { text: "Layout Offset"; font.pixelSize: 11; color: section.page.mutedColor }
                Text {
                    text: section.page.currentDisplay ? ("x: " + section.page.activeX + ", y: " + section.page.activeY) : "—";
                    font.pixelSize: 13
                    font.bold: true
                    color: section.page.fgColor
                }
            }
        }
    }
}
