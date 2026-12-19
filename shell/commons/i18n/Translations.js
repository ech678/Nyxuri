.pragma library

// ==============================================================================
// Nyxuri Shell - Pure QML/JS Translation Catalog & State
// Managed dynamically at runtime from shell/commons/i18n*.toml via Toml.js
// ==============================================================================

var currentLanguage = "en_US";
var dictionaries = {};

function setLanguage(lang) {
    currentLanguage = lang || "en_US";
}

function getLanguage() {
    return currentLanguage;
}

function loadTranslations(lang, dict) {
    if (!lang) return;
    dictionaries[lang] = dict || {};
}

function mergeTranslations(lang, dict) {
    if (!lang || !dict || typeof dict !== "object") return;
    var target = dictionaries[lang];
    if (!target || typeof target !== "object") {
        target = {};
        dictionaries[lang] = target;
    }
    var keys = Object.keys(dict);
    for (var i = 0; i < keys.length; i++) {
        var key = keys[i];
        var val = dict[key];
        if (val && typeof val === "object" && !Array.isArray(val)) {
            if (!target[key] || typeof target[key] !== "object" || Array.isArray(target[key])) {
                target[key] = {};
            }
            var subKeys = Object.keys(val);
            for (var j = 0; j < subKeys.length; j++) {
                target[key][subKeys[j]] = val[subKeys[j]];
            }
        } else {
            target[key] = val;
        }
    }
}

function tr(text, ctxOrCount, maybeCount) {
    if (!text) return "";
    if (currentLanguage === "en_US") {
        if (typeof ctxOrCount === "number") {
            return String(text).replace(/%n/g, ctxOrCount);
        }
        if (typeof maybeCount === "number") {
            return String(text).replace(/%n/g, maybeCount);
        }
        return String(text);
    }

    var ctx = "";
    var count = undefined;

    if (typeof ctxOrCount === "string") {
        ctx = ctxOrCount;
        if (typeof maybeCount === "number") {
            count = maybeCount;
        }
    } else if (typeof ctxOrCount === "number") {
        count = ctxOrCount;
    }

    var dict = dictionaries[currentLanguage] || {};
    var translation = undefined;

    if (ctx && dict[ctx] && typeof dict[ctx] === "object" && dict[ctx][text] !== undefined) {
        translation = dict[ctx][text];
    } else if (dict[text] !== undefined) {
        translation = dict[text];
    }

    if (translation === undefined) {
        translation = text;
    }

    if (count !== undefined) {
        translation = String(translation).replace(/%n/g, count);
    }

    return String(translation);
}

function t(text, ctxOrCount, maybeCount) {
    return tr(text, ctxOrCount, maybeCount);
}
