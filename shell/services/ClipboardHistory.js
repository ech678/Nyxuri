.pragma library

.import "ClipboardParser.js" as ClipboardParser

function pruneDetails(detailsById, activeEntries) {
    const activeIds = {};
    const source = Array.isArray(activeEntries) ? activeEntries : [];
    for (let i = 0; i < source.length; i++) {
        const id = String(source[i].id || "");
        if (id !== "")
            activeIds[id] = true;
    }
    const current = detailsById || {};
    const next = {};
    let changed = false;
    for (const id in current) {
        if (activeIds[id])
            next[id] = current[id];
        else
            changed = true;
    }
    return {
        changed: changed,
        details: next
    };
}

function nextInspect(queue, priorityId, findEntry) {
    const nextQueue = (Array.isArray(queue) ? queue : []).slice();
    const id = String(priorityId || "") || (nextQueue.length > 0 ? String(nextQueue.shift()) : "");
    const remaining = nextQueue.filter(item => item !== id);
    return {
        id: id,
        queue: remaining,
        entry: id === "" ? null : findEntry(id)
    };
}

function inspectResult(input) {
    const id = String(input.id || "");
    const entry = input.entry;
    const cachePath = String(input.cachePath || "");
    if (input.exitCode !== 0 || !entry || input.discard)
        return { ok: false };
    if (entry.payloadKind === "image" && cachePath !== "") {
        const nextDetails = Object.assign({}, input.detailsById || {});
        nextDetails[id] = Object.assign({}, entry, {
            previewUrl: input.fileUrl
        });
        // Update matching entry's previewUrl in place for instant thumbnail binding
        const nextEntries = (input.entries || []).slice();
        for (let i = 0; i < nextEntries.length; i++) {
            if (String(nextEntries[i].id) === id) {
                nextEntries[i] = Object.assign({}, nextEntries[i], {
                    previewUrl: input.fileUrl
                });
                break;
            }
        }
        return {
            ok: true,
            kind: "image",
            detailsById: nextDetails,
            entries: nextEntries
        };
    }
    const fullText = ClipboardParser.stripBrowserMarkup(String(input.stdoutText || "")).slice(0, 65536);
    const classified = ClipboardParser.classifyText(fullText);
    const lines = fullText.replace(/\r\n/g, "\n").split("\n");
    const words = fullText.trim() === "" ? 0 : fullText.trim().split(/\s+/).length;
    const nextDetails = Object.assign({}, input.detailsById || {});
    nextDetails[id] = Object.assign({}, entry, classified, {
        preview: fullText.slice(0, 400),
        searchText: fullText,
        characterCount: fullText.length,
        wordCount: words,
        textLineCount: lines.length,
        byteSize: fullText.length
    });
    return {
        ok: true,
        kind: "text",
        detailsById: nextDetails
    };
}

function addPin(pins, decodedText, hashText) {
    const list = Array.isArray(pins) ? pins : [];
    const pinId = "pin:" + hashText(decodedText);
    const exists = list.some(p => String(p.id) === pinId || p.text === decodedText);
    if (exists)
        return { changed: false, pins: list };
    return {
        changed: true,
        pins: [{
                id: pinId,
                text: decodedText,
                pinnedAt: Date.now()
            }].concat(list)
    };
}

function findEntry(entries, pins, id, buildPinEntry) {
    const target = String(id || "");
    if (!target)
        return null;
    if (target.startsWith("pin:")) {
        const pinObj = (pins || []).find(p => String(p.id) === target);
        return pinObj ? buildPinEntry(pinObj) : null;
    }
    return (entries || []).find(e => String(e.id || "") === target) || null;
}

function detailEntry(entries, pins, detailsById, id, buildPinEntry) {
    const target = String(id || "");
    if (!target)
        return null;
    if (target.startsWith("pin:"))
        return findEntry(entries, pins, target, buildPinEntry);
    return detailsById[target] || null;
}

function togglePinPlan(entries, pins, id, buildPinEntry) {
    const target = String(id || "");
    if (!target)
        return null;
    if (target.startsWith("pin:"))
        return { action: "unpin", id: target };
    const entry = findEntry(entries, pins, target, buildPinEntry);
    if (!entry || entry.payloadKind === "image" || entry.payloadKind === "binary")
        return null;
    if (entry.pinned && entry.pinId)
        return { action: "unpin", id: entry.pinId };
    return { action: "pin", id: target };
}

function canPinEntry(entries, pins, id, buildPinEntry) {
    const target = String(id || "");
    if (!target || target.startsWith("pin:"))
        return false;
    const entry = findEntry(entries, pins, target, buildPinEntry);
    return !!entry && entry.payloadKind !== "image" && entry.payloadKind !== "binary";
}
