pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

SettingsSection {
    id: section
    required property DisplayPage page
    theme: page.themeData
    title: "Refresh rate"
    visible: rates.length > 0

    readonly property var rates: page.activeModes.filter(m => m.width === page.activeMode?.width && m.height === page.activeMode?.height)
    function format(hz: real): string { return Number(hz.toFixed(2)) + " Hz"; }

    Flow {
        id: flow
        width: parent.width
        spacing: 8
        Repeater {
            model: section.rates
            OptionButton {
                required property var modelData
                theme: section.page.themeData
                width: (flow.width - 24) / 4
                face: "mono"
                text: section.format(modelData.refresh_rate)
                selected: modelData.mode === section.page.activeMode?.mode
                onClicked: section.page.setDraftMode(modelData.mode)
            }
        }
    }
}
