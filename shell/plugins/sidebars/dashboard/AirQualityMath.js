.pragma library

const THRESHOLDS = [0, 20, 50, 100, 150, 250];
const COLORS = ["#00e59b", "#ffc302", "#ff712b", "#f62a55", "#c72eaa", "#9930ff"];

function thresholds() {
    return THRESHOLDS.slice();
}

function levelIndex(aqi) {
    if (aqi === undefined || aqi === null || isNaN(aqi))
        return -1;
    for (let i = THRESHOLDS.length - 1; i >= 0; --i) {
        if (aqi >= THRESHOLDS[i])
            return i;
    }
    return -1;
}

function palette(level) {
    return COLORS[Math.max(0, Math.min(COLORS.length - 1, level >= 0 ? level : 0))];
}

function pollutantIndex(value, bounds) {
    if (value === undefined || value === null || isNaN(value))
        return NaN;
    for (let level = bounds.length - 1; level >= 0; --level) {
        if (value >= bounds[level]) {
            if (level < bounds.length - 1) {
                const bpLo = bounds[level];
                const bpHi = bounds[level + 1];
                const inLo = THRESHOLDS[level];
                const inHi = THRESHOLDS[level + 1];
                return Math.round((inHi - inLo) / (bpHi - bpLo) * (value - bpLo) + inLo);
            }
            return Math.round(value * THRESHOLDS[THRESHOLDS.length - 1] / bounds[bounds.length - 1]);
        }
    }
    return NaN;
}

function aqiValue(air) {
    if (!air)
        return NaN;
    const values = [
        pollutantIndex(air.ozone, [0, 50, 100, 160, 240, 480]),
        pollutantIndex(air.nitrogenDioxide, [0, 10, 25, 200, 400, 1000]),
        pollutantIndex(air.pm10, [0, 15, 45, 80, 160, 400]),
        pollutantIndex(air.pm25, [0, 5, 15, 30, 60, 150])
    ].filter(function (v) {
        return !isNaN(v);
    });
    return values.length === 0 ? NaN : Math.max.apply(Math, values);
}

function upperBound(highest) {
    if (highest === undefined || highest === null || isNaN(highest) || highest <= 0)
        return 100;
    if (highest <= 100)
        return 100;
    if (highest <= 150)
        return 150;
    if (highest <= 250)
        return 250;
    return Math.ceil(highest / 50) * 50;
}
