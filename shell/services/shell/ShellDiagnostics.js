// Pure diagnostic assembly and sanitization for the shell control plane (R11).
// No Qt object bridge, no I/O: callers pass plain values and receive a plain
// object back. The payload is built by allowlist — a field that is not named
// in buildDiagnostics() cannot leak into an export. Every string is masked
// (home directory → "~"), whitespace-collapsed and length-capped, so error
// text borrowed from external backends cannot smuggle paths or credentials.

.pragma library

var diagnosticsSchemaVersion = 1;
var maxTextCharacters = 512;
var maxErrorEntries = 12;
var maxServiceEntries = 64;
var maxHostEntries = 32;

function maskHome(value, homePath) {
    var text = String(value === undefined || value === null ? "" : value);
    var home = String(homePath || "");
    if (home.length > 1)
        text = text.split(home).join("~");
    // Defense in depth: any residual absolute /home/<user> prefix is masked
    // as well, in case an error string embeds a path the caller never knew.
    return text.replace(/\/home\/[^\/\s"']+/g, "~");
}

function sanitizeText(value, homePath) {
    var text = maskHome(value, homePath).replace(/\s+/g, " ").trim();
    return text.slice(0, maxTextCharacters);
}

function sanitizePath(value, homePath) {
    return maskHome(value, homePath);
}

function _sanitizeError(error, homePath) {
    if (error === null || error === undefined)
        return "";
    var raw = typeof error === "object" ? (error.message !== undefined ? error.message : error.code)
                                        : error;
    return sanitizeText(raw, homePath);
}

var bannerScopeWindow = "window";
var bannerScopeShell = "shell";
var bannerScopePlugins = "plugins";

function _text(value) {
    return value === undefined || value === null ? "" : String(value);
}

function _label(labels, key) {
    return _text(labels && labels[key]);
}

function _formatLabel(labels, key, value) {
    return _label(labels, key).replace("%1", function () {
        return _text(value);
    });
}

function _pushError(errors, source, message) {
    var text = _text(message);
    if (text === "")
        return;
    errors.push({
        "source": _text(source),
        "message": text
    });
}

function _pushBanner(banners, scopes, tone, message, detail) {
    var text = _text(message);
    if (text === "")
        return;
    banners.push({
        "tone": _text(tone),
        "message": text,
        "detail": _text(detail),
        "scopes": scopes
    });
}

function buildIssueSet(input) {
    var source = input && typeof input === "object" ? input : {};
    var labels = source.labels && typeof source.labels === "object" ? source.labels : {};
    var compositor = source.compositor && typeof source.compositor === "object" ? source.compositor : {};
    var monitor = source.systemMonitor && typeof source.systemMonitor === "object" ? source.systemMonitor : {};
    var theme = source.theme && typeof source.theme === "object" ? source.theme : {};
    var templates = source.templates && typeof source.templates === "object" ? source.templates : {};
    var config = source.config && typeof source.config === "object" ? source.config : {};
    var notifications = source.notifications && typeof source.notifications === "object" ? source.notifications : {};
    var unitControl = source.unitControl && typeof source.unitControl === "object" ? source.unitControl : {};
    var stateProjection = source.stateProjection && typeof source.stateProjection === "object" ? source.stateProjection : {};
    var units = source.units && typeof source.units === "object" ? source.units : {};
    var plugins = source.plugins && typeof source.plugins === "object" ? source.plugins : {};
    var widgets = source.widgets && typeof source.widgets === "object" ? source.widgets : {};
    var services = source.services && typeof source.services === "object" ? source.services : {};
    var tripped = Array.isArray(units.tripped) ? units.tripped : [];
    var failed = Array.isArray(plugins.failed) ? plugins.failed : [];
    var failedWidgets = Array.isArray(widgets.failed) ? widgets.failed : [];
    var reports = Array.isArray(services.reports) ? services.reports : [];
    var diagnostics = Array.isArray(config.diagnostics) ? config.diagnostics : [];
    var renderErrors = templates.renderErrors && typeof templates.renderErrors === "object" ? templates.renderErrors : {};
    var renderKeys = Object.keys(renderErrors);
    var unhealthy = reports.filter(function (entry) {
        return entry && (entry.state === "restarting" || entry.state === "tripped");
    });
    var errors = [];
    var banners = [];

    _pushError(errors, "compositor", compositor.message);
    _pushError(errors, "system-monitor", monitor.message);
    _pushError(errors, "theme", theme.paletteError);
    _pushError(errors, "theme-generation", theme.generationError);
    _pushError(errors, "plugin-scan", plugins.scanError);
    _pushError(errors, "template-palette", templates.paletteError);
    _pushError(errors, "template-mirror", templates.mirrorError);
    _pushError(errors, "startup", services.startupFailure);
    tripped.forEach(function (entry) {
        if (!entry)
            return;
        _pushError(errors, "unit:" + _text(entry.unit), entry.reason);
    });
    failed.forEach(function (entry) {
        if (!entry)
            return;
        _pushError(errors, "plugin:" + _text(entry.id), entry.error);
    });
    failedWidgets.forEach(function (entry) {
        if (!entry)
            return;
        _pushError(errors, "widget:" + _text(entry.id), entry.message);
    });
    unhealthy.forEach(function (entry) {
        _pushError(errors, "service:" + _text(entry.id), _text(entry.state) + (entry.lastVerdict ? " (" + _text(entry.lastVerdict) + ")" : ""));
    });
    renderKeys.forEach(function (id) {
        _pushError(errors, "template:" + id, _text(renderErrors[id] || ""));
    });
    if (config.degraded === true)
        _pushError(errors, "config", config.lastError);
    diagnostics.forEach(function (entry) {
        if (!entry)
            return;
        _pushError(errors, "config:" + _text(entry.source || entry.path || "diagnostic"), _text(entry.message) + (entry.path && !entry.source ? " (" + _text(entry.path) + ")" : ""));
    });
    if (config.writeFailed === true)
        _pushError(errors, "config-write", config.writeError);

    if (compositor.loadFailed === true)
        _pushBanner(banners, [bannerScopeShell], "error", compositor.message, "");
    if (_text(unitControl.lastError) !== "")
        _pushBanner(banners, [bannerScopeShell, bannerScopePlugins], "error", unitControl.lastError, "");
    if (stateProjection.degraded === true)
        _pushBanner(banners, [bannerScopeShell, bannerScopePlugins], "error", _label(labels, "ledgerRead"), "");
    if (monitor.error === true && _text(monitor.details) !== "")
        _pushBanner(banners, [bannerScopeShell], "error", monitor.details, "");
    if (unhealthy.length > 0)
        _pushBanner(banners, [bannerScopeShell], unhealthy.some(function (entry) {
            return entry.state === "tripped";
        }) ? "error" : "warning", _label(labels, "unhealthy") + ": " + unhealthy.map(function (entry) {
            return _text(entry.id) + " (" + _text(entry.state) + " · " + _text(entry.restarts) + "/" + _text(entry.maxRestarts) + ")";
        }).join(", "), "");
    if (_text(theme.paletteError) !== "")
        _pushBanner(banners, [bannerScopeShell], "error", _label(labels, "paletteRead") + ": " + _text(theme.paletteError), "");
    if (_text(theme.generationError) !== "")
        _pushBanner(banners, [bannerScopeShell], "error", _label(labels, "colorExtraction") + ": " + _text(theme.generationError), "");
    if (_text(templates.paletteError) !== "" || _text(templates.mirrorError) !== "")
        _pushBanner(banners, [bannerScopeShell], "error", _text(templates.paletteError) !== ""
            ? _label(labels, "paletteRead") + ": " + _text(templates.paletteError)
            : _label(labels, "templateMirror") + ": " + _text(templates.mirrorError), "");
    if (renderKeys.length > 0)
        _pushBanner(banners, [bannerScopeShell], "warning", _label(labels, "templateRender") + ": " + renderKeys.map(function (id) {
            return id + ": " + _text(renderErrors[id] || "");
        }).join("; "), "");
    if (config.degraded === true)
        _pushBanner(banners, [bannerScopeWindow], "error", _label(labels, "configRead"), config.lastError);
    else if (diagnostics.length > 0) {
        var firstDiagnostic = diagnostics[0] || {};
        var suffix = diagnostics.length > 1 ? " (+" + (diagnostics.length - 1) + ")" : "";
        var detail = (firstDiagnostic.source ? _text(firstDiagnostic.source) + ": " : "") + (firstDiagnostic.path ? _text(firstDiagnostic.path) + " — " : "") + _text(firstDiagnostic.message) + suffix;
        _pushBanner(banners, [bannerScopeWindow], "warning", _label(labels, "configInvalid"), detail);
    }
    if (config.writeFailed === true)
        _pushBanner(banners, [bannerScopeWindow], "error", _label(labels, "configWrite"), config.writeError);
    if (notifications.historyDegraded === true)
        _pushBanner(banners, [bannerScopeWindow], "error", _label(labels, "notificationRead"), "");
    if (notifications.historySaveFailed === true)
        _pushBanner(banners, [bannerScopeWindow], "error", _label(labels, "notificationWrite"), "");
    if (tripped.length > 0)
        _pushBanner(banners, [bannerScopeWindow], "error", _formatLabel(labels, "circuitBreaker", tripped.map(function (entry) {
            return _text(entry.unit) + " (" + _text(entry.reason) + ")";
        }).join(", ")), "");
    if (failed.length > 0)
        _pushBanner(banners, [bannerScopeWindow], "warning", _formatLabel(labels, "manifestRejected", failed.map(function (entry) {
            return _text(entry.id) + ": " + _text(entry.error);
        }).join("; ")), "");
    if (failedWidgets.length > 0)
        _pushBanner(banners, [bannerScopeShell], "warning", _formatLabel(labels, "widgetLoad", failedWidgets.map(function (entry) {
            return _text(entry.id);
        }).join(", ")), failedWidgets.map(function (entry) {
            return _text(entry.message);
        }).join("; "));

    return {"errors": errors, "banners": banners};
}

function selectBannerRows(issueSet, scope) {
    var rows = [];
    var entries = issueSet && Array.isArray(issueSet.banners) ? issueSet.banners : [];
    var wanted = _text(scope);
    entries.forEach(function (entry) {
        if (!entry)
            return;
        if (wanted !== "" && (!Array.isArray(entry.scopes) || entry.scopes.indexOf(wanted) < 0))
            return;
        rows.push({
            "tone": _text(entry.tone),
            "message": _text(entry.message),
            "detail": _text(entry.detail)
        });
    });
    return rows;
}

function buildDiagnostics(input) {
    var home = String(input && input.homePath || "");
    var source = input && typeof input === "object" ? input : {};
    var payload = {
        "schemaVersion": diagnosticsSchemaVersion,
        "generatedAtMs": Math.round(Number(source.generatedAtMs) || 0),
        "shell": {
            "stage": sanitizeText(source.stage, home),
            "uptimeMs": Math.round(Number(source.uptimeMs) || 0),
            "firstFrameMs": Math.round(Number(source.firstFrameMs) || -1),
            "readyMs": Math.round(Number(source.readyMs) || -1),
            "ipcReadyMs": Math.round(Number(source.ipcReadyMs) || -1)
        },
        "compositor": {
            "present": source.compositorPresent === true,
            "connected": source.compositorConnected === true,
            "reconnecting": source.compositorReconnecting === true
        },
        "modules": [],
        "dependencies": [],
        "services": [],
        "hosts": [],
        "errors": [],
        "sampling": {
            "enabled": source.samplingEnabled === true,
            "intervalMs": Math.round(Number(source.samplingIntervalMs) || 0),
            "cpuPercent": Number(source.samplingCpuPercent) || 0,
            "rssKb": Math.round(Number(source.samplingRssKb) || 0),
            "vmHwmKb": Math.max(0, Math.round(Number(source.samplingVmHwmKb) || 0)),
            "rssAnonKb": Math.max(0, Math.round(Number(source.samplingRssAnonKb) || 0)),
            "rssFileKb": Math.max(0, Math.round(Number(source.samplingRssFileKb) || 0)),
            "rssShmemKb": Math.max(0, Math.round(Number(source.samplingRssShmemKb) || 0)),
            "threadCount": Math.max(0, Math.round(Number(source.samplingThreadCount) || 0)),
            "pssKb": Math.max(0, Math.round(Number(source.samplingPssKb) || 0)),
            "pssDirtyKb": Math.max(0, Math.round(Number(source.samplingPssDirtyKb) || 0)),
            "anonHugePagesKb": Math.max(0, Math.round(Number(source.samplingAnonHugePagesKb) || 0)),
            "lastSampleMs": Math.round(Number(source.samplingLastSampleMs) || 0),
            "deletedMemfdCount": Math.max(0, Math.round(Number(source.samplingDeletedMemfdCount) || 0)),
            "warningHighRss": source.samplingWarningHighRss === true
        },
        "paths": {}
    };

    var modules = Array.isArray(source.modules) ? source.modules : [];
    modules.forEach(function (module) {
        if (!module || !module.id)
            return;
        payload.modules.push({
            "id": sanitizeText(module.id, home),
            "enabled": module.enabled === true,
            "state": sanitizeText(module.state, home)
        });
    });

    var dependencies = Array.isArray(source.dependencies) ? source.dependencies : [];
    dependencies.forEach(function (dependency) {
        if (!dependency || !dependency.id)
            return;
        payload.dependencies.push({
            "id": sanitizeText(dependency.id, home),
            "available": dependency.available === true,
            "probed": dependency.probed === true
        });
    });

    var errors = Array.isArray(source.errors) ? source.errors : [];
    errors.slice(0, maxErrorEntries).forEach(function (error) {
        var message = error ? _sanitizeError(error.message, home) : "";
        if (message === "")
            return;
        payload.errors.push({
            "source": sanitizeText(error.source, home),
            "message": message
        });
    });

    var services = Array.isArray(source.services) ? source.services : [];
    services.slice(0, maxServiceEntries).forEach(function (service) {
        if (!service || !service.id)
            return;
        payload.services.push({
            "id": sanitizeText(service.id, home),
            "state": sanitizeText(service.state, home),
            "restarts": Math.max(0, Math.round(Number(service.restarts) || 0)),
            "maxRestarts": Math.max(0, Math.round(Number(service.maxRestarts) || 0)),
            "lastVerdict": sanitizeText(service.lastVerdict, home)
        });
    });

    var hosts = Array.isArray(source.hosts) ? source.hosts : [];
    hosts.slice(0, maxHostEntries).forEach(function (host) {
        if (!host || !host.role)
            return;
        payload.hosts.push({
            "role": sanitizeText(host.role, home),
            "owner": sanitizeText(host.owner, home),
            "available": host.available === true,
            "registeredOwner": sanitizeText(host.registeredOwner, home)
        });
    });

    var paths = source.paths && typeof source.paths === "object" ? source.paths : {};
    ["config", "data", "state", "cache", "diagnostics"].forEach(function (key) {
        var value = sanitizePath(paths[key], home);
        if (value !== "")
            payload.paths[key] = value;
    });

    return payload;
}
