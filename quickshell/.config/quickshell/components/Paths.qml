pragma Singleton

import QtQuick
import Quickshell

// Where Iro's own files are: the only place in the shell that says it.
Singleton {
    readonly property string home: Quickshell.env("HOME")
    readonly property string iro: home + "/.iro"              // the repo
    readonly property string state: home + "/.config/iro"     // the user's choices
}
