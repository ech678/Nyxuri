import QtQuick
import qs.commons
import "WeatherChartMath.js" as WeatherChartMath

Canvas {
    renderTarget: Canvas.Image
    id: root

    property var sourceModel
    property int maxItems: 16
    property real itemWidth: 122
    property var domain: [0, 1]
    property color primaryColor
    property color secondaryColor
    property real chartTop: 0
    property real chartBottom: 0
    property real rainLabelY: 0
    property bool hasTemperatures: true

    function pointX(index) {
        return WeatherChartMath.pointX(index, root.itemWidth);
    }

    function yAt(value, minValue, maxValue) {
        return WeatherChartMath.chartY(value, minValue, maxValue, root.chartTop, root.chartBottom);
    }

    function drawSeries(ctx, values, minValue, maxValue, color, lineWidth) {
        for (let i = 1; i < values.length; ++i) {
            const prevX = pointX(i - 1);
            const prevY = yAt(values[i - 1], minValue, maxValue);
            const x = pointX(i);
            const y = yAt(values[i], minValue, maxValue);
            const faded = i - 1 === 0 || i === 0;
            ctx.save();
            if (ctx.setLineDash && i === 1)
                ctx.setLineDash([4, 3]);

            ctx.strokeStyle = withAlpha(color, faded ? 0.26 : 1);
            ctx.lineWidth = lineWidth;
            ctx.lineJoin = "round";
            ctx.lineCap = "round";
            ctx.beginPath();
            ctx.moveTo(prevX, prevY);
            ctx.lineTo(x, y);
            ctx.stroke();
            ctx.restore();
        }
    }

    function withAlpha(color, factor) {
        return Qt.rgba(color.r, color.g, color.b, color.a * factor);
    }

    function roundedRect(ctx, x, y, w, h, r) {
        ctx.moveTo(x + r, y);
        ctx.lineTo(x + w - r, y);
        ctx.quadraticCurveTo(x + w, y, x + w, y + r);
        ctx.lineTo(x + w, y + h - r);
        ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
        ctx.lineTo(x + r, y + h);
        ctx.quadraticCurveTo(x, y + h, x, y + h - r);
        ctx.lineTo(x, y + r);
        ctx.quadraticCurveTo(x, y, x + r, y);
    }

    antialiasing: true
    onPrimaryColorChanged: requestPaint()
    onSecondaryColorChanged: requestPaint()
    onItemWidthChanged: requestPaint()
    onDomainChanged: requestPaint()
    onHasTemperaturesChanged: requestPaint()
    onChartTopChanged: requestPaint()
    onChartBottomChanged: requestPaint()
    onRainLabelYChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        const count = WeatherChartMath.sourceCount(root.sourceModel, root.maxItems);
        if (count < 2)
            return;

        let dayValues = [];
        let nightValues = [];
        let precipitationValues = [];
        for (let i = 0; i < count; ++i) {
            const item = WeatherChartMath.itemAt(root.sourceModel, i);
            const day = item.day || ({});
            const night = item.night || ({});
            const dayTemp = WeatherChartMath.valueAt(day, "temperatureC", WeatherChartMath.valueAt(item, "temperatureMaxC", NaN));
            const nightTemp = WeatherChartMath.valueAt(night, "temperatureC", WeatherChartMath.valueAt(item, "temperatureMinC", NaN));
            const pop = Math.max(WeatherChartMath.valueAt(day, "precipitationProbability", 0), WeatherChartMath.valueAt(night, "precipitationProbability", 0));
            dayValues.push(dayTemp);
            nightValues.push(nightTemp);
            precipitationValues.push(pop);
        }
        if (!root.hasTemperatures)
            return;

        const domain = root.domain;
        const minTemp = domain[0];
        const maxTemp = domain[1];
        ctx.beginPath();
        for (let f = 0; f < count; ++f) {
            const xFill = pointX(f);
            const yFill = yAt(dayValues[f], minTemp, maxTemp);
            if (f === 0)
                ctx.moveTo(xFill, yFill);
            else
                ctx.lineTo(xFill, yFill);
        }
        for (let r = count - 1; r >= 0; --r) {
            ctx.lineTo(pointX(r), yAt(nightValues[r], minTemp, maxTemp));
        }
        ctx.closePath();
        const fillGradient = ctx.createLinearGradient(0, root.chartTop, 0, root.chartBottom);
        fillGradient.addColorStop(0, "rgba(" + Math.round(root.primaryColor.r * 255) + "," + Math.round(root.primaryColor.g * 255) + "," + Math.round(root.primaryColor.b * 255) + ",0.12)");
        fillGradient.addColorStop(1, "rgba(" + Math.round(root.primaryColor.r * 255) + "," + Math.round(root.primaryColor.g * 255) + "," + Math.round(root.primaryColor.b * 255) + ",0.02)");
        ctx.fillStyle = fillGradient;
        ctx.fill();
        for (let p = 0; p < count; ++p) {
            const popValue = precipitationValues[p];
            if (popValue <= 0)
                continue;

            const x = pointX(p);
            const fadedBar = p === 0;
            const barTop = root.chartBottom - (root.chartBottom - root.chartTop) * Math.min(100, popValue) / 100;
            ctx.fillStyle = fadedBar ? Qt.rgba(root.secondaryColor.r, root.secondaryColor.g, root.secondaryColor.b, 0.1) : Qt.rgba(root.secondaryColor.r, root.secondaryColor.g, root.secondaryColor.b, 0.18);
            ctx.beginPath();
            roundedRect(ctx, x - 5, barTop, 10, root.chartBottom - barTop, 5);
            ctx.fill();
            ctx.fillStyle = fadedBar ? Qt.rgba(root.primaryColor.r, root.primaryColor.g, root.primaryColor.b, 0.42) : root.primaryColor;
            ctx.font = "bold 11px " + Fonts.cssFamily(Fonts.numeric);
            ctx.textAlign = "center";
            ctx.fillText(Math.round(popValue) + "%", x, root.rainLabelY);
        }
        drawSeries(ctx, dayValues, minTemp, maxTemp, root.primaryColor, 4);
        drawSeries(ctx, nightValues, minTemp, maxTemp, root.secondaryColor, 4);
    }
}
