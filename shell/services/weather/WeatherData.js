.pragma library

.import "WeatherMath.js" as WeatherMath

function processData(forecast, airQuality, env) {
    if (!forecast || !forecast.current)
        return null;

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
    const nowSec = Math.floor(env.nowMs / 1000);
    const currentTemperatureC = WeatherMath.numOrFallback(cur.temperature_2m, 0.0);
    const currentRelativeHumidity = WeatherMath.numOrFallback(cur.relative_humidity_2m, 0.0);
    const currentWeatherCode = Math.round(WeatherMath.numOrFallback(cur.weather_code, 0));
    let currentAirQuality = env.previousAirQuality;
    let currentVisibilityM = env.previousVisibilityM;

    const airHourlyMap = {};
    const dailyAirMap = {};
    if (airQuality) {
        if (airQuality.current)
            currentAirQuality = WeatherMath.formatAirQuality(airQuality.current);
        if (airQuality.hourly && airQuality.hourly.time) {
            const aTimes = airQuality.hourly.time;
            for (let ai = 0; ai < aTimes.length; ++ai) {
                const aTimeStr = aTimes[ai];
                const aItem = WeatherMath.formatAirQuality(airQuality.hourly, ai);
                airHourlyMap[aTimeStr] = aItem;
                const dateKey = aTimeStr.split("T")[0];
                if (!dailyAirMap[dateKey])
                    dailyAirMap[dateKey] = [];
                dailyAirMap[dateKey].push(aItem);
            }
        }
    }

    const hourlyList = [];
    if (forecast.hourly && forecast.hourly.time) {
        const hTimes = forecast.hourly.time;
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
            hourlyList.push({
                time: timeSec,
                temperatureC: (forecast.hourly.temperature_2m && forecast.hourly.temperature_2m[hi] !== undefined) ? forecast.hourly.temperature_2m[hi] : 0.0,
                feelsLikeC: (forecast.hourly.apparent_temperature && forecast.hourly.apparent_temperature[hi] !== undefined) ? forecast.hourly.apparent_temperature[hi] : 0.0,
                sourceFeelsLikeC: (forecast.hourly.apparent_temperature && forecast.hourly.apparent_temperature[hi] !== undefined) ? forecast.hourly.apparent_temperature[hi] : 0.0,
                weatherCode: code,
                weatherText: env.weatherCodeToText(code),
                iconName: env.weatherCodeToIcon(code, !isDay),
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
            });
        }
    }
    if (hourlyList.length > 0 && hourlyList[0].visibilityM !== undefined)
        currentVisibilityM = hourlyList[0].visibilityM;
    if (!currentAirQuality && hourlyList.length > 0 && hourlyList[0].airQuality)
        currentAirQuality = hourlyList[0].airQuality;

    const dailyList = [];
    const dailyTrendList = [];
    if (forecast.daily && forecast.daily.time) {
        const dTimes = forecast.daily.time;
        const todayDateStr = localDateKey(nowSec);
        for (let di = 0; di < dTimes.length; ++di) {
            const dStr = dTimes[di];
            const dayEpoch = parseLocalEpoch(dStr + "T00:00:00");
            const dayLabelEpoch = Math.floor(Date.parse(dStr + "T00:00:00") / 1000) || dayEpoch;
            const sunriseEpoch = (forecast.daily.sunrise && forecast.daily.sunrise[di]) ? parseLocalEpoch(forecast.daily.sunrise[di]) : 0;
            const sunsetEpoch = (forecast.daily.sunset && forecast.daily.sunset[di]) ? parseLocalEpoch(forecast.daily.sunset[di]) : 0;
            const dDate = new Date(dayEpoch * 1000);
            const phaseAngle = env.calculateMoonPhaseAngle(dDate);
            const moonTimes = env.calculateMoonTimes(dayEpoch, env.latitude, env.longitude);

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
                weatherText: env.weatherCodeToText(code),
                iconName: env.weatherCodeToIcon(code, false),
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
                weatherText: env.weatherCodeToText(code),
                iconName: env.weatherCodeToIcon(code, true),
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
                weatherText: env.weatherCodeToText(code),
                iconName: env.weatherCodeToIcon(code, false),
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

    return {
        current: {
            temperatureC: currentTemperatureC,
            feelsLikeC: WeatherMath.numOrFallback(cur.apparent_temperature, currentTemperatureC),
            relativeHumidity: currentRelativeHumidity,
            dewPointC: WeatherMath.numOrFallback(cur.dew_point_2m, currentTemperatureC - ((100.0 - currentRelativeHumidity) / 5.0)),
            weatherCode: currentWeatherCode,
            weatherText: env.weatherCodeToText(currentWeatherCode),
            iconName: env.weatherCodeToIcon(currentWeatherCode, isNight),
            cloudCover: WeatherMath.numOrFallback(cur.cloud_cover, 0.0) / 100.0,
            pressureHpa: WeatherMath.numOrFallback(cur.surface_pressure, 1013.25),
            windSpeedMs: WeatherMath.numOrFallback(cur.wind_speed_10m, 0.0) / 3.6,
            windDirection: WeatherMath.numOrFallback(cur.wind_direction_10m, 0.0),
            windGustsMs: WeatherMath.numOrFallback(cur.wind_gusts_10m, 0.0) / 3.6,
            uvIndex: WeatherMath.numOrFallback(cur.uv_index, 0.0)
        },
        airQuality: currentAirQuality,
        visibilityM: currentVisibilityM,
        hourly: hourlyList,
        daily: dailyList,
        dailyTrend: dailyTrendList,
        lastUpdated: new Date(env.nowMs).toISOString(),
        status: airQuality ? "fresh" : "partial"
    };
}

function currentSnapshot(source) {
    return {
        temperatureC: source.currentTemperatureC,
        feelsLikeC: source.currentFeelsLikeC,
        weatherCode: source.currentWeatherCode,
        weatherText: source.currentWeatherText,
        iconName: source.currentIconName,
        windSpeedMs: source.currentWindSpeedMs,
        windDirection: source.currentWindDirection,
        windGustsMs: source.currentWindGustsMs,
        humidity: source.currentRelativeHumidity,
        dewPointC: source.currentDewPointC,
        pressureHpa: source.currentPressureHpa,
        uvIndex: source.currentUvIndex,
        cloudCover: source.currentCloudCover,
        visibilityM: source.currentVisibilityM,
        isDaylight: (source.currentIconName.indexOf("night") < 0),
        airQuality: source.currentAirQuality
    };
}

function normalDaytimeTemperatureC(latitude, month) {
    const lat = latitude || 30.0;
    const isNorth = lat >= 0;
    const peakMonth = isNorth ? 7 : 1;
    const m = month || (new Date().getMonth() + 1);
    const diff = Math.abs(m - peakMonth);
    const rad = (diff / 6) * Math.PI;
    const base = Math.max(10, 30 - Math.abs(lat) * 0.3);
    const amplitude = Math.max(5, Math.abs(lat) * 0.25);
    return base + amplitude * Math.cos(rad);
}

function normalNighttimeTemperatureC(latitude, month) {
    return normalDaytimeTemperatureC(latitude, month) - 8.0;
}
