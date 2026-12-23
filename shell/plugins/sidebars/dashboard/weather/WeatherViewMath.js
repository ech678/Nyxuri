.pragma library

.import "WeatherChartMath.js" as WeatherChartMath

function fmtSpeed(ms) {
    return WeatherChartMath.finiteNumber(ms) ? ms.toFixed(1) + " m/s" : "--";
}

function fmtPercent(value) {
    return WeatherChartMath.finiteNumber(value) ? Math.round(value) + "%" : "--";
}

function fmtDistance(meters) {
    return WeatherChartMath.finiteNumber(meters) ? (meters / 1000).toFixed(1) + " km" : "--";
}

function uvIndexBucket(value) {
    if (!WeatherChartMath.finiteNumber(value))
        return -1;
    if (value < 3)
        return 0;
    if (value < 6)
        return 1;
    if (value < 8)
        return 2;
    if (value < 11)
        return 3;
    return 4;
}

function windAccent(ms) {
    if (!WeatherChartMath.finiteNumber(ms))
        return "#4d8d7b";
    if (ms < 4)
        return "#72d572";
    if (ms < 6)
        return "#ffca28";
    if (ms < 8)
        return "#ffa726";
    if (ms < 10)
        return "#e52f35";
    if (ms < 12)
        return "#99004c";
    return "#7e0023";
}

function directionLabel(degree) {
    if (!WeatherChartMath.finiteNumber(degree))
        return "--";
    const normalized = ((degree % 360) + 360) % 360;
    if (normalized < 22.5 || normalized >= 337.5)
        return "N";
    if (normalized < 67.5)
        return "NE";
    if (normalized < 112.5)
        return "E";
    if (normalized < 157.5)
        return "SE";
    if (normalized < 202.5)
        return "S";
    if (normalized < 247.5)
        return "SW";
    if (normalized < 292.5)
        return "W";
    return "NW";
}

function uvLevel(value, translate) {
    if (!WeatherChartMath.finiteNumber(value))
        return "--";
    if (value < 3)
        return translate("Low");
    if (value < 6)
        return translate("Moderate");
    if (value < 8)
        return translate("High");
    if (value < 11)
        return translate("Very high");
    return translate("Extreme");
}

function humidityWaveAccent() {
    return "#625985";
}

function visibilityDescription(meters, translate) {
    if (!WeatherChartMath.finiteNumber(meters))
        return "--";
    const km = meters / 1000;
    if (km >= 16)
        return translate("Crystal clear");
    if (km >= 10)
        return translate("Clear");
    if (km >= 6)
        return translate("Good visibility");
    if (km >= 3)
        return translate("Hazy");
    if (km >= 1)
        return translate("Low visibility");
    return translate("Dense fog");
}

function aqiLevelName(level, translate) {
    const names = [translate("Excellent"), translate("Good"), translate("Poor"), translate("Unhealthy"), translate("Very unhealthy"), translate("Hazardous")];
    if (level < 0 || level >= names.length)
        return "--";
    return names[level];
}

function precipitationValueText(half) {
    const snow = WeatherChartMath.finiteNumber(half.snowCm) ? half.snowCm : 0;
    const rain = WeatherChartMath.finiteNumber(half.rainMm) ? half.rainMm : 0;
    const total = WeatherChartMath.finiteNumber(half.precipitationMm) ? half.precipitationMm : NaN;
    if (snow > 0 && rain <= 0)
        return snow.toFixed(1) + " cm";
    return WeatherChartMath.finiteNumber(total) ? total.toFixed(1) + " mm" : "--";
}

function precipitationDescriptionText(half, hour, translate) {
    const snow = WeatherChartMath.finiteNumber(half.snowCm) ? half.snowCm : 0;
    const rain = WeatherChartMath.finiteNumber(half.rainMm) ? half.rainMm : 0;
    const isDay = hour >= 5 && hour < 17;
    if (snow > 0 && rain <= 0)
        return isDay ? translate("Total daytime snowfall") : translate("Total nighttime snowfall");
    if (rain > 0 && snow <= 0)
        return isDay ? translate("Total daytime rainfall") : translate("Total nighttime rainfall");
    if (snow > 0 && rain > 0)
        return isDay ? translate("Total daytime precipitation") : translate("Total nighttime precipitation");
    return isDay ? translate("Total daytime precipitation") : translate("Total nighttime precipitation");
}
