// ZenPalette retired in Pillar 14 (Wave 1); legacy palette URLs decode as null.
var prefix = "nyxuri-palette:v1:";
function finiteRange(value, min, max) {
    return typeof value === "number" && isFinite(value) && value >= min && value <= max;
}
function normalizePalette(value) {
    return null;
}
function encode(value) {
    var normalized = normalizePalette(value);
    return normalized ? prefix + encodeURIComponent(JSON.stringify(normalized)) : "";
}
function decode(source) {
    if (typeof source !== "string" || !source.startsWith(prefix) || source.length > 4096) return null;
    try { return normalizePalette(JSON.parse(decodeURIComponent(source.slice(prefix.length)))); }
    catch (error) { return null; }
}
function localPath(source) {
    var path = String(source || "").trim();
    if (!path.startsWith("file://")) return path;
    path = path.slice(7);
    if (path.startsWith("localhost/")) path = path.slice(9);
    if (!path.startsWith("/")) return "";
    try { return decodeURIComponent(path); } catch (error) { return ""; }
}
function kind(source) {
    if (typeof source !== "string" || source === "") return "empty";
    if (source.startsWith("nyxuri-palette:")) return decode(source) ? "palette" : "invalid";
    // Qt uses #AARRGGBB, not CSS #RRGGBBAA.
    if (/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(source)) return "solid";
    var path = localPath(source);
    if (path.indexOf("\u0000") >= 0 || path.indexOf("\n") >= 0 || path.startsWith("#")
            || /^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(path)) return "invalid";
    return /\.(jpg|jpeg|png|webp|bmp|gif)$/i.test(path) ? "image" : "invalid";
}
function isImage(source) { return kind(source) === "image"; }
function isSolid(source) { return kind(source) === "solid"; }
function primary(source) {
    var type = kind(source);
    if (type === "solid") return source.length === 9 ? "#"+source.slice(3) : source;
    return "";
}
function supported(source, backend) {
    var type = kind(source);
    return ["image","solid","palette"].indexOf(type) >= 0;
}
