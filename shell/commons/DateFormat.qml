pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "lib/DateFormat.js" as Impl

// Thin singleton facade over lib/DateFormat.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    function isChinese(language) { return Impl.isChinese(language); }
    function isTraditionalChinese(language) { return Impl.isTraditionalChinese(language); }
    function shortWeekdays(language) { return Impl.shortWeekdays(language); }
    function compactDate(date, language, locale, fallbackPattern) { return Impl.compactDate(date, language, locale, fallbackPattern); }
    function calendarWeekdays(language) { return Impl.calendarWeekdays(language); }
    function monthTitle(date, language, locale) { return Impl.monthTitle(date, language, locale); }
}
