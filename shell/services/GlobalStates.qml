pragma Singleton

import Quickshell

Singleton {
    id: root

    property bool barOpen: true
    property bool screenLocked: false
    property bool superDown: false
    property bool mediaControlsOpen: false
    // Single island OSD channel (B8.4): "" | "volume" | "brightness" | "caps" | "num".
    // The island owns the producer; the bar's scroll-away hint clears it.
    property string osdKind: ""
    property bool diSessionOpen: false
    property bool barCenterOnly: false
    property int activeContextMenuCount: 0
}
