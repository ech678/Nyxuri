.pragma library

function horizontalWanted(layoutState) {
    return JSON.parse(layoutState).filter(entry => entry.enabled && entry.position !== "left" && entry.position !== "right").length;
}

function screenSnapshots(screens) {
    return (screens || []).map(screen => ({
        name: String(screen?.name ?? ""),
        width: Math.round(Number(screen?.width ?? 0)),
        height: Math.round(Number(screen?.height ?? 0))
    }));
}

function screenSummary(snapshots) {
    return snapshots.map(screen => (screen.name || "<empty>") + ":" + screen.width + "x" + screen.height).join(", ");
}

function countReadyHorizontalHosts(repeater) {
    let ready = 0;
    for (let index = 0; index < repeater.count; index += 1) {
        const delegate = repeater.itemAt(index);
        if (delegate && delegate.hostReady && !delegate.entryVertical)
            ready += 1;
    }
    return ready;
}

function hostStatusReport(repeater) {
    const out = [];
    for (let index = 0; index < repeater.count; index += 1) {
        const delegate = repeater.itemAt(index);
        if (!delegate)
            continue;
        out.push(delegate.statusSnapshot());
    }
    return out;
}

function probeHostReport(repeater) {
    const out = [];
    for (let index = 0; index < repeater.count; index += 1) {
        const delegate = repeater.itemAt(index);
        if (!delegate)
            continue;
        out.push({
            "id": delegate.modelData ? delegate.modelData.id : "",
            "enabled": delegate.modelData ? delegate.modelData.enabled === true : false,
            "position": delegate.modelData ? delegate.modelData.position : "",
            "windows": delegate.windowCount
        });
    }
    return JSON.stringify(out);
}

function probeHostWindow(repeater, id) {
    for (let index = 0; index < repeater.count; index += 1) {
        const delegate = repeater.itemAt(index);
        if (delegate && delegate.modelData && delegate.modelData.id === id)
            return delegate.probeWindow ?? null;
    }
    return null;
}
