.pragma library

const ERROR_MESSAGES = {
    cliphist_watcher_inactive: "The cliphist watcher is not running; enable the service and copy content again",
    cliphist_unavailable: "cliphist is missing; clipboard history cannot be read",
    cliphist_list_failed: "Unable to read clipboard history",
    cliphist_store_failed: "Unable to store clipboard entry",
    cliphist_delete_failed: "Unable to delete clipboard entry",
    cliphist_clear_failed: "Unable to clear clipboard history",
    wl_copy_unavailable: "wl-copy is missing; clipboard contents cannot be restored",
    clipboard_dependency_unavailable: "cliphist or wl-copy is missing; clipboard history is unavailable",
    cliphist_decode_failed: "Unable to decode this entry from cliphist",
    clipboard_inspect_failed: "Unable to inspect this clipboard entry",
    clipboard_preview_failed: "Unable to generate a clipboard preview",
    clipboard_payload_too_large: "This clipboard content exceeds the safe size limit",
    clipboard_image_decode_failed: "Image data is damaged or too large",
    clipboard_file_missing: "The file in the clipboard no longer exists",
    clipboard_mime_unsupported: "This clipboard format cannot be restored reliably",
    wl_copy_failed: "wl-copy failed to write the system clipboard",
    invalid_clipboard_response: "The clipboard service returned invalid data",
    clipboard_capability_missing: "The current key does not provide the required clipboard capability",
    clipboard_config_read_failed: "Unable to read clipboard settings",
    clipboard_config_write_failed: "Unable to save clipboard settings",
    invalid_clipboard_limit: "History limit must be from 50 to 500 in steps of 50",
    clipboard_action_busy: "A clipboard operation is already running",
    clipboard_paste_unavailable: "Wayland virtual keyboard paste is unavailable",
    clipboard_paste_failed: "Unable to inject paste keystroke into target window"
};

const TERMINALS = ["kitty", "alacritty", "foot", "footclient", "wezterm", "org.wezfurlong.wezterm", "ghostty", "com.mitchellh.ghostty", "konsole", "org.kde.konsole", "gnome-terminal", "org.gnome.terminal", "org.gnome.console", "kgx", "tilix", "terminator", "urxvt", "st", "st-256color", "rio", "tabby", "warp", "dev.warp.warp", "hyper", "zutty", "sakura", "lxterminal", "xfce4-terminal", "mate-terminal", "com.raggesilver.blackbox", "termite"];

function normalizeError(value, fallbackCode, fallbackMessage, translate) {
    const code = value && typeof value === "object" ? String(value.code || fallbackCode) : fallbackCode;
    const localized = {};
    for (const key in ERROR_MESSAGES)
        localized[key] = translate(ERROR_MESSAGES[key]);
    return {
        code: code,
        message: localized[code] || (value && typeof value === "object" ? String(value.message || fallbackMessage) : fallbackMessage)
    };
}

function validHistoryLimit(value) {
    const num = Number(value);
    return Number.isInteger(num) && num >= 50 && num <= 500 && num % 50 === 0;
}

function decodeState(text) {
    try {
        const parsed = JSON.parse(text && text.trim().length > 0 ? text : "{}");
        const maxVal = Number(parsed.maxItems);
        const limit = Number.isInteger(maxVal) && maxVal >= 50 && maxVal % 50 === 0 ? Math.min(500, maxVal) : null;
        const pins = Array.isArray(parsed.pins) ? parsed.pins.filter(p => p && typeof p.text === "string" && p.text.length > 0) : [];
        return {
            valid: true,
            limit: limit,
            pins: pins
        };
    } catch (error) {
        return {
            valid: false,
            limit: null,
            pins: []
        };
    }
}

function encodeState(maxItems, pins) {
    return JSON.stringify({
        maxItems: maxItems,
        pins: pins
    }, null, 2);
}

function listLines(stdoutText, historyLimit) {
    const rawLines = String(stdoutText || "").split("\n");
    const maxRows = Math.max(50, Math.min(500, Number(historyLimit) || 50));
    const lines = [];
    for (let i = 0; i < rawLines.length && lines.length < maxRows; i++) {
        const line = rawLines[i];
        if (!line || line.indexOf("\t") < 0)
            continue;
        lines.push(line);
    }
    return lines;
}

function pinKeyEntries(pins, previewKey) {
    return (Array.isArray(pins) ? pins : []).map(p => ({
        id: String(p.id),
        key: previewKey(p.text)
    }));
}

function matchPinId(truncated, key, pinKeys) {
    for (let i = 0; i < pinKeys.length; i++) {
        const pk = pinKeys[i];
        if (truncated ? pk.key.startsWith(key) : pk.key === key)
            return pk.id;
    }
    return "";
}

function recomputePinFlags(entries, pins, previewKey, bodyTruncated) {
    const pinKeys = pinKeyEntries(pins, previewKey);
    return (Array.isArray(entries) ? entries : []).map(entry => {
        if (entry.payloadKind === "image" || entry.payloadKind === "binary")
            return entry;
        const key = previewKey(entry.preview);
        const truncated = bodyTruncated(entry.rawLine);
        const matchedPinId = matchPinId(truncated, key, pinKeys);
        if (entry.pinned === (matchedPinId !== "") && entry.pinId === matchedPinId)
            return entry;
        return Object.assign({}, entry, {
            pinned: matchedPinId !== "",
            pinId: matchedPinId
        });
    });
}

function pasteShortcut(mode, appId) {
    const selected = String(mode || "auto");
    if (selected === "ctrl_v" || selected === "ctrl_shift_v" || selected === "shift_insert")
        return selected;
    const app = String(appId || "").toLowerCase();
    for (let i = 0; i < TERMINALS.length; i++) {
        if (app === TERMINALS[i] || app.endsWith("." + TERMINALS[i]))
            return "ctrl_shift_v";
    }
    return "ctrl_v";
}
