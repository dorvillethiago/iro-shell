pragma Singleton

import QtQuick
import Quickshell

// The fonts and text roles. Change a family here to change it everywhere.
Singleton {
    readonly property string sans: "JetBrainsMono Nerd Font"     // words: titles, labels, names, messages
    readonly property string settingsSans: "Geist"               // words in Settings, until the rest of the shell follows
    readonly property string mono: "JetBrainsMono Nerd Font"     // values, keys, counts, clock, technical text
    readonly property string glyphs: "JetBrainsMono Nerd Font"   // icons; has to be a Nerd Font

    // The family for a Settings part's `face`: sans, mono or glyphs.
    function family(face: string): string {
        return face === "sans" ? settingsSans : face === "mono" ? mono : glyphs;
    }

    readonly property int strong: Font.DemiBold   // emphasis in Settings; full bold is too heavy in Geist

    readonly property int title: 16      // page title, bold
    readonly property int heading: 13    // section title, bold
    readonly property int body: 12       // options, names, buttons, inputs
    readonly property int caption: 11    // descriptions and hints, muted
    readonly property int badge: 10      // pills, bold
    readonly property int icon: 15       // standalone icons
}
