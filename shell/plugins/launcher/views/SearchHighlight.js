.pragma library

function escapeHtml(text) {
    return String(text || "")
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;");
}

// Highlight matching query characters using accentColor (adapted from end4-pC SearchItem.qml).
function highlightContent(content, query, accentColor) {
    const raw = String(content || "");
    const needle = String(query || "").trim();
    if (needle.length === 0 || raw === needle)
        return escapeHtml(raw);

    const contentLower = raw.toLocaleLowerCase();
    const queryLower = needle.toLocaleLowerCase();
    const prefix = `<font color="${accentColor}"><b>`;
    const suffix = `</b></font>`;

    let result = "";
    let lastIndex = 0;
    let qIndex = 0;

    for (let i = 0; i < raw.length && qIndex < queryLower.length; i++) {
        if (contentLower[i] === queryLower[qIndex]) {
            if (i > lastIndex)
                result += escapeHtml(raw.slice(lastIndex, i));
            result += prefix + escapeHtml(raw[i]) + suffix;
            lastIndex = i + 1;
            qIndex++;
        }
    }
    if (lastIndex < raw.length)
        result += escapeHtml(raw.slice(lastIndex));
    return result;
}
