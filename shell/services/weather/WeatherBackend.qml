pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.commons.i18n
import qs.services
import "../../commons/WeatherVisuals.js" as WeatherVisuals
import "../../commons/SunCalc.js" as SunCalc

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
            const list = arr ? arr.slice() : [];
            const countFn = function () {
                return list.length;
            };
            countFn.valueOf = function () {
                return list.length;
            };
            countFn.toString = function () {
                return String(list.length);
            };
            list.count = countFn;
            list.get = function (index) {
                return (index >= 0 && index < list.length) ? list[index] : ({});
            };
            return list;
        }

        function numOrFallback(value, fallback) {
            return (typeof value === "number" && isFinite(value)) ? value : fallback;
        }

        function calculateMoonPhaseAngle(date) {
            try {
                const illum = SunCalc.getMoonIllumination(date);
                if (illum && typeof illum.phase === "number" && isFinite(illum.phase))
                    return Math.round(illum.phase * 360) % 360;
            } catch (e) {}
            const knownNewMoon = new Date(Date.UTC(2000, 0, 6, 18, 14, 0));
            const diffDays = (date.getTime() - knownNewMoon.getTime()) / (1000 * 60 * 60 * 24);
            const lunations = diffDays / 29.53058867;
            const fraction = lunations - Math.floor(lunations);
            return Math.round(fraction * 360) % 360;
        }

        // Scans 30-minute samples across the local day for moon altitude horizon crossings.
        function calculateMoonTimes(dayStartEpoch, lat, lon) {
            if (!dayStartEpoch || !isFinite(dayStartEpoch) || !isFinite(lat) || !isFinite(lon))
                return {
                    moonrise: 0,
                    moonset: 0
                };
            let moonrise = 0;
            let moonset = 0;
            const stepSec = 1800;
            let prevAlt = SunCalc.getMoonPosition(new Date(dayStartEpoch * 1000), lat, lon).altitude;
            for (let offset = stepSec; offset <= 86400; offset += stepSec) {
                const t = dayStartEpoch + offset;
                const alt = SunCalc.getMoonPosition(new Date(t * 1000), lat, lon).altitude;
                if (prevAlt < 0 && alt >= 0 && moonrise === 0) {
                    const frac = (0 - prevAlt) / Math.max(1e-6, alt - prevAlt);
                    moonrise = Math.floor(t - stepSec + frac * stepSec);
                } else if (prevAlt >= 0 && alt < 0 && moonset === 0) {
                    const frac = (0 - prevAlt) / Math.min(-1e-6, alt - prevAlt);
                    moonset = Math.floor(t - stepSec + frac * stepSec);
                }
                if (moonrise !== 0 && moonset !== 0)
                    break;
                prevAlt = alt;
            }
            return {
                moonrise: moonrise,
                moonset: moonset
            };
        }

        function formatAirQuality(source, index) {
            if (!source)
                return null;
            let pm25Val = NaN, pm10Val = NaN, no2Val = NaN, o3Val = NaN, aqiVal = NaN;
            if (index !== undefined && index !== null) {
                pm25Val = (source.pm2_5 && source.pm2_5[index] !== undefined) ? source.pm2_5[index] : NaN;
                pm10Val = (source.pm10 && source.pm10[index] !== undefined) ? source.pm10[index] : NaN;
                no2Val = (source.nitrogen_dioxide && source.nitrogen_dioxide[index] !== undefined) ? source.nitrogen_dioxide[index] : NaN;
                o3Val = (source.ozone && source.ozone[index] !== undefined) ? source.ozone[index] : NaN;
                aqiVal = (source.us_aqi && source.us_aqi[index] !== undefined) ? source.us_aqi[index] : NaN;
            } else {
                pm25Val = source.pm2_5 !== undefined ? source.pm2_5 : NaN;
                pm10Val = source.pm10 !== undefined ? source.pm10 : NaN;
                no2Val = source.nitrogen_dioxide !== undefined ? source.nitrogen_dioxide : NaN;
                o3Val = source.ozone !== undefined ? source.ozone : NaN;
                aqiVal = source.us_aqi !== undefined ? source.us_aqi : NaN;
            }
            return {
                pm25: pm25Val,
                pm10: pm10Val,
                nitrogenDioxide: no2Val,
                ozone: o3Val,
                aqi: aqiVal
            };
        }

        function weatherCodeToText(code) {
            switch (code) {
            case 0:
                return I18n.tr("Clear sky");
            case 1:
                return I18n.tr("Mainly clear");
            case 2:
                return I18n.tr("Partly cloudy");
            case 3:
                return I18n.tr("Overcast");
            case 45:
            case 48:
                return I18n.tr("Fog");
            case 51:
            case 53:
            case 55:
                return I18n.tr("Drizzle");
            case 56:
            case 57:
                return I18n.tr("Freezing drizzle");
            case 61:
            case 63:
            case 65:
                return I18n.tr("Rain");
            case 66:
            case 67:
                return I18n.tr("Freezing rain");
            case 71:
            case 73:
            case 75:
                return I18n.tr("Snow");
            case 77:
                return I18n.tr("Snow grains");
            case 80:
            case 81:
            case 82:
                return I18n.tr("Rain showers");
            case 85:
            case 86:
                return I18n.tr("Snow showers");
            case 95:
                return I18n.tr("Thunderstorm");
            case 96:
            case 99:
                return I18n.tr("Thunderstorm with hail");
            default:
                return I18n.tr("Cloudy");
            }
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
            if (!forecast || !forecast.current)
                return;

            const cur = forecast.current;
            const isNight = cur.is_day === 0;
            const offsetSec = Number(forecast.utc_offset_seconds) || 0;
            const parseLocalEpoch = value => {
                if (typeof value === "number" && isFinite(value))
                    return Math.floor(value);
                const text = String(value || "").trim();
                if (text === "")
                    return 0;
                if (/(?:[zZ]|[+-]\d\d:\d\d)$/.test(text))
                    return Math.floor(Date.parse(text) / 1000) || 0;
                return Math.floor(Date.parse(text + "Z") / 1000 - offsetSec) || 0;
            };
            const localDateKey = epochSec => new Date((epochSec + offsetSec) * 1000).toISOString().slice(0, 10);

            currentTemperatureC = numOrFallback(cur.temperature_2m, 0.0);
            currentFeelsLikeC = numOrFallback(cur.apparent_temperature, currentTemperatureC);
            currentRelativeHumidity = numOrFallback(cur.relative_humidity_2m, 0.0);
            currentDewPointC = numOrFallback(cur.dew_point_2m, currentTemperatureC - ((100.0 - currentRelativeHumidity) / 5.0));
            currentWeatherCode = Math.round(numOrFallback(cur.weather_code, 0));
            currentWeatherText = weatherCodeToText(currentWeatherCode);
            currentIconName = weatherCodeToIcon(currentWeatherCode, isNight);
            currentCloudCover = numOrFallback(cur.cloud_cover, 0.0) / 100.0;
            currentPressureHpa = numOrFallback(cur.surface_pressure, 1013.25);
            currentWindSpeedMs = numOrFallback(cur.wind_speed_10m, 0.0) / 3.6;
            currentWindDirection = numOrFallback(cur.wind_direction_10m, 0.0);
            currentWindGustsMs = numOrFallback(cur.wind_gusts_10m, 0.0) / 3.6;
            currentUvIndex = numOrFallback(cur.uv_index, 0.0);
            lastUpdated = new Date().toISOString();
            hasValidData = true;
            status = airQuality ? "fresh" : "partial";
            errorMessage = "";

            // Parse air quality mapping
            const airHourlyMap = {};
            const dailyAirMap = {};
            if (airQuality) {
                if (airQuality.current) {
                    currentAirQuality = formatAirQuality(airQuality.current);
                }
                if (airQuality.hourly && airQuality.hourly.time) {
                    const aTimes = airQuality.hourly.time;
                    for (let ai = 0; ai < aTimes.length; ++ai) {
                        const aTimeStr = aTimes[ai];
                        const aItem = formatAirQuality(airQuality.hourly, ai);
                        airHourlyMap[aTimeStr] = aItem;
                        const dateKey = aTimeStr.split("T")[0];
                        if (!dailyAirMap[dateKey])
                            dailyAirMap[dateKey] = [];
                        dailyAirMap[dateKey].push(aItem);
                    }
                }
            }

            // Parse hourly forecast
            const hourlyList = [];
            if (forecast.hourly && forecast.hourly.time) {
                const hTimes = forecast.hourly.time;
                const nowSec = Math.floor(Date.now() / 1000);
                const maxHours = Math.min(hTimes.length, 72);
                for (let hi = 0; hi < maxHours; ++hi) {
                    const timeStr = hTimes[hi];
                    const timeSec = parseLocalEpoch(timeStr);
                    if (timeSec <= nowSec - 3600 && hi < maxHours - 24)
                        continue;

                    const code = (forecast.hourly.weather_code && forecast.hourly.weather_code[hi] !== undefined) ? forecast.hourly.weather_code[hi] : 0;
                    const isDay = (forecast.hourly.is_day && forecast.hourly.is_day[hi] !== undefined) ? (forecast.hourly.is_day[hi] === 1) : true;
                    const airItem = airHourlyMap[timeStr] || {
                        pm25: NaN,
                        pm10: NaN,
                        nitrogenDioxide: NaN,
                        ozone: NaN,
                        aqi: NaN
                    };

                    const hItem = {
                        time: timeSec,
                        temperatureC: (forecast.hourly.temperature_2m && forecast.hourly.temperature_2m[hi] !== undefined) ? forecast.hourly.temperature_2m[hi] : 0.0,
                        feelsLikeC: (forecast.hourly.apparent_temperature && forecast.hourly.apparent_temperature[hi] !== undefined) ? forecast.hourly.apparent_temperature[hi] : 0.0,
                        sourceFeelsLikeC: (forecast.hourly.apparent_temperature && forecast.hourly.apparent_temperature[hi] !== undefined) ? forecast.hourly.apparent_temperature[hi] : 0.0,
                        weatherCode: code,
                        weatherText: weatherCodeToText(code),
                        iconName: weatherCodeToIcon(code, !isDay),
                        windSpeedMs: ((forecast.hourly.wind_speed_10m && forecast.hourly.wind_speed_10m[hi]) || 0.0) / 3.6,
                        windDirection: (forecast.hourly.wind_direction_10m && forecast.hourly.wind_direction_10m[hi]) || 0.0,
                        windGustsMs: ((forecast.hourly.wind_gusts_10m && forecast.hourly.wind_gusts_10m[hi]) || 0.0) / 3.6,
                        uvIndex: (forecast.hourly.uv_index && forecast.hourly.uv_index[hi] !== undefined) ? forecast.hourly.uv_index[hi] : 0.0,
                        isDaylight: isDay,
                        relativeHumidity: (forecast.hourly.relative_humidity_2m && forecast.hourly.relative_humidity_2m[hi] !== undefined) ? forecast.hourly.relative_humidity_2m[hi] : 0.0,
                        dewPointC: (forecast.hourly.dew_point_2m && forecast.hourly.dew_point_2m[hi] !== undefined) ? forecast.hourly.dew_point_2m[hi] : 0.0,
                        pressureHpa: (forecast.hourly.surface_pressure && forecast.hourly.surface_pressure[hi] !== undefined) ? forecast.hourly.surface_pressure[hi] : 1013.25,
                        cloudCover: (forecast.hourly.cloud_cover && forecast.hourly.cloud_cover[hi] !== undefined) ? (forecast.hourly.cloud_cover[hi] / 100.0) : 0.0,
                        visibilityM: (forecast.hourly.visibility && forecast.hourly.visibility[hi] !== undefined) ? forecast.hourly.visibility[hi] : 10000.0,
                        precipitationProbability: (forecast.hourly.precipitation_probability && forecast.hourly.precipitation_probability[hi] !== undefined) ? forecast.hourly.precipitation_probability[hi] : 0.0,
                        precipitationMm: (forecast.hourly.precipitation && forecast.hourly.precipitation[hi] !== undefined) ? forecast.hourly.precipitation[hi] : 0.0,
                        rainMm: ((forecast.hourly.rain && forecast.hourly.rain[hi]) || 0.0) + ((forecast.hourly.showers && forecast.hourly.showers[hi]) || 0.0),
                        snowCm: (forecast.hourly.snowfall && forecast.hourly.snowfall[hi] !== undefined) ? forecast.hourly.snowfall[hi] : 0.0,
                        airQuality: airItem
                    };
                    hourlyList.push(hItem);
                }
            }
            hourlyForecast = makeForecastModel(hourlyList);
            if (hourlyList.length > 0 && hourlyList[0].visibilityM !== undefined) {
                currentVisibilityM = hourlyList[0].visibilityM;
            }
            if (!currentAirQuality && hourlyList.length > 0 && hourlyList[0].airQuality) {
                currentAirQuality = hourlyList[0].airQuality;
            }

            // Parse daily forecast & daily trend
            const dailyList = [];
            const dailyTrendList = [];
            if (forecast.daily && forecast.daily.time) {
                const dTimes = forecast.daily.time;
                const todayDateStr = localDateKey(Math.floor(Date.now() / 1000));

                for (let di = 0; di < dTimes.length; ++di) {
                    const dStr = dTimes[di];
                    const dayEpoch = parseLocalEpoch(dStr + "T00:00:00");
                    const dayLabelEpoch = Math.floor(Date.parse(dStr + "T00:00:00") / 1000) || dayEpoch;
                    const sunriseEpoch = (forecast.daily.sunrise && forecast.daily.sunrise[di]) ? parseLocalEpoch(forecast.daily.sunrise[di]) : 0;
                    const sunsetEpoch = (forecast.daily.sunset && forecast.daily.sunset[di]) ? parseLocalEpoch(forecast.daily.sunset[di]) : 0;

                    const dDate = new Date(dayEpoch * 1000);
                    const phaseAngle = calculateMoonPhaseAngle(dDate);
                    const moonTimes = calculateMoonTimes(dayEpoch, plugin.latitude, plugin.longitude);

                    let dayAir = {
                        pm25: NaN,
                        pm10: NaN,
                        nitrogenDioxide: NaN,
                        ozone: NaN,
                        aqi: NaN
                    };
                    const airSamples = dailyAirMap[dStr];
                    if (airSamples && airSamples.length > 0) {
                        let sumPm25 = 0, sumPm10 = 0, sumNo2 = 0, sumO3 = 0, sumAqi = 0;
                        let countPm25 = 0, countPm10 = 0, countNo2 = 0, countO3 = 0, countAqi = 0;
                        for (let si = 0; si < airSamples.length; ++si) {
                            const s = airSamples[si];
                            if (!isNaN(s.pm25)) {
                                sumPm25 += s.pm25;
                                countPm25++;
                            }
                            if (!isNaN(s.pm10)) {
                                sumPm10 += s.pm10;
                                countPm10++;
                            }
                            if (!isNaN(s.nitrogenDioxide)) {
                                sumNo2 += s.nitrogenDioxide;
                                countNo2++;
                            }
                            if (!isNaN(s.ozone)) {
                                sumO3 += s.ozone;
                                countO3++;
                            }
                            if (!isNaN(s.aqi)) {
                                sumAqi += s.aqi;
                                countAqi++;
                            }
                        }
                        dayAir = {
                            pm25: countPm25 > 0 ? (sumPm25 / countPm25) : NaN,
                            pm10: countPm10 > 0 ? (sumPm10 / countPm10) : NaN,
                            nitrogenDioxide: countNo2 > 0 ? (sumNo2 / countNo2) : NaN,
                            ozone: countO3 > 0 ? (sumO3 / countO3) : NaN,
                            aqi: countAqi > 0 ? (sumAqi / countAqi) : NaN
                        };
                    }

                    const code = (forecast.daily.weather_code && forecast.daily.weather_code[di] !== undefined) ? forecast.daily.weather_code[di] : 0;
                    const maxTemp = (forecast.daily.temperature_2m_max && forecast.daily.temperature_2m_max[di] !== undefined) ? forecast.daily.temperature_2m_max[di] : 0.0;
                    const minTemp = (forecast.daily.temperature_2m_min && forecast.daily.temperature_2m_min[di] !== undefined) ? forecast.daily.temperature_2m_min[di] : 0.0;
                    const maxAppTemp = (forecast.daily.apparent_temperature_max && forecast.daily.apparent_temperature_max[di] !== undefined) ? forecast.daily.apparent_temperature_max[di] : maxTemp;
                    const minAppTemp = (forecast.daily.apparent_temperature_min && forecast.daily.apparent_temperature_min[di] !== undefined) ? forecast.daily.apparent_temperature_min[di] : minTemp;
                    const precipSum = (forecast.daily.precipitation_sum && forecast.daily.precipitation_sum[di] !== undefined) ? forecast.daily.precipitation_sum[di] : 0.0;
                    const rainSum = (forecast.daily.rain_sum && forecast.daily.rain_sum[di] !== undefined) ? forecast.daily.rain_sum[di] : 0.0;
                    const snowSum = (forecast.daily.snowfall_sum && forecast.daily.snowfall_sum[di] !== undefined) ? forecast.daily.snowfall_sum[di] : 0.0;
                    const popMax = (forecast.daily.precipitation_probability_max && forecast.daily.precipitation_probability_max[di] !== undefined) ? forecast.daily.precipitation_probability_max[di] : 0.0;
                    const windSpeedMax = ((forecast.daily.wind_speed_10m_max && forecast.daily.wind_speed_10m_max[di]) || 0.0) / 3.6;
                    const windDirDom = (forecast.daily.wind_direction_10m_dominant && forecast.daily.wind_direction_10m_dominant[di]) || 0.0;
                    const windGustsMax = ((forecast.daily.wind_gusts_10m_max && forecast.daily.wind_gusts_10m_max[di]) || 0.0) / 3.6;
                    const uvMax = (forecast.daily.uv_index_max && forecast.daily.uv_index_max[di] !== undefined) ? forecast.daily.uv_index_max[di] : 0.0;
                    const sunshineS = (forecast.daily.sunshine_duration && forecast.daily.sunshine_duration[di] !== undefined) ? forecast.daily.sunshine_duration[di] : 0.0;

                    const dayPart = {
                        temperatureC: maxTemp,
                        feelsLikeC: maxAppTemp,
                        weatherCode: code,
                        weatherText: weatherCodeToText(code),
                        iconName: weatherCodeToIcon(code, false),
                        precipitationMm: precipSum * 0.6,
                        rainMm: rainSum * 0.6,
                        snowCm: snowSum * 0.6,
                        precipitationProbability: popMax,
                        windSpeedMs: windSpeedMax,
                        windDirection: windDirDom,
                        windGustsMs: windGustsMax
                    };

                    const nightPart = {
                        temperatureC: minTemp,
                        feelsLikeC: minAppTemp,
                        weatherCode: code,
                        weatherText: weatherCodeToText(code),
                        iconName: weatherCodeToIcon(code, true),
                        precipitationMm: precipSum * 0.4,
                        rainMm: rainSum * 0.4,
                        snowCm: snowSum * 0.4,
                        precipitationProbability: popMax * 0.8,
                        windSpeedMs: windSpeedMax * 0.8,
                        windDirection: windDirDom,
                        windGustsMs: windGustsMax * 0.8
                    };

                    const dayItem = {
                        time: dayLabelEpoch,
                        date: dStr,
                        weatherCode: code,
                        weatherText: weatherCodeToText(code),
                        iconName: weatherCodeToIcon(code, false),
                        temperatureMaxC: maxTemp,
                        temperatureMinC: minTemp,
                        apparentTemperatureMaxC: maxAppTemp,
                        apparentTemperatureMinC: minAppTemp,
                        precipitationMm: precipSum,
                        rainMm: rainSum,
                        snowCm: snowSum,
                        precipitationProbability: popMax,
                        uvIndexMax: uvMax,
                        sunshineDurationS: sunshineS,
                        sunrise: sunriseEpoch,
                        sunset: sunsetEpoch,
                        moonrise: moonTimes.moonrise,
                        moonset: moonTimes.moonset,
                        moonPhaseAngle: phaseAngle,
                        airQuality: dayAir,
                        day: dayPart,
                        night: nightPart
                    };

                    dailyTrendList.push(dayItem);
                    if (dStr >= todayDateStr) {
                        dailyList.push(dayItem);
                    }
                }
            }
            dailyForecast = makeForecastModel(dailyList);
            dailyTrendForecast = makeForecastModel(dailyTrendList);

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
        return Number(lat).toFixed(2) + "," + Number(lon).toFixed(2);
    }

    // Schema 1 caches written before exact coordinates were recorded contain
    // only the rounded key. Keep those readable while preferring exact coords.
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
        if (typeof latitude !== "number" || typeof longitude !== "number" || !isFinite(latitude) || !isFinite(longitude) || latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180 || root.locationKey(latitude, longitude) !== data.locationKey)
            return null;
        return {
            latitude: latitude,
            longitude: longitude
        };
    }

    // Returns a validated payload, or null for corrupt / wrong version / expired.
    function decodeCache(text, nowMs) {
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
        if (age < -300000 || age > root.cacheMaxAgeMs)
            return null;
        if (typeof data.locationKey !== "string" || data.locationKey === "" || !root.cacheCoordinates(data))
            return null;
        if (!data.forecast || typeof data.forecast !== "object" || !data.forecast.current)
            return null;
        return data;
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
        const text = JSON.stringify({
            schemaVersion: 1,
            savedAt: Date.now(),
            locationKey: key,
            latitude: plugin.latitude,
            longitude: plugin.longitude,
            forecast: plugin.cachedForecastData,
            air: plugin.cachedAirData,
            cities: root.cachedCities
        });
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
