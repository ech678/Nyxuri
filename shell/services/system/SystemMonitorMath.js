.pragma library

function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isFiniteNumber(value) {
    return typeof value === "number" && isFinite(value);
}

function appendHistory(values, value, limit) {
    if (!isFiniteNumber(value))
        return values;
    const next = values.slice(Math.max(0, values.length - limit + 1));
    next.push(value);
    return next;
}

function updateDiskHistories(devices, readHistories, writeHistories, limit) {
    const nextReads = {};
    const nextWrites = {};
    for (let index = 0; index < devices.length; index += 1) {
        const disk = devices[index];
        const id = String(disk.device || "");
        if (id === "")
            continue;
        nextReads[id] = appendHistory(readHistories[id] || [], disk.readBytesPerSecond, limit);
        nextWrites[id] = appendHistory(writeHistories[id] || [], disk.writeBytesPerSecond, limit);
    }
    return {
        reads: nextReads,
        writes: nextWrites
    };
}

function gpuId(gpu) {
    if (!isObject(gpu))
        return "";
    return String(gpu.id || "").trim();
}

function gpuById(devices, id) {
    const wanted = String(id || "");
    for (let index = 0; index < devices.length; index += 1) {
        if (gpuId(devices[index]) === wanted)
            return devices[index];
    }
    return {};
}

function hasGpuId(devices, id) {
    return gpuId(gpuById(devices, id)) !== "";
}

function resolveAutoGpuId(devices, previous) {
    if (previous !== "" && hasGpuId(devices, previous))
        return previous;
    const ids = [];
    for (let index = 0; index < devices.length; index += 1) {
        const id = gpuId(devices[index]);
        if (id !== "")
            ids.push(id);
    }
    ids.sort();
    return ids.length > 0 ? ids[0] : "";
}

function resolveSelectedGpuId(devices, preferred, previousAuto) {
    const wanted = String(preferred || "auto");
    if (wanted !== "auto" && hasGpuId(devices, wanted))
        return {
            autoId: previousAuto,
            selected: wanted
        };
    const autoId = resolveAutoGpuId(devices, previousAuto);
    return {
        autoId: autoId,
        selected: autoId
    };
}

function validateSnapshot(snapshot, modules, supportedSchemaVersion, translate) {
    if (!isObject(snapshot))
        return translate("The top-level JSON value must be an object");
    if (snapshot.schemaVersion !== supportedSchemaVersion)
        return "schemaVersion";
    if (!isFiniteNumber(snapshot.timestampMs) || !isFiniteNumber(snapshot.sequence) || !isFiniteNumber(snapshot.intervalMs) || snapshot.intervalMs < 0)
        return translate("The timestamp, sequence number, or sampling interval is invalid");
    if (modules.indexOf("cpu") >= 0 && !isObject(snapshot.cpu))
        return translate("Missing or invalid CPU data fields");
    if (modules.indexOf("memory") >= 0 && !isObject(snapshot.memory))
        return translate("Missing or invalid memory data fields");
    if (modules.indexOf("network") >= 0 && !isObject(snapshot.network))
        return translate("Missing or invalid network data fields");
    if (modules.indexOf("gpu") >= 0 && !Array.isArray(snapshot.gpus))
        return translate("Missing or invalid GPU data fields");
    if (modules.indexOf("disk") >= 0 && !Array.isArray(snapshot.disks))
        return translate("Missing or invalid disk data fields");
    if (!Array.isArray(snapshot.errors))
        return translate("The devices and errors fields must be arrays");
    return "";
}

function commitSnapshot(root, snapshot, reloadSwap) {
    const requested = root.effectiveModules;
    snapshot = Object.assign({}, snapshot);
    const fields = {
        cpu: "cpu",
        memory: "memory",
        gpu: "gpus",
        disk: "disks",
        network: "network"
    };
    Object.keys(fields).forEach(function (module) {
        if (requested.indexOf(module) < 0)
            delete snapshot[fields[module]];
    });
    const snapshotGpus = Array.isArray(snapshot.gpus) ? snapshot.gpus : root.gpus;
    const nextSelectedGpuId = root._resolveSelectedGpuId(snapshotGpus);
    if (nextSelectedGpuId !== root._effectiveGpuId)
        root.gpuHistory = [];
    root._effectiveGpuId = nextSelectedGpuId;
    if (snapshot.cpu)
        root.cpu = snapshot.cpu;
    if (snapshot.memory) {
        root.memory = snapshot.memory;
        reloadSwap();
    }
    if (Array.isArray(snapshot.gpus))
        root.gpus = snapshot.gpus.slice();
    if (Array.isArray(snapshot.disks)) {
        root.disks = snapshot.disks.slice();
        root._updateDiskHistories(root.disks);
    }
    if (snapshot.network)
        root.network = snapshot.network;
    root.errors = snapshot.errors.filter(function (error) {
        return !error || !fields[error.module] || requested.indexOf(error.module) >= 0;
    }).slice(0, 32);

    const cpuUsage = snapshot.cpu ? snapshot.cpu.usagePercent : undefined;
    root.cpuHistory = root._appendHistory(root.cpuHistory, cpuUsage);

    root.memoryHistory = root._appendHistory(root.memoryHistory, snapshot.memory ? snapshot.memory.usagePercent : undefined);
    const effectiveGpu = root._gpuById(snapshot.gpus || [], nextSelectedGpuId);
    if (root._gpuId(effectiveGpu) !== "")
        root.gpuHistory = root._appendHistory(root.gpuHistory, effectiveGpu.utilizationPercent);
    root.networkDownloadHistory = root._appendHistory(root.networkDownloadHistory, snapshot.network ? snapshot.network.downloadBytesPerSecond : undefined);
    root.networkUploadHistory = root._appendHistory(root.networkUploadHistory, snapshot.network ? snapshot.network.uploadBytesPerSecond : undefined);

    root.sourceTimestampMs = snapshot.timestampMs;
    root.lastUpdatedMs = Date.now();
    root.sequence = snapshot.sequence;
    root.sourceIntervalMs = snapshot.intervalMs;
    root._hasData = true;
    root._timeoutRestartIssued = false;
    root.reconnectAttempt = 0;
    root._retryDelayMs = 1000;
    root.errorMessage = "";
    root.errorDetails = "";
    root.state = "ready";
}
