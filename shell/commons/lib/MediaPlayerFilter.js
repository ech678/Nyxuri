.pragma library

// Pure MPRIS player filtering helpers for Bar and Dynamic Island surfaces.
// Keeps Sidebar / Lock screen media surfaces unfiltered while allowing the
// bar to hide browsers or user-specified players.

var BROWSER_EXACT_TOKENS = [
    "chromium",
    "chrome",
    "firefox",
    "zen",
    "edge",
    "msedge",
    "brave",
    "vivaldi",
    "opera",
    "floorp",
    "librewolf",
    "waterfox",
    "thorium",
    "epiphany",
    "falkon",
    "qutebrowser",
    "midori"
];

var BROWSER_SUBSTRING_TOKENS = [
    "plasma-browser-integration",
    "google-chrome",
    "microsoft-edge",
    "brave-browser",
    "zen-browser",
    "zen_browser",
    "ungoogled-chromium",
    "gnome-web",
    "mozilla firefox"
];

function stripDbusName(dbusName) {
    let s = String(dbusName || "").trim();
    if (!s)
        return "";
    s = s.replace(/^org\.mpris\.MediaPlayer2\./i, "");
    s = s.replace(/\.instance[-_a-z0-9]+$/i, "");
    return s;
}

function tokenize(text) {
    const raw = String(text || "").toLowerCase();
    if (!raw)
        return [];
    return raw.split(/[^a-z0-9]+/).filter(function (part) {
        return part.length > 0;
    });
}

function playerFields(player) {
    if (!player)
        return { identity: "", desktopEntry: "", dbusBase: "", dbusName: "" };
    const identity = String(player.identity || "").trim();
    const desktopEntry = String(player.desktopEntry || "").trim();
    const dbusName = String(player.dbusName || "").trim();
    const dbusBase = stripDbusName(dbusName);
    return {
        identity: identity,
        desktopEntry: desktopEntry,
        dbusBase: dbusBase,
        dbusName: dbusName
    };
}

function isBrowserPlayer(player) {
    if (!player)
        return false;
    const fields = playerFields(player);
    const haystacks = [fields.identity, fields.desktopEntry, fields.dbusBase];
    for (let i = 0; i < haystacks.length; i += 1) {
        const lower = haystacks[i].toLowerCase();
        if (!lower)
            continue;
        for (let j = 0; j < BROWSER_SUBSTRING_TOKENS.length; j += 1) {
            if (lower.indexOf(BROWSER_SUBSTRING_TOKENS[j]) !== -1)
                return true;
        }
        const tokens = tokenize(lower);
        for (let j = 0; j < tokens.length; j += 1) {
            if (BROWSER_EXACT_TOKENS.indexOf(tokens[j]) !== -1)
                return true;
        }
    }
    return false;
}

function matchesRule(player, rule) {
    const needle = String(rule || "").trim().toLowerCase();
    if (!player || needle.length === 0)
        return false;
    const fields = playerFields(player);
    const candidates = [fields.identity, fields.desktopEntry, fields.dbusBase, fields.dbusName];
    for (let i = 0; i < candidates.length; i += 1) {
        const hay = candidates[i].toLowerCase();
        if (hay.length > 0 && hay.indexOf(needle) !== -1)
            return true;
    }
    return false;
}

function matchesBlockedList(player, blockedList) {
    if (!player || !blockedList || blockedList.length === 0)
        return false;
    for (let i = 0; i < blockedList.length; i += 1) {
        if (matchesRule(player, blockedList[i]))
            return true;
    }
    return false;
}

function isBlocked(player, blockBrowsers, blockedList) {
    if (!player)
        return false;
    if (blockBrowsers === true && isBrowserPlayer(player))
        return true;
    return matchesBlockedList(player, blockedList);
}

function playerRuleKey(player) {
    const fields = playerFields(player);
    return fields.desktopEntry || fields.dbusBase || fields.identity;
}

function filterPlayers(players, blockBrowsers, blockedList) {
    const out = [];
    if (!players)
        return out;
    const len = players.length || 0;
    for (let i = 0; i < len; i += 1) {
        const p = players[i];
        if (p && !isBlocked(p, blockBrowsers, blockedList))
            out.push(p);
    }
    return out;
}

function selectActivePlayer(players, manualActive, blockBrowsers, blockedList) {
    const allowed = filterPlayers(players, blockBrowsers, blockedList);
    if (manualActive && allowed.indexOf(manualActive) !== -1)
        return manualActive;
    for (let i = 0; i < allowed.length; i += 1) {
        if (allowed[i].isPlaying)
            return allowed[i];
    }
    return allowed.length > 0 ? allowed[0] : null;
}
