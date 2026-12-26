.pragma library

function locationKey(lat, lon) {
    return Number(lat).toFixed(2) + "," + Number(lon).toFixed(2);
}

function cacheCoordinates(data) {
    if (!data || typeof data.locationKey !== "string")
        return null;
    let latitude;
    let longitude;
    if (data.latitude !== undefined || data.longitude !== undefined) {
        latitude = data.latitude;
        longitude = data.longitude;
    } else {
        const parts = data.locationKey.split(",");
        if (parts.length !== 2)
            return null;
        latitude = Number(parts[0]);
        longitude = Number(parts[1]);
    }
    if (typeof latitude !== "number" || typeof longitude !== "number" || !isFinite(latitude) || !isFinite(longitude) || latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180 || locationKey(latitude, longitude) !== data.locationKey)
        return null;
    return {
        latitude: latitude,
        longitude: longitude
    };
}

function decodeCache(text, nowMs, maxAgeMs) {
    let data = null;
    try {
        data = JSON.parse(String(text || ""));
    } catch (e) {
        return null;
    }
    if (!data || typeof data !== "object" || data.schemaVersion !== 1)
        return null;
    if (typeof data.savedAt !== "number" || !isFinite(data.savedAt))
        return null;
    const age = nowMs - data.savedAt;
    if (age < -300000 || age > maxAgeMs)
        return null;
    if (typeof data.locationKey !== "string" || data.locationKey === "" || !cacheCoordinates(data))
        return null;
    if (!data.forecast || typeof data.forecast !== "object" || !data.forecast.current)
        return null;
    return data;
}

function encodeCache(nowMs, key, latitude, longitude, forecast, air, cities) {
    return JSON.stringify({
        schemaVersion: 1,
        savedAt: nowMs,
        locationKey: key,
        latitude: latitude,
        longitude: longitude,
        forecast: forecast,
        air: air,
        cities: cities
    });
}

function locationResetRequired(forecastLocationKey, cacheRestored, cachedKey, key, hasValidData) {
    if (forecastLocationKey !== "" && key === forecastLocationKey)
        return false;
    if (cacheRestored && key === cachedKey)
        return false;
    if (!cacheRestored && !hasValidData)
        return false;
    return true;
}
