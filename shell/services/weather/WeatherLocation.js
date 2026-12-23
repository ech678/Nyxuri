.pragma library

.import "WeatherCache.js" as WeatherCache
.import "../../commons/WeatherVisuals.js" as WeatherVisuals

function manualLocation(latitudeValue, longitudeValue, name) {
    if (typeof latitudeValue !== "number" || typeof longitudeValue !== "number" || !isFinite(latitudeValue) || !isFinite(longitudeValue) || latitudeValue < -90 || latitudeValue > 90 || longitudeValue < -180 || longitudeValue > 180)
        return null;
    const rawName = String(name || "").trim();
    const resolvedName = rawName || (latitudeValue.toFixed(4) + ", " + longitudeValue.toFixed(4));
    return {
        latitude: latitudeValue,
        longitude: longitudeValue,
        name: resolvedName,
        rawName: rawName
    };
}

function sameLocation(latitudeValue, longitudeValue, name, manual) {
    return Math.abs(latitudeValue - manual.latitude) < 1e-6 && Math.abs(longitudeValue - manual.longitude) < 1e-6 && name === manual.rawName;
}

function fromPreferences(ready, mode, latitudeValue, longitudeValue, name) {
    if (!ready || mode !== "manual")
        return null;
    return manualLocation(Number(latitudeValue), Number(longitudeValue), name);
}

function recordCity(cities, latitudeValue, longitudeValue, name) {
    const clean = String(name || "").trim();
    if (clean === "" || !isFinite(latitudeValue) || !isFinite(longitudeValue))
        return null;
    const key = WeatherCache.locationKey(latitudeValue, longitudeValue);
    if (cities && cities[key] === clean)
        return null;
    const next = Object.assign({}, cities);
    next[key] = clean;
    return next;
}

function searchRequest(query, language) {
    const q = String(query || "").trim();
    if (q.length < 2)
        return {
            immediate: true,
            result: {
                ok: true,
                results: [],
                error: ""
            }
        };
    return {
        immediate: false,
        query: q,
        url: "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(q) + "&count=6&language=" + encodeURIComponent(language) + "&format=json"
    };
}

function searchResponse(status, responseText, query, translate) {
    if (status === 200) {
        try {
            const data = JSON.parse(responseText);
            return {
                ok: true,
                results: WeatherVisuals.normalizeGeocodingResults(data && data.results ? data.results : [], query, 6),
                error: ""
            };
        } catch (e) {
            return {
                ok: false,
                results: [],
                error: translate("Search failed")
            };
        }
    }
    return {
        ok: false,
        results: [],
        error: translate("Search failed")
    };
}

function resolveQuery(query, cachedCities) {
    const text = String(query || "").trim();
    if (text === "")
        return {
            kind: "empty"
        };
    const coords = WeatherVisuals.parseCoordinatePair(text);
    if (coords) {
        const key = WeatherCache.locationKey(coords.latitude, coords.longitude);
        const label = (cachedCities && cachedCities[key]) ? cachedCities[key] : (coords.latitude.toFixed(4) + ", " + coords.longitude.toFixed(4));
        return {
            kind: "coordinate",
            latitude: coords.latitude,
            longitude: coords.longitude,
            label: label
        };
    }
    return {
        kind: "search",
        query: text
    };
}

function emptyQueryOutcome(translate) {
    return {
        ok: false,
        error: translate("Enter a city name or coordinates"),
        location: null
    };
}

function coordinateOutcome(ok, resolution, translate) {
    return {
        ok: ok,
        error: ok ? "" : translate("Invalid coordinates"),
        location: ok ? {
            displayName: resolution.label,
            latitude: resolution.latitude,
            longitude: resolution.longitude
        } : null
    };
}

function searchOutcome(res, translate) {
    if (!res || !res.ok)
        return {
            ok: false,
            error: (res && res.error) ? res.error : translate("Search failed"),
            location: null
        };
    if (!res.results || res.results.length === 0)
        return {
            ok: false,
            error: translate("Location not found"),
            location: null
        };
    return {
        ok: true,
        error: "",
        location: res.results[0]
    };
}

function applyIpLookup(plugin, status, responseText, recordCityName) {
    if (status !== 200)
        return false;
    let data;
    try {
        data = JSON.parse(responseText);
    } catch (e) {
        plugin.errorMessage = String(e);
        return false;
    }
    if (!data || !data.success || !isFinite(data.latitude) || !isFinite(data.longitude))
        return false;
    if (!plugin.hasValidData || WeatherVisuals.movedEnough(plugin.latitude, plugin.longitude, data.latitude, data.longitude)) {
        plugin.latitude = data.latitude;
        plugin.longitude = data.longitude;
    }
    if (!plugin.locationName && data.city) {
        plugin.locationName = data.city;
        recordCityName(data.latitude, data.longitude, data.city);
    }
    plugin.locationSource = "auto";
    return true;
}
