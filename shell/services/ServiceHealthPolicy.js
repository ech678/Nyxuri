.pragma library

var DEFAULT_READY_PROPERTY = "serviceReady";
var DEFAULT_ERROR_PROPERTY = "serviceError";
var DEFAULT_TIMEOUT_MS = 5000;
var DEFAULT_RESTART = "on-error";
var MAX_RESTARTS = 3;
var MAX_RESTARTS_LIMIT = 10;
var DEFAULT_BACKOFF_MS = 0;
var BACKOFF_LIMIT_MS = 60000;

function contract(raw) {
    var value = raw && typeof raw === "object" ? raw : {};
    var restart = value.restart === "none" ? "none" : "on-error";
    var timeout = Number(value.healthTimeoutMs);
    if (!isFinite(timeout) || timeout <= 0)
        timeout = DEFAULT_TIMEOUT_MS;
    var maxRestarts = Number(value.maxRestarts);
    if (!isFinite(maxRestarts) || maxRestarts < 1)
        maxRestarts = MAX_RESTARTS;
    if (maxRestarts > MAX_RESTARTS_LIMIT)
        maxRestarts = MAX_RESTARTS_LIMIT;
    var backoffMs = Number(value.backoffMs);
    if (!isFinite(backoffMs) || backoffMs < 0)
        backoffMs = DEFAULT_BACKOFF_MS;
    if (backoffMs > BACKOFF_LIMIT_MS)
        backoffMs = BACKOFF_LIMIT_MS;
    return {
        readyProperty: typeof value.readyProperty === "string" && value.readyProperty !== ""
            ? value.readyProperty : DEFAULT_READY_PROPERTY,
        errorProperty: typeof value.errorProperty === "string" && value.errorProperty !== ""
            ? value.errorProperty : DEFAULT_ERROR_PROPERTY,
        healthTimeoutMs: timeout,
        restart: restart,
        maxRestarts: maxRestarts,
        backoffMs: backoffMs
    };
}

function verdict(state) {
    var input = state && typeof state === "object" ? state : {};
    var ready = input.ready === true;
    var errored = input.errored === true;
    var restarts = Number(input.restarts) || 0;
    var maxRestarts = Number(input.maxRestarts) > 0 ? Number(input.maxRestarts) : MAX_RESTARTS;
    var restart = input.restart === "on-error" ? "on-error" : "none";
    var elapsed = Number(input.elapsedMs) || 0;
    var timeout = Number(input.timeoutMs) > 0 ? Number(input.timeoutMs) : DEFAULT_TIMEOUT_MS;
    if (ready && !errored)
        return "ok";
    if (errored)
        return restart === "on-error" && restarts < maxRestarts ? "restart" : "trip";
    if (elapsed < timeout)
        return "wait";
    if (restart !== "on-error")
        return "none";
    return restarts < maxRestarts ? "restart" : "trip";
}

function ledgerSync(state) {
    var input = state && typeof state === "object" ? state : {};
    var enabled = input.enabled === true;
    var wasEnabled = input.wasEnabled === true;
    if (enabled !== wasEnabled)
        return {rearm: true, reason: enabled ? "enabled" : "disabled"};
    if (input.tripped === true)
        return {rearm: true, reason: "tripped"};
    if (enabled)
        return input.running === true ? {rearm: false, reason: ""} : {rearm: true, reason: "stopped"};
    if (input.running === true || input.reported === true)
        return {rearm: true, reason: "disabled"};
    return {rearm: false, reason: ""};
}
