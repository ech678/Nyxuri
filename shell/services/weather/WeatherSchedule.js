.pragma library

function nextPollIntervalMs(randomValue, basePollIntervalMs, pollJitterMs) {
    const offset = Math.round((randomValue * 2 - 1) * pollJitterMs);
    return Math.max(60000, basePollIntervalMs + offset);
}

function nextRetryDelayMs(shortRetryCount, maxShortRetries, shortRetryDelayMs, maxPersistentRetryDelayMs, persistentRetryCount) {
    if (shortRetryCount < maxShortRetries)
        return shortRetryDelayMs;
    return Math.min(maxPersistentRetryDelayMs, 60000 * Math.pow(2, persistentRetryCount));
}

function retryPlan(shortRetryCount, persistentRetryCount, maxShortRetries, shortRetryDelayMs, maxPersistentRetryDelayMs) {
    const delayMs = nextRetryDelayMs(shortRetryCount, maxShortRetries, shortRetryDelayMs, maxPersistentRetryDelayMs, persistentRetryCount);
    if (shortRetryCount < maxShortRetries)
        return {
            delayMs: delayMs,
            shortRetryCount: shortRetryCount + 1,
            persistentRetryCount: persistentRetryCount
        };
    return {
        delayMs: delayMs,
        shortRetryCount: shortRetryCount,
        persistentRetryCount: persistentRetryCount + 1
    };
}
