pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "lib/MediaPlayerFilter.js" as Impl

// Thin singleton facade over lib/MediaPlayerFilter.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    readonly property var browserExactTokens: Impl.BROWSER_EXACT_TOKENS
    readonly property var browserSubstringTokens: Impl.BROWSER_SUBSTRING_TOKENS
    function stripDbusName(dbusName) { return Impl.stripDbusName(dbusName); }
    function tokenize(text) { return Impl.tokenize(text); }
    function playerFields(player) { return Impl.playerFields(player); }
    function isBrowserPlayer(player) { return Impl.isBrowserPlayer(player); }
    function matchesRule(player, rule) { return Impl.matchesRule(player, rule); }
    function matchesBlockedList(player, blockedList) { return Impl.matchesBlockedList(player, blockedList); }
    function isBlocked(player, blockBrowsers, blockedList) { return Impl.isBlocked(player, blockBrowsers, blockedList); }
    function playerRuleKey(player) { return Impl.playerRuleKey(player); }
    function filterPlayers(players, blockBrowsers, blockedList) { return Impl.filterPlayers(players, blockBrowsers, blockedList); }
    function selectActivePlayer(players, manualActive, blockBrowsers, blockedList) { return Impl.selectActivePlayer(players, manualActive, blockBrowsers, blockedList); }
}
