.pragma library

function hashText(text) {
    const str = String(text || "");
    let h = 2166136261;
    for (let i = 0; i < str.length; i++) {
        h ^= str.charCodeAt(i);
        h = (h * 16777619) >>> 0;
    }
    return h.toString(16) + "_" + str.length;
}

function validEntryId(value) {
    const id = String(value || "");
    return /^[A-Za-z0-9._-]+$/.test(id) && id.indexOf("..") < 0;
}

function bodyTruncated(rawLine) {
    const line = String(rawLine || "");
    const tab = line.indexOf("\t");
    const body = tab >= 0 ? line.slice(tab + 1) : line;
    return body.length >= 98;
}

function previewKey(text) {
    return String(text || "").replace(/\s+/g, " ").trim();
}

function normalizeColorHex(raw) {
    const s = String(raw || "").trim();
    if (/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(s))
        return s;
    const rgbMatch = s.match(/^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*[\d.]+)?\s*\)$/i);
    if (rgbMatch) {
        const r = Math.max(0, Math.min(255, parseInt(rgbMatch[1], 10))).toString(16).padStart(2, "0");
        const g = Math.max(0, Math.min(255, parseInt(rgbMatch[2], 10))).toString(16).padStart(2, "0");
        const b = Math.max(0, Math.min(255, parseInt(rgbMatch[3], 10))).toString(16).padStart(2, "0");
        return "#" + r + g + b;
    }
    return "";
}

function parseHumanBytes(str) {
    const m = String(str || "").trim().match(/^([\d.]+)\s*([KMGT]?i?B)$/i);
    if (!m)
        return 0;
    const val = parseFloat(m[1]);
    const unit = m[2].toUpperCase();
    if (unit === "KIB")
        return Math.round(val * 1024);
    if (unit === "KB")
        return Math.round(val * 1000);
    if (unit === "MIB")
        return Math.round(val * 1024 * 1024);
    if (unit === "MB")
        return Math.round(val * 1000 * 1000);
    if (unit === "GIB")
        return Math.round(val * 1024 * 1024 * 1024);
    return Math.round(val);
}

function stripBrowserMarkup(text) {
    const str = String(text || "");
    if (!str.startsWith('<meta http-equiv="content-type" content="text/html') && str.indexOf("<!--StartFragment-->") < 0)
        return str;
    return str.replace(/<!--[\s\S]*?-->/g, "").replace(/<br\s*\/?>/gi, "\n").replace(/<\/(?:p|div|li|tr|h[1-6])>/gi, "\n").replace(/<[^>]*>/g, "").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'").trim();
}

