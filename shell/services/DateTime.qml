// Fork & Trim: iNiR services/DateTime.qml
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Trimmed for Nyxuri: the upstream singleton read `Config.options.time.*`
// (a key tree this tree does not carry) and used `Translation.locale` (the
// Nyxuri Translation singleton exposes no locale). Time formatting now comes
// from UiPreferences, which owns the 12/24-hour switch and already formats
// bar clocks; dates fall back to the shell locale.

pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.commons
import qs.services

/**
 * Date and time strings for the bar clock, island idle face and clock popup.
 */
Singleton {
    id: root

    SystemClock {
        id: clock

        precision: GlobalStates.screenLocked ? SystemClock.Seconds : SystemClock.Minutes
        onDateChanged: root.refreshNow()
    }

    property double now: Date.now()
    readonly property date currentDate: clock.date
    readonly property string day: Qt.formatDateTime(clock.date, "d")
    readonly property string month: Qt.formatDateTime(clock.date, "MMM")
    readonly property string hours: Qt.formatDateTime(clock.date, "hh")
    readonly property string minutes: Qt.formatDateTime(clock.date, "mm")
    readonly property string time: UiPreferences.shortTime(clock.date)
    // Like time, but keeps :ss when the shell is locked — bar clocks stay
    // minute-precision in normal use.
    readonly property string timeDisplay: GlobalStates.screenLocked ? Qt.formatDateTime(clock.date, UiPreferences.useTwelveHourClock ? "hh:mm:ss AP" : "HH:mm:ss") : root.time
    readonly property string shortDate: Qt.formatDateTime(clock.date, "dd/MM")
    // The long-form date pattern became the clock entry's `dateFormat`
    // axis (D4b): ClockWidget formats per instance, so there is no global
    // long form anymore.
    readonly property string collapsedCalendarFormat: Qt.formatDateTime(clock.date, "dd MMMM yyyy")

    function refreshNow() {
        root.now = Date.now();
    }
}
