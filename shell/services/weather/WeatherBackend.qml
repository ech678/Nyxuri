pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.commons.i18n
import qs.services
import "../../commons/WeatherVisuals.js" as WeatherVisuals
import "../../commons/SunCalc.js" as SunCalc
import "WeatherMath.js" as WeatherMath
import "WeatherCode.js" as WeatherCode
import "WeatherData.js" as WeatherData
import "WeatherCache.js" as WeatherCache

Item {
    id: root

    readonly property var backend: QtObject {
        id: plugin

        property bool loading: false
        property bool normalsAvailable: true
        property bool normalsLoading: false
        property int normalsPeriodStartYear: 1991
        property int normalsPeriodEndYear: 2020
        property string normalsModel: "ERA5"
        property bool hasValidData: false
        property bool hasManualLocation: false
        property string locationSource: "auto"
        property bool geocodingLoading: false
        property string status: "unavailable"
        property string errorMessage: ""
        property string locationName: ""
        property double latitude: 0.0
        property double longitude: 0.0
        property string lastUpdated: ""
        property string nextRefreshAt: ""
        property double currentTemperatureC: 0.0
        property double currentFeelsLikeC: 0.0
        property int currentWeatherCode: 0
        property string currentWeatherText: ""
        property string currentIconName: "weather-cloudy"
        property double currentWindSpeedMs: 0.0
        property double currentWindDirection: 0.0
        property double currentWindGustsMs: 0.0
        property double currentUvIndex: 0.0
        property double currentRelativeHumidity: 0.0
        property double currentDewPointC: 0.0
        property double currentPressureHpa: 1013.25
        property double currentCloudCover: 0.0
        property double currentVisibilityM: 10000.0
        property var currentAirQuality: null
        property var hourlyForecast: plugin.makeForecastModel([])
        property var dailyForecast: plugin.makeForecastModel([])
        property var dailyTrendForecast: plugin.makeForecastModel([])
        property var minutelyForecast: plugin.makeForecastModel([])

        property var cachedForecastData: null
        property var cachedAirData: null

        signal dataChanged
        signal normalsChanged

        function makeForecastModel(arr) {
            return WeatherMath.makeForecastModel(arr);
        }

        function numOrFallback(value, fallback) {
            return WeatherMath.numOrFallback(value, fallback);
        }

        function calculateMoonPhaseAngle(date) {
            return WeatherMath.calculateMoonPhaseAngle(date, SunCalc);
        }

        // Scans 30-minute samples across the local day for moon altitude horizon crossings.
        function calculateMoonTimes(dayStartEpoch, lat, lon) {
            return WeatherMath.calculateMoonTimes(dayStartEpoch, lat, lon, SunCalc);
        }

        function formatAirQuality(source, index) {
            return WeatherMath.formatAirQuality(source, index);
        }

        function weatherCodeToText(code) {
            return I18n.tr(WeatherCode.textKey(code));
        }

        function weatherCodeToIcon(code, isNight) {
            return WeatherVisuals.iconForCode(code, !isNight);
        }

        function setManualLocation(lat, lon, name, skipPersist) {
            if (typeof lat !== "number" || typeof lon !== "number" || !isFinite(lat) || !isFinite(lon) || lat < -90 || lat > 90 || lon < -180 || lon > 180)
                return false;
            const resolvedName = String(name || "").trim() || (lat.toFixed(4) + ", " + lon.toFixed(4));
            latitude = lat;
            longitude = lon;
            locationName = resolvedName;
            hasManualLocation = true;
            locationSource = "manual";
            if (!skipPersist)
                UiPreferences.setWeatherManualLocation(lat, lon, resolvedName);
            root.recordCityName(lat, lon, resolvedName);
            root.shortRetryCount = 0;
            root.persistentRetryCount = 0;
            retryTimer.stop();
            root.cacheGuardLocation(lat, lon);
            root.requestEpoch += 1;
            if (loading)
                root.pendingRefresh = true;
            else
                refresh(true);
            return true;
        }

        function clearManualLocation() {
            hasManualLocation = false;
            locationSource = "auto";
            locationName = "";
            latitude = 0.0;
            longitude = 0.0;
            UiPreferences.clearWeatherManualLocation();
            root.shortRetryCount = 0;
            root.persistentRetryCount = 0;
            retryTimer.stop();
            root.cacheGuardLocation(0.0, 0.0);
            root.requestEpoch += 1;
            if (loading)
                root.pendingRefresh = true;
            else
                refresh(true);
            return true;
        }

        function searchLocations(query, callback) {
            const q = String(query || "").trim();
            if (q.length < 2) {
                geocodingLoading = false;
                if (callback)
                    callback({
                        ok: true,
                        results: [],
                        error: ""
                    });
                return false;
            }
            const epoch = ++root.searchEpoch;
            const lang = WeatherVisuals.geocodingLanguage(UiPreferences.language);
            const url = "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(q) + "&count=6&language=" + encodeURIComponent(lang) + "&format=json";
            geocodingLoading = true;
            const xhr = new XMLHttpRequest();
            xhr.open("GET", url);
            xhr.timeout = 10000;
            xhr.onreadystatechange = function () {
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    return;
                if (!plugin)
                    return;
                if (epoch !== root.searchEpoch)
                    return;
                plugin.geocodingLoading = false;
                if (xhr.status === 200) {
                    try {
                        const data = JSON.parse(xhr.responseText);
                        const results = WeatherVisuals.normalizeGeocodingResults(data && data.results ? data.results : [], q, 6);
                        if (callback)
                            callback({
                                ok: true,
                                results: results,
                                error: ""
                            });
                        return;
                    } catch (e) {
                        if (callback)
                            callback({
                                ok: false,
                                results: [],
                                error: I18n.tr("Search failed")
                            });
                        return;
                    }
                }
                if (callback)
                    callback({
                        ok: false,
                        results: [],
                        error: I18n.tr("Search failed")
                    });
            };
            xhr.send();
            return true;
        }

        function resolveAndSetLocation(query, callback) {
            const text = String(query || "").trim();
            if (text === "") {
                if (callback)
                    callback({
                        ok: false,
                        error: I18n.tr("Enter a city name or coordinates"),
                        location: null
                    });
                return false;
            }
            const coords = WeatherVisuals.parseCoordinatePair(text);
            if (coords) {
                const key = root.locationKey(coords.latitude, coords.longitude);
                const label = (root.cachedCities && root.cachedCities[key]) ? root.cachedCities[key] : (coords.latitude.toFixed(4) + ", " + coords.longitude.toFixed(4));
                const ok = plugin.setManualLocation(coords.latitude, coords.longitude, label);
                if (callback)
                    callback({
                        ok: ok,
                        error: ok ? "" : I18n.tr("Invalid coordinates"),
                        location: ok ? {
                            displayName: label,
                            latitude: coords.latitude,
                            longitude: coords.longitude
                        } : null
                    });
                return ok;
            }
            return plugin.searchLocations(text, function (res) {
                if (!plugin)
                    return;
                if (!res || !res.ok) {
                    if (callback)
                        callback({
                            ok: false,
                            error: (res && res.error) ? res.error : I18n.tr("Search failed"),
                            location: null
                        });
                    return;
                }
                if (!res.results || res.results.length === 0) {
                    if (callback)
                        callback({
                            ok: false,
                            error: I18n.tr("Location not found"),
                            location: null
                        });
                    return;
                }
                const best = res.results[0];
                plugin.setManualLocation(best.latitude, best.longitude, best.displayName);
                if (callback)
                    callback({
                        ok: true,
                        error: "",
                        location: best
                    });
            });
        }

        function current() {
            return {
                temperatureC: currentTemperatureC,
                feelsLikeC: currentFeelsLikeC,
                weatherCode: currentWeatherCode,
                weatherText: currentWeatherText,
                iconName: currentIconName,
                windSpeedMs: currentWindSpeedMs,
                windDirection: currentWindDirection,
                windGustsMs: currentWindGustsMs,
                humidity: currentRelativeHumidity,
                dewPointC: currentDewPointC,
                pressureHpa: currentPressureHpa,
                uvIndex: currentUvIndex,
                cloudCover: currentCloudCover,
                visibilityM: currentVisibilityM,
                isDaylight: (currentIconName.indexOf("night") < 0),
                airQuality: currentAirQuality
            };
        }

        function normalDaytimeTemperatureC(month) {
            const lat = plugin.latitude || 30.0;
            const isNorth = lat >= 0;
            const peakMonth = isNorth ? 7 : 1;
            const m = month || (new Date().getMonth() + 1);
            const diff = Math.abs(m - peakMonth);
            const rad = (diff / 6) * Math.PI;
            const base = Math.max(10, 30 - Math.abs(lat) * 0.3);
            const amplitude = Math.max(5, Math.abs(lat) * 0.25);
            return base + amplitude * Math.cos(rad);
        }

        function normalNighttimeTemperatureC(month) {
            return normalDaytimeTemperatureC(month) - 8.0;
        }

        function refresh(force) {
            // FileView loads asynchronously. Never let a caller start IP or
            // weather requests until the disk snapshot has been considered.
            if (!root.cacheLoadComplete) {
                return true;
            }
            if (loading) {
                root.pendingRefresh = true;
                return false;
            }
            const nowMs = Date.now();
            if (!force && root.lastFetchAttemptMs > 0 && (nowMs - root.lastFetchAttemptMs) < root.manualRefreshCooldownMs && plugin.hasValidData) {
                return false;
            }
            root.lastFetchAttemptMs = nowMs;

            if (!hasManualLocation && (latitude === 0.0 && longitude === 0.0)) {
                loading = true;
                status = "loading";
                const epoch = ++root.requestEpoch;
                const ipXhr = new XMLHttpRequest();
                ipXhr.open("GET", "https://ipwho.is/?fields=success,latitude,longitude,city");
                ipXhr.timeout = 10000;
                ipXhr.onreadystatechange = function () {
                    if (ipXhr.readyState !== XMLHttpRequest.DONE)
                        return;
                    // The backend is lease-gated and may be destroyed while
                    // the request is in flight; a destroyed context resolves
                    // `plugin` to null and any property access throws.
                    if (!plugin)
                        return;
                    if (epoch !== root.requestEpoch) {
                        if (plugin.loading)
                            plugin.loading = false;
                        if (root.pendingRefresh) {
                            root.pendingRefresh = false;
                            plugin.refresh(true);
                        }
                        return;
                    }
                    try {
                        if (ipXhr.status === 200) {
                            const data = JSON.parse(ipXhr.responseText);
                            if (data && data.success && isFinite(data.latitude) && isFinite(data.longitude)) {
                                if (!plugin.hasValidData || WeatherVisuals.movedEnough(plugin.latitude, plugin.longitude, data.latitude, data.longitude)) {
                                    plugin.latitude = data.latitude;
                                    plugin.longitude = data.longitude;
                                }
                                if (!plugin.locationName && data.city) {
                                    plugin.locationName = data.city;
                                    root.recordCityName(data.latitude, data.longitude, data.city);
                                }
                                plugin.locationSource = "auto";
                                plugin.fetchWeather();
                                return;
                            }
                        }
                    } catch (e) {
                        plugin.errorMessage = String(e);
                    }
                    plugin.loading = false;
                    plugin.status = plugin.hasValidData ? "stale" : "error";
                    root.scheduleRetry();
                    if (root.pendingRefresh) {
                        root.pendingRefresh = false;
                        plugin.refresh(true);
                    }
                };
                ipXhr.send();
                return true;
            }

            fetchWeather();
            return true;
        }

        function fetchWeather() {
            const reqLat = latitude;
            const reqLon = longitude;
            const reqKey = root.locationKey(reqLat, reqLon);
            const epoch = ++root.requestEpoch;
            root.cacheGuardLocation(reqLat, reqLon);
            loading = true;
            status = "loading";

            const forecastUrl = "https://api.open-meteo.com/v1/forecast?latitude=" + reqLat + "&longitude=" + reqLon + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,dew_point_2m,is_day,precipitation,rain,showers,snowfall,weather_code,cloud_cover,surface_pressure,wind_speed_10m,wind_direction_10m,wind_gusts_10m,uv_index" + "&hourly=temperature_2m,relative_humidity_2m,dew_point_2m,apparent_temperature,precipitation_probability,precipitation,rain,showers,snowfall,weather_code,surface_pressure,cloud_cover,visibility,wind_speed_10m,wind_direction_10m,wind_gusts_10m,uv_index,is_day" + "&daily=weather_code,temperature_2m_max,temperature_2m_min,apparent_temperature_max,apparent_temperature_min,sunrise,sunset,precipitation_sum,rain_sum,showers_sum,snowfall_sum,precipitation_probability_max,wind_speed_10m_max,wind_gusts_10m_max,wind_direction_10m_dominant,uv_index_max,sunshine_duration" + "&timezone=auto&past_days=1";

            const airUrl = "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=" + reqLat + "&longitude=" + reqLon + "&current=pm10,pm2_5,carbon_monoxide,nitrogen_dioxide,sulphur_dioxide,ozone,us_aqi" + "&hourly=pm10,pm2_5,carbon_monoxide,nitrogen_dioxide,sulphur_dioxide,ozone,us_aqi" + "&timezone=auto&past_days=1";

            // 1. Fetch main forecast
            const xhr = new XMLHttpRequest();
            xhr.open("GET", forecastUrl);
            xhr.timeout = 15000;
            xhr.onreadystatechange = function () {
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    return;
                if (!plugin) // destroyed mid-flight (lease teardown)
                    return;
                if (epoch !== root.requestEpoch) {
                    if (plugin.loading)
                        plugin.loading = false;
                    if (root.pendingRefresh) {
                        root.pendingRefresh = false;
                        plugin.refresh();
                    }
                    return;
                }
                plugin.loading = false;
                if (xhr.status === 200) {
                    try {
                        const res = JSON.parse(xhr.responseText);
                        if (res && res.current) {
                            plugin.cachedForecastData = res;
                            root.forecastLocationKey = reqKey;
                            root.cacheRestored = false;
                            root.resetBackoffAndJitterTimer();
                            cacheSaveTimer.restart();
                            plugin.processData(plugin.cachedForecastData, plugin.cachedAirData);
                        } else {
                            plugin.errorMessage = I18n.tr("Update failed");
                            plugin.status = plugin.hasValidData ? "stale" : "error";
                            root.scheduleRetry();
                        }
                    } catch (e) {
                        plugin.errorMessage = String(e);
                        plugin.status = plugin.hasValidData ? "stale" : "error";
                        root.scheduleRetry();
                    }
                } else {
                    plugin.status = plugin.hasValidData ? "stale" : "error";
                    root.scheduleRetry();
                }
                if (root.pendingRefresh) {
                    root.pendingRefresh = false;
                    plugin.refresh(true);
                }
            };
            xhr.send();

            // 2. Fetch air quality asynchronously
            const airXhr = new XMLHttpRequest();
            airXhr.open("GET", airUrl);
            airXhr.timeout = 15000;
            airXhr.onreadystatechange = function () {
                if (airXhr.readyState !== XMLHttpRequest.DONE)
                    return;
                if (!plugin) // destroyed mid-flight (lease teardown)
                    return;
                if (epoch !== root.requestEpoch)
                    return;
                if (airXhr.status === 200) {
                    try {
                        const airRes = JSON.parse(airXhr.responseText);
                        if (airRes) {
                            plugin.cachedAirData = airRes;
                            root.forecastLocationKey = reqKey;
                            cacheSaveTimer.restart();
                            if (plugin.cachedForecastData) {
                                plugin.processData(plugin.cachedForecastData, plugin.cachedAirData);
                            }
                        }
                    } catch (e) {
                        // Air quality failure does not invalidate base forecast
                    }
                }
            };
            airXhr.send();
        }

        function processData(forecast, airQuality) {
            const data = WeatherData.processData(forecast, airQuality, {
                latitude: plugin.latitude,
                longitude: plugin.longitude,
                nowMs: Date.now(),
                previousAirQuality: currentAirQuality,
                previousVisibilityM: currentVisibilityM,
                weatherCodeToText: weatherCodeToText,
                weatherCodeToIcon: weatherCodeToIcon,
                calculateMoonPhaseAngle: calculateMoonPhaseAngle,
                calculateMoonTimes: calculateMoonTimes
            });
            if (!data)
                return;
            const cur = data.current;
            currentTemperatureC = cur.temperatureC;
            currentFeelsLikeC = cur.feelsLikeC;
            currentRelativeHumidity = cur.relativeHumidity;
            currentDewPointC = cur.dewPointC;
            currentWeatherCode = cur.weatherCode;
            currentWeatherText = cur.weatherText;
            currentIconName = cur.iconName;
            currentCloudCover = cur.cloudCover;
            currentPressureHpa = cur.pressureHpa;
            currentWindSpeedMs = cur.windSpeedMs;
            currentWindDirection = cur.windDirection;
            currentWindGustsMs = cur.windGustsMs;
            currentUvIndex = cur.uvIndex;
            lastUpdated = data.lastUpdated;
            hasValidData = true;
            status = data.status;
            errorMessage = "";
            currentAirQuality = data.airQuality;
            currentVisibilityM = data.visibilityM;
            hourlyForecast = makeForecastModel(data.hourly);
            dailyForecast = makeForecastModel(data.daily);
            dailyTrendForecast = makeForecastModel(data.dailyTrend);
            dataChanged();
        }
    }

    Timer {
        id: refreshTimer
        interval: 900000 // 15 mins
        repeat: true
        running: false
        onTriggered: root.backend.refresh()
    }

    // Disk cache: the last successful response is kept under the XDG cache
    // dir so a cold start paints immediately, then refreshes in the background.
    // Raw forecast/air payloads are stored; restore replays processData.
    readonly property string cacheDir: Paths.cacheHome + "/weather"
    readonly property string cachePath: cacheDir + "/weather-cache.json"
    readonly property double cacheMaxAgeMs: 6 * 3600 * 1000
    property bool cacheDirReady: false
    property bool cacheLoadComplete: false
    property bool cacheRestored: false
    property string cachedKey: ""
    property string forecastLocationKey: ""
    property int requestEpoch: 0
    property int searchEpoch: 0
    property bool pendingRefresh: false
    property string pendingCacheText: ""
    property var cachedCities: ({})
    property double lastFetchAttemptMs: 0
    readonly property int manualRefreshCooldownMs: 15000
    readonly property int basePollIntervalMs: 900000
    readonly property int pollJitterMs: 7500
    readonly property int maxShortRetries: 3
    readonly property int shortRetryDelayMs: 30000
    readonly property int maxPersistentRetryDelayMs: 300000
    property int shortRetryCount: 0
    property int persistentRetryCount: 0

    function nextPollIntervalMs() {
        const offset = Math.round((Math.random() * 2 - 1) * root.pollJitterMs);
        return Math.max(60000, root.basePollIntervalMs + offset);
    }

    function resetBackoffAndJitterTimer() {
        root.shortRetryCount = 0;
        root.persistentRetryCount = 0;
        retryTimer.stop();
        refreshTimer.interval = root.nextPollIntervalMs();
        if (root.cacheLoadComplete)
            refreshTimer.restart();
    }

    function nextRetryDelayMs() {
        if (root.shortRetryCount < root.maxShortRetries)
            return root.shortRetryDelayMs;
        return Math.min(root.maxPersistentRetryDelayMs, 60000 * Math.pow(2, root.persistentRetryCount));
    }

    function scheduleRetry() {
        const delay = root.nextRetryDelayMs();
        if (root.shortRetryCount < root.maxShortRetries)
            root.shortRetryCount += 1;
        else
            root.persistentRetryCount += 1;
        retryTimer.interval = delay;
        retryTimer.restart();
    }

    function recordCityName(lat, lon, name) {
        const clean = String(name || "").trim();
        if (clean === "" || !isFinite(lat) || !isFinite(lon))
            return;
        const key = root.locationKey(lat, lon);
        if (root.cachedCities[key] === clean)
            return;
        const next = Object.assign({}, root.cachedCities);
        next[key] = clean;
        root.cachedCities = next;
    }

    function syncManualLocationFromPreferences() {
        if (!UiPreferences.preferencesReady)
            return false;
        if (UiPreferences.weatherLocationMode === "manual") {
            const lat = Number(UiPreferences.weatherManualLatitude);
            const lon = Number(UiPreferences.weatherManualLongitude);
            const name = String(UiPreferences.weatherManualLocationName || "").trim();
            if (isFinite(lat) && isFinite(lon) && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180) {
                const same = plugin.hasManualLocation && Math.abs(plugin.latitude - lat) < 1e-6 && Math.abs(plugin.longitude - lon) < 1e-6 && plugin.locationName === name;
                if (!same) {
                    plugin.hasManualLocation = true;
                    plugin.locationSource = "manual";
                    plugin.latitude = lat;
                    plugin.longitude = lon;
                    plugin.locationName = name || (lat.toFixed(4) + ", " + lon.toFixed(4));
                    root.cacheGuardLocation(lat, lon);
                    if (root.cacheLoadComplete)
                        plugin.refresh(true);
                    return true;
                }
            }
        }
        return false;
    }

    Timer {
        id: retryTimer
        interval: 30000
        repeat: false
        onTriggered: root.backend.refresh(true)
    }

    Connections {
        target: UiPreferences
        function onPreferencesReadyChanged() {
            if (UiPreferences.preferencesReady)
                root.syncManualLocationFromPreferences();
        }
    }

    Component.onCompleted: {
        root.syncManualLocationFromPreferences();
    }

    function locationKey(lat, lon) {
        return WeatherCache.locationKey(lat, lon);
    }

    // Schema 1 caches written before exact coordinates were recorded contain
    // only the rounded key. Keep those readable while preferring exact coords.
    function cacheCoordinates(data) {
        return WeatherCache.cacheCoordinates(data);
    }

    // Returns a validated payload, or null for corrupt / wrong version / expired.
    function decodeCache(text, nowMs) {
        return WeatherCache.decodeCache(text, nowMs, root.cacheMaxAgeMs);
    }

    function restoreCache(text) {
        if (plugin.hasValidData)
            return;
        const data = root.decodeCache(text, Date.now());
        if (!data)
            return;
        const coordinates = root.cacheCoordinates(data);
        if (!coordinates)
            return;
        if (data.cities && typeof data.cities === "object")
            root.cachedCities = Object.assign({}, data.cities, root.cachedCities);
        if (plugin.hasManualLocation) {
            if (root.locationKey(plugin.latitude, plugin.longitude) !== data.locationKey)
                return;
        } else if (plugin.latitude === 0.0 && plugin.longitude === 0.0) {
            // Automatic location has not run yet. Restore the cached location
            // before rendering and refreshing, avoiding an IP lookup race.
            plugin.latitude = coordinates.latitude;
            plugin.longitude = coordinates.longitude;
            plugin.locationSource = "cache";
            if (!plugin.locationName && root.cachedCities && root.cachedCities[data.locationKey])
                plugin.locationName = root.cachedCities[data.locationKey];
        } else if (root.locationKey(plugin.latitude, plugin.longitude) !== data.locationKey) {
            return;
        }
        const air = (data.air && typeof data.air === "object") ? data.air : null;
        try {
            plugin.cachedForecastData = data.forecast;
            plugin.cachedAirData = air;
            plugin.processData(data.forecast, air);
        } catch (e) {
            plugin.hasValidData = false;
            plugin.cachedForecastData = null;
            plugin.cachedAirData = null;
            return;
        }
        plugin.lastUpdated = new Date(data.savedAt).toISOString();
        plugin.status = plugin.loading ? "loading" : "stale";
        root.cachedKey = data.locationKey;
        root.forecastLocationKey = data.locationKey;
        root.cacheRestored = true;
    }

    // FileView completion is the startup barrier: restore (if possible), then
    // arm periodic refresh and permit all explicit/network refresh requests.
    function finishCacheLoad(text, loaded) {
        if (root.cacheLoadComplete)
            return false;
        if (loaded)
            root.restoreCache(text);
        root.cacheLoadComplete = true;
        refreshTimer.start();
        plugin.refresh();
        return true;
    }

    // Location changed under restored data: drop it instead of showing another place.
    function cacheGuardLocation(lat, lon) {
        const key = root.locationKey(lat, lon);
        if (root.forecastLocationKey !== "" && key === root.forecastLocationKey)
            return;
        if (root.cacheRestored && key === root.cachedKey)
            return;
        if (!root.cacheRestored && !plugin.hasValidData)
            return;
        root.cacheRestored = false;
        root.cachedKey = "";
        root.forecastLocationKey = "";
        plugin.hasValidData = false;
        plugin.cachedForecastData = null;
        plugin.cachedAirData = null;
        plugin.currentAirQuality = null;
        plugin.hourlyForecast = plugin.makeForecastModel([]);
        plugin.dailyForecast = plugin.makeForecastModel([]);
        plugin.dailyTrendForecast = plugin.makeForecastModel([]);
        plugin.dataChanged();
    }

    function writeCache() {
        const key = root.locationKey(plugin.latitude, plugin.longitude);
        if (!plugin.hasValidData || !plugin.cachedForecastData || root.cacheRestored || root.forecastLocationKey !== key)
            return;
        const text = WeatherCache.encodeCache(Date.now(), key, plugin.latitude, plugin.longitude, plugin.cachedForecastData, plugin.cachedAirData, root.cachedCities);
        if (!root.cacheDirReady) {
            root.pendingCacheText = text;
            if (!ensureCacheDir.running)
                ensureCacheDir.running = true;
            return;
        }
        cacheFile.setText(text);
    }

    Timer {
        id: cacheSaveTimer
        interval: 1500
        repeat: false
        onTriggered: root.writeCache()
    }

    Process {
        id: ensureCacheDir
        command: ["mkdir", "-p", root.cacheDir]
        onExited: exitCode => {
            if (exitCode !== 0) {
                console.warn("[WeatherBackend] cache directory unavailable; running without disk cache");
                root.pendingCacheText = "";
                return;
            }
            root.cacheDirReady = true;
            if (root.pendingCacheText !== "") {
                const text = root.pendingCacheText;
                root.pendingCacheText = "";
                cacheFile.setText(text);
            }
        }
    }

    FileView {
        id: cacheFile
        path: root.cachePath
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.finishCacheLoad(cacheFile.text(), true)
        onLoadFailed: error => {
            // Missing or unreadable cache is a normal cold start.
            root.finishCacheLoad("", false);
        }
        onSaveFailed: error => console.warn("[WeatherBackend] cache save failed:", error)
    }

    Component.onDestruction: {
        root.searchEpoch += 1;
        root.requestEpoch += 1;
        refreshTimer.stop();
        retryTimer.stop();
        cacheSaveTimer.stop();
        ensureCacheDir.running = false;
    }
}
