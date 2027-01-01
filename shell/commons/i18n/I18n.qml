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

    // Batch-load base + all plugin dicts with a single revision bump (avoids
    // N+2 full-shell I18n.tr() retranslation storms during startup).
    function applyTranslationBatch(lang, baseDict, pluginDicts) {
        if (baseDict !== null && baseDict !== undefined)
            Trans.loadTranslations(lang, baseDict);
        if (Array.isArray(pluginDicts)) {
            for (let i = 0; i < pluginDicts.length; ++i) {
                if (pluginDicts[i])
                    Trans.mergeTranslations(lang, pluginDicts[i]);
            }
        }
        root.revision++;
    }

    function setLanguage(lang) {
        const normalized = root.normalizeLanguage(lang);
        if (root.language !== normalized) {
            root.language = normalized;
        } else {
            Trans.setLanguage(normalized);
        }
        if (Qt.uiLanguage !== normalized)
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
