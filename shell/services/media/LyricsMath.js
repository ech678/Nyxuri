.pragma library

// Pure O(log N) binary search for active lyric line index.
function activeLineIndex(lines, positionMs) {
    if (!lines || lines.length === 0)
        return -1;
    const pos = Number(positionMs);
    if (!isFinite(pos) || pos < Number(lines[0].timeMs))
        return -1;
    let lo = 0;
    let hi = lines.length - 1;
    let best = -1;
    while (lo <= hi) {
        const mid = (lo + hi) >> 1;
        if (Number(lines[mid].timeMs) <= pos) {
            best = mid;
            lo = mid + 1;
        } else {
            hi = mid - 1;
        }
    }
    return best;
}
