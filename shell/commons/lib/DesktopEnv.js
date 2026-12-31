.pragma library

function sessionIncludes(rawDesktop, name) {
    const raw = String(rawDesktop || "").toLowerCase();
    if (!raw)
        return false;
    return raw.split(":").some(part => part.trim() === name);
}
