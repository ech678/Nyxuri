.pragma library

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

function calculateMoonPhaseAngle(date, sunCalc) {
    try {
        const illum = sunCalc.getMoonIllumination(date);
        if (illum && typeof illum.phase === "number" && isFinite(illum.phase))
            return Math.round(illum.phase * 360) % 360;
    } catch (e) {}
    const knownNewMoon = new Date(Date.UTC(2000, 0, 6, 18, 14, 0));
    const diffDays = (date.getTime() - knownNewMoon.getTime()) / (1000 * 60 * 60 * 24);
    const lunations = diffDays / 29.53058867;
    const fraction = lunations - Math.floor(lunations);
    return Math.round(fraction * 360) % 360;
}

function calculateMoonTimes(dayStartEpoch, lat, lon, sunCalc) {
    if (!dayStartEpoch || !isFinite(dayStartEpoch) || !isFinite(lat) || !isFinite(lon))
        return {
            moonrise: 0,
            moonset: 0
        };
    let moonrise = 0;
    let moonset = 0;
    const stepSec = 1800;
    let prevAlt = sunCalc.getMoonPosition(new Date(dayStartEpoch * 1000), lat, lon).altitude;
    for (let offset = stepSec; offset <= 86400; offset += stepSec) {
        const t = dayStartEpoch + offset;
        const alt = sunCalc.getMoonPosition(new Date(t * 1000), lat, lon).altitude;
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
