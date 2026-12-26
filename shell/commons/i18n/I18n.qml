pragma Singleton

import QtQuick
import Quickshell
import "Translations.js" as Trans
import "Languages.js" as Languages

Singleton {
    id: root

    readonly property var supportedLanguages: Languages.supportedLanguages()
    property string language: Languages.SOURCE_LANGUAGE
    property int revision: 0
    property bool ready: true
    property string lastError: ""

    function normalizeLanguage(lang) {
        return Languages.normalizeLanguage(lang);
    }

    function preferredLanguage(languages) {
        return Languages.preferredLanguage(languages);
    }

    function loadTranslations(lang, dict) {
        Trans.loadTranslations(lang, dict);
        root.revision++;
    }

    function mergeTranslations(lang, dict) {
        Trans.mergeTranslations(lang, dict);
        root.revision++;
    }

    function setLanguage(lang) {
        const normalized = root.normalizeLanguage(lang);
        root.language = normalized;
        Trans.setLanguage(normalized);
        root.revision++;
        if (Qt.uiLanguage === normalized)
            Qt.uiLanguage = normalized + "_refresh";
        Qt.uiLanguage = normalized;
        return true;
    }

    function tr(text, ctxOrCount, maybeCount) {
        var _rev = root.revision;
        if (root.language === Languages.SOURCE_LANGUAGE || !text)
            return text;
        return Trans.tr(text, ctxOrCount, maybeCount);
    }

    function t(text, ctxOrCount, maybeCount) {
        return root.tr(text, ctxOrCount, maybeCount);
    }

    onLanguageChanged: {
        Trans.setLanguage(root.language);
        root.revision++;
    }
}
