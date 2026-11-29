pragma Singleton

import QtQuick
import Quickshell

// The fonts and text roles. Change a family here to change it everywhere.
Singleton {
    readonly property string sans: "Geist"                       // words: titles, labels, names, messages
    readonly property string mono: "JetBrainsMono Nerd Font"     // values, keys, counts, clock, technical text
    readonly property string glyphs: "JetBrainsMono Nerd Font"   // icons; has to be a Nerd Font

    // The family for a Settings part's `face`: sans, mono or glyphs.
    function family(face: string): string {
        return face === "sans" ? sans : face === "mono" ? mono : glyphs;
    }

    readonly property int strong: Font.DemiBold   // emphasis in sans text; full bold is too heavy in Geist

    readonly property int title: 16      // page title, bold
    readonly property int heading: 13    // section title, bold
    readonly property int body: 12       // options, names, buttons, inputs
    readonly property int caption: 11    // descriptions and hints, muted
    readonly property int badge: 10      // pills, bold
    readonly property int icon: 15       // standalone icons
    readonly property int pageIcon: 24   // beside a page title, as tall as its two lines
}
