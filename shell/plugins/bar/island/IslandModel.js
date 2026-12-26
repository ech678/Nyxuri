.pragma library

var ALWAYS_WIN_IDS = ["notification", "battery", "osd"];

function isAlwaysWin(provider, alwaysWinIds) {
    return !!(provider && alwaysWinIds.includes(provider.id));
}

function displayedProvider(activeProvider, forceIdle, isAlwaysWinActive) {
    return (forceIdle && !isAlwaysWinActive) ? null : activeProvider;
}

function activeOthers(providers, alwaysWinIds) {
    return providers.filter(p => !alwaysWinIds.includes(p.id) && p.active);
}

function autoOthers(others) {
    return others.filter(p => p.autoSwitch !== false);
}

function activeProvider(providers, alwaysWinIds, manualFocusId) {
    const forcedTop = providers.find(p => alwaysWinIds.includes(p.id) && p.active);
    if (forcedTop)
        return forcedTop;
    if (manualFocusId !== "") {
        const forced = activeOthers(providers, alwaysWinIds).find(p => p.id === manualFocusId);
        if (forced)
            return forced;
    }
    return autoOthers(activeOthers(providers, alwaysWinIds))[0] ?? null;
}

function badgeProviders(mode, raw, wanted) {
    return mode === wanted ? raw : [];
}

function detachedBadgeExtent(vertical, count, spacing, size) {
    return (!vertical && count > 0) ? count * (spacing + size) : 0;
}

function railPillLength(displayed, railCrossSize, idleRailContentLength, lyricsRailContentLength) {
    if (!displayed)
        return Math.max(railCrossSize * 2, idleRailContentLength);
    if (displayed.id === "lyrics")
        return Math.max(displayed.railLength, lyricsRailContentLength);
    return displayed.railLength ?? railCrossSize * 2;
}

function providerIcon(id, icons) {
    switch (id) {
    case "lyrics":
        return "lyrics";
    case "battery":
        return icons.battery();
    case "osd":
        return icons.osd();
    case "timer":
        return icons.timer();
    case "recording":
        return icons.recording();
    default:
        return "circle";
    }
}

function osdValueText(kind, read) {
    switch (kind) {
    case "brightness":
        return `${Math.round(read.brightness() * 100)}`;
    case "keyboard":
        return read.keyboard();
    default:
        return `${Math.round(read.volume() * 100)}`;
    }
}

function osdIcon(kind, read) {
    switch (kind) {
    case "brightness":
        return "light_mode";
    case "keyboard":
        return read.keyboard();
    default:
        return read.muted() ? "volume_off" : "volume_up";
    }
}

function batteryStatusText(kind, translate) {
    switch (kind) {
    case "critical":
        return translate("Critical Battery");
    case "charging":
        return translate("Charging");
    default:
        return translate("Low Battery");
    }
}

function batteryIcon(kind, charging, percentage) {
    if (kind === "charging" || charging)
        return "battery_android_frame_bolt";
    if (percentage <= 0.1)
        return "battery_android_frame_alert";
    if (percentage <= 0.2)
        return "battery_android_frame_1";
    if (percentage <= 0.4)
        return "battery_android_frame_2";
    if (percentage <= 0.6)
        return "battery_android_frame_3";
    if (percentage <= 0.8)
        return "battery_android_frame_4";
    if (percentage < 1)
        return "battery_android_frame_5";
    return "battery_android_full";
}

function batteryAlertColor(kind, colors) {
    return kind === "charging" ? colors.success : colors.error;
}

function screencastText(input) {
    if (input.target.length > 0)
        return input.target;
    if (input.kind === "follow_window")
        return input.translate("Focused window");
    if (input.kind === "follow_output")
        return input.translate("Focused output");
    return input.translate("Screen sharing");
}

function recordingElapsedText(read) {
    if (read.videoActive)
        return read.videoElapsed();
    if (read.audioActive)
        return read.audioElapsed();
    const screencast = read.screencast();
    if (screencast.length > 0)
        return screencast;
    return "00:00";
}

function recordingControlIcon(read) {
    if (read.videoActive)
        return read.videoType() === "gif" ? "gif_box" : "videocam";
    if (read.audioActive)
        return read.audioTarget() === "system" ? "speaker" : "mic";
    if (read.screencastActive())
        return "screen_share";
    return "fiber_manual_record";
}