function classifyText(rawText) {
    const cleaned = stripBrowserMarkup(rawText);
    const trimmed = cleaned.trim();
    const colorHex = normalizeColorHex(trimmed);
    if (colorHex !== "") {
        return {
            textSubtype: "color",
            mimeType: "text/plain",
            colorHex: colorHex,
            preview: cleaned,
            icon: "palette"
        };
    }
    if (/^https?:\/\/\S+$/i.test(trimmed)) {
        return {
            textSubtype: "link",
            mimeType: "text/uri-list",
            colorHex: "",
            preview: trimmed,
            icon: "link"
        };
    }
    const lines = cleaned.replace(/\r\n/g, "\n").split("\n");
    const firstLine = (lines[0] || "").trim();
    if (firstLine.startsWith("file:///") || (/^\/[^\s/][^\n]*$/.test(firstLine) && firstLine.indexOf(" ") < 0)) {
        const files = [];
        for (let i = 0; i < Math.min(lines.length, 16); i++) {
            let p = lines[i].trim();
            if (p.startsWith("file://"))
                p = p.slice(7);
            if (p.startsWith("/")) {
                const name = p.split("/").filter(Boolean).pop() || p;
                files.push({
                    name: name,
                    path: p,
                    directory: false,
                    mimeType: "application/octet-stream"
                });
            }
        }
        if (files.length > 0) {
            return {
                payloadKind: files.length > 1 ? "file-list" : "file",
                textSubtype: "file",
                mimeType: "text/uri-list",
                colorHex: "",
                files: files,
                fileCount: files.length,
                preview: files.map(f => f.name).join(", "),
                icon: "description"
            };
        }
    }
    const looksLikeCode = ((/^\s*(import |export |const |let |var |function |def |class |struct |fn |pub |SELECT |INSERT |UPDATE |WITH |#include|#!\/)/m.test(cleaned)) || (cleaned.indexOf("=>") >= 0 && cleaned.indexOf("{") >= 0) || (/^\s*[\{\[]/.test(trimmed) && /[\}\]]\s*$/.test(trimmed) && cleaned.indexOf(":") >= 0) || (lines.length >= 2 && /[;{}()]/.test(cleaned) && /^\s{2,}/m.test(cleaned)));
    if (looksLikeCode) {
        return {
            textSubtype: "code",
            mimeType: "text/plain",
            colorHex: "",
            preview: cleaned,
            icon: "code"
        };
    }
    const rawTrim = String(rawText || "").replace(/^\s+/, "");
    if (rawTrim.startsWith("<") && /^<[A-Za-z!/]/.test(rawTrim) && cleaned === rawText) {
        return {
            textSubtype: "html",
            mimeType: "text/html",
            colorHex: "",
            preview: cleaned,
            icon: "html"
        };
    }
    return {
        textSubtype: "plain",
        mimeType: "text/plain",
        colorHex: "",
        preview: cleaned,
        icon: "notes"
    };
}

function parseCliphistLine(rawLine, limitPinnedKeys, detailsById) {
    const line = String(rawLine || "");
    const tabIdx = line.indexOf("\t");
    if (tabIdx <= 0)
        return null;
    const id = line.slice(0, tabIdx).trim();
    const body = line.slice(tabIdx + 1);
    if (!id || !validEntryId(id))
        return null;

    const imgMatch = body.match(/^\[\[\s*binary data\s+([\d.]+\s*[KMGTP]?i?B)\s+(\w+)\s+(\d+)x(\d+)\s*\]\]$/i);
    if (imgMatch) {
        const sizeBytes = parseHumanBytes(imgMatch[1]);
        const rawFmt = imgMatch[2].toLowerCase();
        const ext = rawFmt === "jpeg" ? "jpg" : rawFmt;
        const mime = "image/" + (rawFmt === "jpg" ? "jpeg" : rawFmt);
        const w = parseInt(imgMatch[3], 10) || 0;
        const h = parseInt(imgMatch[4], 10) || 0;
        const existingDetail = detailsById ? detailsById[id] : null;
        return {
            id: id,
            rawLine: line,
            isPin: false,
            pinned: false,
            payloadKind: "image",
            textSubtype: "image",
            mimeType: mime,
            imageExt: ext,
            byteSize: sizeBytes,
            width: w,
            height: h,
            fileCount: 0,
            files: [],
            multiline: false,
            lineCount: 0,
            colorHex: "",
            preview: rawFmt.toUpperCase() + " " + w + "×" + h,
            searchText: mime + " " + w + "x" + h,
            previewUrl: existingDetail && existingDetail.previewUrl ? existingDetail.previewUrl : "",
            restorable: true,
            icon: "image"
        };
    }

    const binaryMatch = body.match(/^\[\[\s*binary data\s+([\d.]+\s*[KMGTP]?i?B).*\]\]$/i);
    if (binaryMatch) {
        return {
            id: id,
            rawLine: line,
            isPin: false,
            pinned: false,
            payloadKind: "binary",
            textSubtype: "binary",
            mimeType: "application/octet-stream",
            imageExt: "",
            byteSize: parseHumanBytes(binaryMatch[1]),
            width: 0,
            height: 0,
            fileCount: 0,
            files: [],
            multiline: false,
            lineCount: 0,
            colorHex: "",
            preview: body,
            searchText: body,
            previewUrl: "",
            restorable: true,
            icon: "data_object"
        };
    }

    const classified = classifyText(body);
    const previewStr = String(classified.preview || body);
    const key = previewKey(previewStr);
    const truncated = bodyTruncated(line);
    let matchedPinId = "";
    for (let i = 0; i < limitPinnedKeys.length; i++) {
        const pk = limitPinnedKeys[i];
        if (truncated ? pk.key.startsWith(key) : pk.key === key) {
            matchedPinId = pk.id;
            break;
        }
    }
    const lines = previewStr.replace(/\r\n/g, "\n").split("\n");
    return {
        id: id,
        rawLine: line,
        isPin: false,
        pinned: matchedPinId !== "",
        pinId: matchedPinId,
        payloadKind: classified.payloadKind || "text",
        textSubtype: classified.textSubtype || "plain",
        mimeType: classified.mimeType || "text/plain",
        imageExt: "",
        byteSize: previewStr.length,
        width: 0,
        height: 0,
        fileCount: classified.fileCount || 0,
        files: classified.files || [],
        multiline: lines.length > 1,
        lineCount: lines.length,
        colorHex: classified.colorHex || "",
        preview: previewStr,
        searchText: previewStr,
        previewUrl: "",
        restorable: true,
        icon: classified.icon || "notes"
    };
}

function buildPinEntry(pinObj) {
    const text = String(pinObj?.text || "");
    const classified = classifyText(text);
    const lines = text.replace(/\r\n/g, "\n").split("\n");
    return {
        id: String(pinObj.id),
        rawLine: "",
        isPin: true,
        pinned: true,
        pinId: String(pinObj.id),
        pinnedAt: Number(pinObj.pinnedAt || 0),
        payloadKind: classified.payloadKind || "text",
        textSubtype: classified.textSubtype || "plain",
        mimeType: classified.mimeType || "text/plain",
        imageExt: "",
        byteSize: text.length,
        width: 0,
        height: 0,
        fileCount: classified.fileCount || 0,
        files: classified.files || [],
        multiline: lines.length > 1,
        lineCount: lines.length,
        colorHex: classified.colorHex || "",
        preview: text.slice(0, 400),
        searchText: text,
        characterCount: text.length,
        textLineCount: lines.length,
        previewUrl: "",
        restorable: true,
        icon: classified.icon || "keep"
    };
}

function entryCategory(entry) {
    if (!entry)
        return "text";
    if (entry.payloadKind === "image")
        return "image";
    if (entry.colorHex && String(entry.colorHex) !== "")
        return "color";
    if (entry.textSubtype === "link")
        return "link";
    if (entry.textSubtype === "code")
        return "code";
    if (entry.payloadKind === "file" || entry.payloadKind === "file-list")
        return "file";
    return "text";
}
