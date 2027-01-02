pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "lib/WindowCompat.js" as Impl

// Thin singleton facade over lib/WindowCompat.js so plugin views import via
// qs.commons instead of deep relative paths.
Singleton {
    id: root

    function startSystemMove(win) {
        return Impl.startSystemMove(win);
    }

    function syncTransientParent(win, parentModal) {
        return Impl.syncTransientParent(win, parentModal);
    }
}
