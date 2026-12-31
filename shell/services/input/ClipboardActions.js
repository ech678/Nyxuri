.pragma library

function restorePlan(copyScript, id, plainText, skipHistory) {
    const cmd = [copyScript, "--id", id];
    if (plainText === true)
        cmd.push("--plain");
    if (skipHistory)
        cmd.push("--skip-history");
    return {
        name: "restore",
        id: id,
        command: cmd,
        stdinPayload: "",
        stdinEnabled: false,
        selfCopy: true
    };
}

function restorePinPlan(copyScript, target, pinText, plainText) {
    const cmd = [copyScript, "--skip-history"];
    if (plainText !== false)
        cmd.push("--plain");
    return {
        name: "restore",
        id: target,
        command: cmd,
        stdinPayload: pinText,
        stdinEnabled: true,
        selfCopy: true
    };
}

function restoreTextPlan(copyScript, payload, skipHistory) {
    const cmd = [copyScript, "--plain"];
    if (skipHistory)
        cmd.push("--skip-history");
    return {
        name: "restore",
        id: "text",
        command: cmd,
        stdinPayload: payload,
        stdinEnabled: true,
        selfCopy: true
    };
}
