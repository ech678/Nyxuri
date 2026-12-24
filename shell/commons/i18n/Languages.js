.pragma library

var SOURCE_LANGUAGE = "en_US";

var LANGUAGES = [
    { code: "en_US", label: "English" },
    { code: "zh_CN", label: "简体中文" }
];

function supportedLanguages() {
    return LANGUAGES.map(function (entry) {
        return { code: entry.code, label: entry.label };
    });
}

function translationLanguages() {
    var codes = [];
    for (var i = 0; i < LANGUAGES.length; i += 1) {
        if (LANGUAGES[i].code !== SOURCE_LANGUAGE)
            codes.push(LANGUAGES[i].code);
    }
    return codes;
}

function isTranslationLanguage(code) {
    return translationLanguages().indexOf(String(code || "")) !== -1;
}

function _candidate(value) {
    var raw = String(value || "").trim().toLowerCase().replace(/-/g, "_");
    var cut = raw.search(/[.@]/);
    return cut >= 0 ? raw.slice(0, cut) : raw;
}

function matchLanguage(value) {
    var candidate = _candidate(value);
    if (!candidate)
        return "";
    for (var i = 0; i < LANGUAGES.length; i += 1) {
        if (LANGUAGES[i].code.toLowerCase() === candidate)
            return LANGUAGES[i].code;
    }
    var prefix = candidate.split("_")[0];
    for (var j = 0; j < LANGUAGES.length; j += 1) {
        if (LANGUAGES[j].code.toLowerCase().split("_")[0] === prefix)
            return LANGUAGES[j].code;
    }
    return "";
}

function normalizeLanguage(lang) {
    return matchLanguage(lang) || SOURCE_LANGUAGE;
}

function preferredLanguage(languages) {
    if (!languages || languages.length === 0)
        return SOURCE_LANGUAGE;
    for (var i = 0; i < languages.length; i += 1) {
        var matched = matchLanguage(languages[i]);
        if (matched)
            return matched;
    }
    return SOURCE_LANGUAGE;
}
