.pragma library

function pad(value) {
    return Math.floor(Math.max(0, value)).toString().padStart(2, "0");
}

function elapsedText(elapsedMs) {
    const total = Math.floor(elapsedMs / 1000);
    return pad(total / 60) + ":" + pad(total % 60);
}

function expandHome(path, homeDir) {
    const value = String(path || "");
    if (value.startsWith("~/"))
        return String(homeDir || "") + value.slice(1);
    return value;
}

function stampNow(date) {
    const d = date instanceof Date ? date : new Date();
    return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()) + "_" + pad(d.getHours()) + "-" + pad(d.getMinutes()) + "-" + pad(d.getSeconds());
}
