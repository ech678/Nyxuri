pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "lib/FileUtils.js" as Impl

// Thin singleton facade over lib/FileUtils.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    function humanReadableSize(value) { return Impl.humanReadableSize(value); }
}
