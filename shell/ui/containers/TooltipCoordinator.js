.pragma library

// Global coordinator for Material Design 3 PlainTooltip arbitration.
// Guarantees at most one active tooltip across all surfaces via O(1) direct
// preemption callbacks, applies the 500ms cold hover delay, and shortens
// delay during warm handoff between neighbors (300ms window -> 120ms).

const DEFAULT_SHOW_DELAY_MS = 500;
const WARM_SHOW_DELAY_MS = 120;
const WARM_WINDOW_MS = 300;

let activeToken = 0;
let activeCloseFn = null;
let nextToken = 1;
let lastClosedMs = 0;

function allocateToken() {
    const token = nextToken;
    nextToken = token + 1;
    return token;
}

function currentActiveToken() {
    return activeToken;
}

function effectiveDelay(customDelay) {
    if (customDelay !== undefined && customDelay >= 0)
        return customDelay;
    if (activeToken !== 0)
        return WARM_SHOW_DELAY_MS;
    if (lastClosedMs > 0 && (Date.now() - lastClosedMs) <= WARM_WINDOW_MS)
        return WARM_SHOW_DELAY_MS;
    return DEFAULT_SHOW_DELAY_MS;
}

function claim(token, closeFn) {
    if (!(token > 0))
        return;
    const prevToken = activeToken;
    const prevClose = activeCloseFn;
    activeToken = token;
    activeCloseFn = typeof closeFn === "function" ? closeFn : null;
    if (prevToken !== 0 && prevToken !== token && prevClose)
        prevClose();
}

function release(token, recordWarm) {
    if (activeToken !== token)
        return;
    activeToken = 0;
    activeCloseFn = null;
    if (recordWarm !== false)
        lastClosedMs = Date.now();
}

function reset() {
    activeToken = 0;
    activeCloseFn = null;
    lastClosedMs = 0;
}
