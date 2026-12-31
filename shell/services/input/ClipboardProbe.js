.pragma library

function parseProbeOutput(stdoutText) {
    const lines = String(stdoutText || "").split("\n");
    const map = {};
    let pasteProbe = null;
    for (let i = 0; i < lines.length; i++) {
        const idx = lines[i].indexOf("=");
        if (idx > 0) {
            const key = lines[i].slice(0, idx).trim();
            const val = lines[i].slice(idx + 1).trim();
            if (key === "pasteJson") {
                if (val !== "") {
                    try {
                        pasteProbe = JSON.parse(val);
                    } catch (e) {
                        pasteProbe = null;
                    }
                }
            } else {
                map[key] = val === "1";
            }
        }
    }
    const pasteTools = pasteProbe && pasteProbe.tools ? pasteProbe.tools : {};
    const dependencies = {
        cliphist: !!map.cliphist,
        wlCopy: !!map.wlCopy,
        wlPaste: !!map.wlPaste,
        virtualKeyboard: !!pasteTools.virtualKeyboard,
        wtype: !!pasteTools.wtype,
        ydotool: !!pasteTools.ydotool
    };
    const ready = dependencies.cliphist && dependencies.wlCopy && dependencies.wlPaste;
    const pasteSupported = !!(pasteProbe && pasteProbe.supported);
    const canPaste = dependencies.wlCopy && pasteSupported;
    return {
        dependencies: dependencies,
        canPaste: canPaste,
        pasteBackend: pasteProbe && pasteProbe.backend ? String(pasteProbe.backend) : "none",
        capabilities: {
            inspect: ready,
            preview: ready,
            mimeRestore: ready,
            mimeAwareStore: ready,
            autoPaste: canPaste
        },
        hasSetpriv: !!map.setpriv,
        externalWatcherDetected: !!map.extWatcher
    };
}
