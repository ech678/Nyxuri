.pragma library

function finiteNumber(value) {
    return value !== undefined && value !== null && Number.isFinite(Number(value));
}

function modelCount(sourceModel) {
    if (!sourceModel)
        return 0;
    return typeof sourceModel.count === "function" ? sourceModel.count() : Number(sourceModel.count || 0);
}

function sourceCount(sourceModel, maxItems) {
    return Math.min(maxItems, modelCount(sourceModel));
}

function itemAt(sourceModel, index) {
    return sourceModel && sourceModel.get ? sourceModel.get(index) : ({});
}

function valueAt(map, key, fallback) {
    const value = map ? map[key] : undefined;
    return finiteNumber(value) ? Number(value) : fallback;
}

function normalTemperature(source, month, daytime) {
    if (!source || !source.normalsAvailable)
        return NaN;
    const value = daytime ? source.normalDaytimeTemperatureC(month) : source.normalNighttimeTemperatureC(month);
    return finiteNumber(value) ? Number(value) : NaN;
}

function forecastTemperatures(sourceModel, maxItems, daily) {
    const values = [];
    const count = sourceCount(sourceModel, maxItems);
    for (let i = 0; i < count; ++i) {
        const item = itemAt(sourceModel, i);
        if (!daily) {
            const temperature = valueAt(item, "temperatureC", NaN);
            if (!isNaN(temperature))
                values.push(temperature);
            continue;
        }
        const day = item.day || ({});
        const night = item.night || ({});
        const dayTemp = valueAt(day, "temperatureC", valueAt(item, "temperatureMaxC", NaN));
        const nightTemp = valueAt(night, "temperatureC", valueAt(item, "temperatureMinC", NaN));
        if (!isNaN(dayTemp))
            values.push(dayTemp);
        if (!isNaN(nightTemp))
            values.push(nightTemp);
    }
    return values;
}

function pointX(index, itemWidth) {
    return itemWidth * index + itemWidth / 2;
}

function chartY(value, minValue, maxValue, chartTop, chartBottom) {
    return chartBottom - (value - minValue) / (maxValue - minValue) * (chartBottom - chartTop);
}

function paddedRange(minimum, maximum, zeroBased) {
    if (!finiteNumber(minimum) || !finiteNumber(maximum))
        return [0, 1];
    if (zeroBased)
        return [0, Math.max(1, maximum * 1.12)];
    if (Math.abs(maximum - minimum) < 0.1)
        return [minimum - 1, maximum + 1];
    const padding = (maximum - minimum) * 0.2;
    return [minimum - padding, maximum + padding];
}

function rounded(value, digits) {
    if (!finiteNumber(value))
        return "--";
    const factor = Math.pow(10, digits);
    const roundedValue = Math.round(value * factor) / factor;
    return digits > 0 && Math.abs(roundedValue - Math.round(roundedValue)) >= 0.05 ? roundedValue.toFixed(digits) : Math.round(roundedValue).toString();
}

function formatSpeedValue(value) {
    if (!finiteNumber(value))
        return "--";
    const roundedValue = Math.round(value * 10) / 10;
    if (Math.abs(roundedValue - Math.round(roundedValue)) < 0.05)
        return Math.round(roundedValue).toString();
    return roundedValue.toFixed(1);
}

function beaufortLevel(speedMs) {
    if (!finiteNumber(speedMs) || speedMs < 0.3)
        return 0;
    if (speedMs < 1.6)
        return 1;
    if (speedMs < 3.4)
        return 2;
    if (speedMs < 5.5)
        return 3;
    if (speedMs < 8.0)
        return 4;
    if (speedMs < 10.8)
        return 5;
    if (speedMs < 13.9)
        return 6;
    if (speedMs < 17.2)
        return 7;
    if (speedMs < 20.8)
        return 8;
    if (speedMs < 24.5)
        return 9;
    if (speedMs < 28.5)
        return 10;
    if (speedMs < 32.7)
        return 11;
    return 12;
}

function windColor(speedMs) {
    const bf = beaufortLevel(speedMs);
    if (bf < 4)
        return "#72d572";
    if (bf < 6)
        return "#ffca28";
    if (bf < 8)
        return "#ffa726";
    if (bf < 10)
        return "#e52f35";
    if (bf < 12)
        return "#99004c";
    return "#7e0023";
}

function windUpperBound(highest) {
    if (!finiteNumber(highest) || highest <= 0)
        return 5;
    if (highest <= 5)
        return 5;
    if (highest <= 8)
        return 8;
    if (highest <= 12)
        return 12;
    if (highest <= 15)
        return 15;
    return Math.ceil(highest / 5) * 5;
}

function temperatureDomain(values, normalDaytime, normalNighttime) {
    const candidates = values.slice();
    if (finiteNumber(normalDaytime))
        candidates.push(Number(normalDaytime));
    if (finiteNumber(normalNighttime))
        candidates.push(Number(normalNighttime));

    const finiteValues = candidates.filter(finiteNumber).map(Number);
    if (finiteValues.length === 0)
        return [0, 1];

    const rawMin = Math.min.apply(Math, finiteValues);
    const rawMax = Math.max.apply(Math, finiteValues);
    const range = Math.max(1, rawMax - rawMin);
    const padding = Math.max(1, range * 0.15);
    return [rawMin - padding, rawMax + padding];
}

function rainMaximum(values) {
    const finiteValues = values.filter(finiteNumber).map(function(value) {
        return Math.max(0, Number(value));
    });
    return finiteValues.length > 0 ? Math.max.apply(Math, finiteValues) : 0;
}

function rainBarHeight(value, maximum, bandHeight) {
    if (!finiteNumber(value) || Number(value) <= 0 || maximum <= 0 || bandHeight <= 0)
        return 0;
    return Math.min(bandHeight, Math.max(3, Number(value) / maximum * bandHeight));
}
