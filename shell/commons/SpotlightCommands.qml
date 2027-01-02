pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "lib/SpotlightCommands.js" as Impl

// Thin singleton facade over lib/SpotlightCommands.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    readonly property var entries: Impl.entries
    function available(entry, state) { return Impl.available(entry, state); }
    function exact(name) { return Impl.exact(name); }
    function byId(id) { return Impl.byId(id); }
    function match(query, palette, titleFor) { return Impl.match(query, palette, titleFor); }
    function resolve(name, args, state) { return Impl.resolve(name, args, state); }
    function title(entry) { return Impl.title(entry); }
}
