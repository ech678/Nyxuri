pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons.i18n
import "../commons/i18n/Languages.js" as Languages
import "../commons/Toml.js" as Toml

Singleton {
    id: root

    readonly property var supportedLanguages: Languages.supportedLanguages()
    readonly property string language: UiPreferences.language || Languages.SOURCE_LANGUAGE
    property bool ready: true
    property string lastError: ""
    property var _baseDict: null
    property string _baseLang: ""

    readonly property string systemLanguage: Languages.normalizeLanguage(Quickshell.env("LANG") || Quickshell.env("LC_ALL") || "")

    function _parsePluginTranslations(lang) {
        const dicts = [];
        if (!Languages.isTranslationLanguage(lang))
            return dicts;
        const rawList = (PluginRegistry.pluginI18n || {})[lang];
        if (!Array.isArray(rawList) || rawList.length === 0)
            return dicts;
        for (let i = 0; i < rawList.length; i++) {
            try {
                dicts.push(Toml.parse(rawList[i]));
            } catch (e) {
                console.warn("[I18nService] Failed to parse plugin TOML translations for", lang, e);
            }
        }
        return dicts;
    }

    function _applyBaseAndPlugins(lang, parsed) {
        root._baseLang = lang;
        root._baseDict = parsed || {};
        I18n.applyTranslationBatch(lang, root._baseDict, root._parsePluginTranslations(lang));
    }

    function _replayTranslations(lang) {
        if (!Languages.isTranslationLanguage(lang))
            return;
        const base = (root._baseLang === lang && root._baseDict !== null) ? root._baseDict : null;
        I18n.applyTranslationBatch(lang, base, root._parsePluginTranslations(lang));
    }

    FileView {
        id: tomlFileView
        path: Languages.isTranslationLanguage(root.language) ? (Paths.i18nDir + "/" + root.language + ".toml") : ""

        onLoaded: {
            if (!Languages.isTranslationLanguage(root.language))
                return;
            try {
                const text = tomlFileView.text();
                if (text && text.length > 0) {
                    const parsed = Toml.parse(text);
                    root._applyBaseAndPlugins(root.language, parsed);
                }
            } catch (e) {
                root.lastError = String(e);
                console.warn("[I18nService] Failed to parse TOML translations for", root.language, e);
            }
        }
        onLoadFailed: error => {
            root.lastError = "cannot read " + tomlFileView.path + ": " + error;
            console.warn("[I18nService] " + root.lastError);
        }
    }

    function normalizeLanguage(lang) {
        return Languages.normalizeLanguage(lang);
    }

    function preferredLanguage(languages) {
        return Languages.preferredLanguage(languages);
    }

    function setLanguage(lang) {
        const normalized = root.normalizeLanguage(lang);
        if (typeof UiPreferences.setLanguage === "function")
            UiPreferences.setLanguage(normalized);
        else
            UiPreferences.language = normalized;
        I18n.setLanguage(normalized);
        return root.initialize();
    }

    function initialize() {
        const lang = root.language || Languages.SOURCE_LANGUAGE;
        // Keep locale initialization visible in startup logs so unexpected
        // re-entry is diagnosable without adding a test-only control surface.
        console.log("[I18nService] initialize language=" + lang);
        root.ready = true;
        root.lastError = "";
        I18n.setLanguage(lang);
        if (Languages.isTranslationLanguage(lang)) {
            const targetPath = Paths.i18nDir + "/" + lang + ".toml";
            if (tomlFileView.path !== targetPath) {
                tomlFileView.path = targetPath;
            } else if (tomlFileView.text().length > 0) {
                try {
                    const parsed = Toml.parse(tomlFileView.text());
                    root._applyBaseAndPlugins(lang, parsed);
                } catch (e) {
                    root.lastError = String(e);
                }
            }
        }
        if (Qt.uiLanguage !== lang)
            Qt.uiLanguage = lang;
        return true;
    }

    function tr(text, ctx, count) {
        return I18n.tr(text, ctx, count);
    }

    function t(text, ctx, count) {
        return I18n.t(text, ctx, count);
    }

    Component.onCompleted: initialize()

    Connections {
        target: UiPreferences

        function onLanguageChanged() {
            root.initialize();
        }
    }

    Connections {
        target: PluginRegistry

        function onPluginsChanged() {
            if (Languages.isTranslationLanguage(root.language))
                root._replayTranslations(root.language);
        }
    }
}
