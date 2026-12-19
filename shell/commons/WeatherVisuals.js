.pragma library
// Fork & Trim: dux-shell (MIT) quickshell/Services/WeatherService.qml (WMO icon map)
// and quickshell/Modules/DDash/Weather/WeatherVisuals.js.
// Pure JS helpers shared by WeatherBackend, MeteoIcon, and LocationPicker.

var DAY_WEATHER_ICONS = {
    "0": "clear_day",
    "1": "clear_day",
    "2": "partly_cloudy_day",
    "3": "cloud",
    "45": "foggy",
    "48": "foggy",
    "51": "rainy",
    "53": "rainy",
    "55": "rainy",
    "56": "rainy",
    "57": "rainy",
    "61": "rainy",
    "63": "rainy",
    "65": "rainy",
    "66": "rainy",
    "67": "rainy",
    "71": "cloudy_snowing",
    "73": "cloudy_snowing",
    "75": "snowing_heavy",
    "77": "cloudy_snowing",
    "80": "rainy",
    "81": "rainy",
    "82": "rainy",
    "85": "cloudy_snowing",
    "86": "snowing_heavy",
    "95": "thunderstorm",
    "96": "thunderstorm",
    "99": "thunderstorm"
};

var NIGHT_WEATHER_ICONS = {
    "0": "clear_night",
    "1": "clear_night",
    "2": "partly_cloudy_night"
};

function iconForCode(code, isDay) {
    const key = String(code);
    if (!isDay && NIGHT_WEATHER_ICONS[key])
        return NIGHT_WEATHER_ICONS[key];
    return DAY_WEATHER_ICONS[key] || "cloud";
}

function conditionShape(code, isDay) {
    switch (Number(code)) {
    case 0:
    case 1:
        return isDay ? "sunny" : "cookie9";
    case 2:
    case 3:
        return "puffy";
    case 45:
    case 48:
        return "pill";
    case 71:
    case 73:
    case 75:
    case 77:
    case 85:
    case 86:
        return "cookie12";
    case 95:
    case 96:
    case 99:
        return "burst";
    default:
        return "clover4";
    }
}

// Parses "lat, lon" or "lat lon". Returns { latitude, longitude } or null.
// Rejects city names, empty strings, and out-of-range coordinates.
function parseCoordinatePair(text) {
    const raw = String(text || "").trim();
    if (raw === "")
        return null;
    if (!/^[+-]?\d+(?:\.\d+)?[\s,]+[+-]?\d+(?:\.\d+)?$/.test(raw))
        return null;
    const parts = raw.split(/[\s,]+/);
    if (parts.length !== 2)
        return null;
    const lat = Number(parts[0]);
    const lon = Number(parts[1]);
    if (!isFinite(lat) || !isFinite(lon))
        return null;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180)
        return null;
    return {
        latitude: lat,
        longitude: lon
    };
}

function isCoordinatePair(text) {
    return parseCoordinatePair(text) !== null;
}

// Suppresses ~1 km jitter from IP/auto location updates (threshold ~0.01 deg).
function movedEnough(lat1, lon1, lat2, lon2, thresholdDeg) {
    const limit = typeof thresholdDeg === "number" && isFinite(thresholdDeg) && thresholdDeg > 0 ? thresholdDeg : 0.01;
    if (!isFinite(lat1) || !isFinite(lon1) || !isFinite(lat2) || !isFinite(lon2))
        return true;
    const dLat = Math.abs(lat1 - lat2);
    const cosLat = Math.max(0.1, Math.cos(lat1 * Math.PI / 180));
    const dLon = Math.abs(lon1 - lon2) * cosLat;
    return dLat > limit || dLon > limit;
}

function geocodingLanguage(langTag) {
    const tag = String(langTag || "").trim().toLowerCase();
    if (tag === "")
        return "en";
    const base = tag.split(/[-_]/)[0];
    return /^[a-z]{2,3}$/.test(base) ? base : "en";
}

function formatGeocodingParts(item) {
    if (!item || typeof item !== "object")
        return {
            name: "",
            subtitle: "",
            displayName: ""
        };
    const name = String(item.name || "").trim();
    const parts = [];
    const admin1 = String(item.admin1 || "").trim();
    const country = String(item.country || "").trim();
    if (admin1 && admin1.toLowerCase() !== name.toLowerCase())
        parts.push(admin1);
    if (country && country.toLowerCase() !== admin1.toLowerCase())
        parts.push(country);
    const subtitle = parts.join(", ");
    const displayName = subtitle ? (name + ", " + subtitle) : name;
    return {
        name: name,
        subtitle: subtitle,
        displayName: displayName
    };
}

// Candidate ranking inspired by iNiR's Nominatim scorer: prefer exact/prefix
// match and higher-population / capital-level places.
function scoreGeocodingResult(item, query) {
    if (!item || typeof item !== "object")
        return -1;
    const q = String(query || "").trim().toLowerCase();
    const name = String(item.name || "").trim().toLowerCase();
    const admin1 = String(item.admin1 || "").trim().toLowerCase();
    let score = 0;
    if (q !== "") {
        if (name === q)
            score += 1000;
        else if (name.indexOf(q) === 0)
            score += 600;
        else if (name.indexOf(q) > 0)
            score += 250;
        else if (admin1 === q)
            score += 180;
    }
    const fc = String(item.feature_code || "").toUpperCase();
    if (fc === "PPLC")
        score += 200;
    else if (fc === "PPLA")
        score += 160;
    else if (fc === "PPLA2")
        score += 110;
    else if (fc.indexOf("PPL") === 0)
        score += 60;
    const pop = Number(item.population);
    if (isFinite(pop) && pop > 0)
        score += Math.min(200, Math.log10(pop + 1) * 28);
    return score;
}

function normalizeGeocodingResults(results, query, limit) {
    if (!Array.isArray(results))
        return [];
    const cap = typeof limit === "number" && limit > 0 ? limit : 6;
    const scored = [];
    const seen = {};
    for (let i = 0; i < results.length; ++i) {
        const item = results[i];
        if (!item || typeof item.latitude !== "number" || typeof item.longitude !== "number")
            continue;
        if (!isFinite(item.latitude) || !isFinite(item.longitude))
            continue;
        const labels = formatGeocodingParts(item);
        if (labels.name === "")
            continue;
        const dedupKey = labels.displayName.toLowerCase() + "@" + item.latitude.toFixed(2) + "," + item.longitude.toFixed(2);
        if (seen[dedupKey])
            continue;
        seen[dedupKey] = true;
        scored.push({
            score: scoreGeocodingResult(item, query),
            entry: {
                name: labels.name,
                subtitle: labels.subtitle,
                displayName: labels.displayName,
                latitude: item.latitude,
                longitude: item.longitude,
                countryCode: String(item.country_code || "").toUpperCase(),
                population: Number(item.population) || 0
            }
        });
    }
    scored.sort(function (a, b) {
        return b.score - a.score;
    });
    const out = [];
    for (let j = 0; j < Math.min(cap, scored.length); ++j)
        out.push(scored[j].entry);
    return out;
}
