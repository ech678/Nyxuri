.pragma library

.import "WeatherSceneMath.js" as WeatherSceneMath

function cloudFillColor(index, palette) {
    if (index === 0)
        return palette.cloud1;
    if (index === 1)
        return palette.cloud2;
    return palette.cloud3;
}

function drawCloudBandShape(ctx, width, offset, bandHeight, archHeight) {
    const w = Math.max(width, 1);
    const startX = -w + offset;
    ctx.beginPath();
    ctx.moveTo(startX, 0);
    ctx.lineTo(startX + w * 2.0, 0);
    ctx.quadraticCurveTo(startX + w * 3.0, bandHeight * 0.5, startX + w * 2.0, bandHeight);
    ctx.quadraticCurveTo(startX + w * 1.5, archHeight, startX + w, bandHeight);
    ctx.quadraticCurveTo(startX + w * 0.5, archHeight, startX, bandHeight);
    ctx.quadraticCurveTo(startX - w, bandHeight * 0.5, startX - w, 0);
    ctx.closePath();
}

function drawCloudBand(ctx, scene, offset, bandHeight, archHeight, fillColor) {
    ctx.fillStyle = fillColor;
    drawCloudBandShape(ctx, scene.width, offset, bandHeight, archHeight);
    ctx.fill();

    ctx.fillStyle = WeatherSceneMath.alphaColor("#6a7078", scene.cloudMaskOpacity);
    ctx.fill();
}

function drawMeteors(ctx, scene) {
    ctx.lineCap = "round";
    for (let i = 0; i < scene.meteors.length; ++i) {
        const meteor = scene.meteors[i];
        if (!meteor.active)
            continue;
        const progress = Math.max(0, Math.min(1, meteor.progress / meteor.travel));
        const opacity = Math.sin(progress * Math.PI) * 0.92 * scene.fade;
        if (opacity <= 0.02)
            continue;
        const headX = meteor.startX + meteor.dx * meteor.progress;
        const headY = meteor.startY + meteor.dy * meteor.progress;
        const tailX = headX - meteor.dx * meteor.len;
        const tailY = headY - meteor.dy * meteor.len;

        ctx.strokeStyle = WeatherSceneMath.alphaColor(meteor.color, opacity * 0.16);
        ctx.lineWidth = meteor.strokeWidth * 2.4;
        ctx.beginPath();
        ctx.moveTo(tailX, tailY);
        ctx.lineTo(headX, headY);
        ctx.stroke();

        const segments = 7;
        for (let segmentIndex = 0; segmentIndex < segments; ++segmentIndex) {
            const startRatio = segmentIndex / segments;
            const endRatio = (segmentIndex + 1) / segments;
            const segmentStartX = tailX + (headX - tailX) * startRatio;
            const segmentStartY = tailY + (headY - tailY) * startRatio;
            const segmentEndX = tailX + (headX - tailX) * endRatio;
            const segmentEndY = tailY + (headY - tailY) * endRatio;
            const segmentAlpha = opacity * (0.10 + 0.90 * Math.pow(endRatio, 1.7));
            const segmentWidth = meteor.strokeWidth * (0.30 + 0.70 * endRatio);
            ctx.strokeStyle = WeatherSceneMath.alphaColor(meteor.color, segmentAlpha);
            ctx.lineWidth = segmentWidth;
            ctx.beginPath();
            ctx.moveTo(segmentStartX, segmentStartY);
            ctx.lineTo(segmentEndX, segmentEndY);
            ctx.stroke();
        }

        ctx.fillStyle = WeatherSceneMath.alphaColor("#ffffff", Math.min(1, opacity * 0.95));
        ctx.beginPath();
        ctx.arc(headX, headY, meteor.strokeWidth * 0.45, 0, Math.PI * 2);
        ctx.fill();
    }
}

function drawStars(ctx, scene, palette) {
    for (let i = 0; i < 34; ++i) {
        const twinkle = 0.4 + 0.6 * (0.5 + 0.5 * Math.sin(scene.phase * (0.5 + (i % 4) * 0.09) + i * 1.3));
        const x = (i * 43 + (i % 3) * 29) % Math.max(scene.width, 1);
        const y = (i * 27 + (i % 6) * 15) % Math.max(80, scene.height * 0.48);
        const r = 0.9 + (i % 3) * 0.35;
        ctx.fillStyle = WeatherSceneMath.alphaColor(palette.particle, twinkle * 0.56 * scene.fade);
        ctx.beginPath();
        ctx.arc(x, y, r, 0, Math.PI * 2);
        ctx.fill();
    }
}

function drawRainLayer(ctx, scene, layerIndex) {
    const layer = scene.rainLayers[layerIndex];
    const bounceY = Math.max(0, Math.min(scene.height, scene.rainBounceY));
    ctx.lineCap = "butt";
    ctx.strokeStyle = WeatherSceneMath.alphaColor(WeatherSceneMath.rainStrokeColor(scene.weatherType), scene.fade);
    for (let i = 0; i < layer.length; ++i) {
        const drop = layer[i];
        if (drop.age < drop.delay)
            continue;
        const dropTop = WeatherSceneMath.rainDropTop(drop, bounceY);
        ctx.lineWidth = drop.width;
        ctx.beginPath();
        ctx.moveTo(drop.x, dropTop);
        ctx.lineTo(drop.x, dropTop + drop.len);
        ctx.stroke();
    }
}

function drawSplashes(ctx, scene) {
    ctx.lineCap = "butt";
    for (let i = 0; i < scene.splashes.length; ++i) {
        const splash = scene.splashes[i];
        const progress = splash.age / splash.duration;
        const strokeWidth = 2 * (1 - progress);
        const startLength = progress * splash.totalLength;
        const endLength = Math.min(splash.totalLength, startLength + splash.segmentLength);
        if (strokeWidth <= 0.02 || endLength <= startLength)
            continue;

        // Approximate Snap's animated dash by drawing only the visible curve segment.
        const startPoint = WeatherSceneMath.sampleAtLength(splash.samples, startLength);
        const endPoint = WeatherSceneMath.sampleAtLength(splash.samples, endLength);
        ctx.strokeStyle = WeatherSceneMath.alphaColor(splash.color, scene.fade);
        ctx.lineWidth = strokeWidth;
        ctx.beginPath();
        ctx.moveTo(splash.x + startPoint.x, splash.y + startPoint.y);
        for (let sampleIndex = 1; sampleIndex < splash.samples.length - 1; ++sampleIndex) {
            const sample = splash.samples[sampleIndex];
            if (sample.len <= startLength || sample.len >= endLength)
                continue;
            ctx.lineTo(splash.x + sample.x, splash.y + sample.y);
        }
        ctx.lineTo(splash.x + endPoint.x, splash.y + endPoint.y);
        ctx.stroke();
    }
}

function drawSnow(ctx, scene, palette) {
    if (scene.fade <= 0 || scene.snowflakes.length === 0)
        return;
    ctx.fillStyle = palette.particle;
    for (let i = 0; i < scene.snowflakes.length; ++i) {
        const flake = scene.snowflakes[i];
        const fallProgress = Math.max(0, Math.min(1, flake.age * flake.fallInverse));
        const growProgress = Math.max(0, Math.min(1, flake.age));
        const growEase = 0.5 - 0.5 * Math.cos(growProgress * Math.PI);
        const sway = flake.swayTarget * 0.5 * (1 - Math.cos(flake.age * flake.swayFactor));
        const x = flake.x + sway;
        const y = flake.y + (flake.endY - flake.y) * fallProgress;
        const radius = flake.radiusBase * growEase;
        if (radius <= 0.05)
            continue;
        ctx.globalAlpha = flake.alphaBase * scene.fade;
        ctx.beginPath();
        ctx.arc(x, y, radius, 0, Math.PI * 2);
        ctx.fill();
    }
    ctx.globalAlpha = 1;
}

function drawLightning(ctx, scene) {
    let flashOpacity = 0;
    for (let i = 0; i < scene.lightningStrikes.length; ++i) {
        const strike = scene.lightningStrikes[i];
        const progress = Math.max(0, Math.min(1, strike.age / strike.duration));
        flashOpacity = Math.max(flashOpacity, Math.pow(1 - progress, 10) * 0.22 * scene.fade);
    }

    if (flashOpacity > 0.01) {
        ctx.fillStyle = "rgba(255,255,255," + flashOpacity + ")";
        ctx.fillRect(0, 0, scene.width, scene.height);
    }

    ctx.lineJoin = "round";
    ctx.lineCap = "round";
    for (let i = 0; i < scene.lightningStrikes.length; ++i) {
        const strike = scene.lightningStrikes[i];
        const progress = Math.max(0, Math.min(1, strike.age / strike.duration));
        const opacity = Math.pow(1 - progress, 4) * scene.fade;
        if (opacity <= 0.01 || strike.points.length === 0)
            continue;
        ctx.strokeStyle = "rgba(255,255,255," + opacity + ")";
        ctx.lineWidth = strike.strokeWidth;
        ctx.beginPath();
        ctx.moveTo(strike.points[0].x, strike.points[0].y);
        for (let pointIndex = 1; pointIndex < strike.points.length; ++pointIndex) {
            const point = strike.points[pointIndex];
            ctx.lineTo(point.x, point.y);
        }
        ctx.stroke();
    }
}

function paintScene(ctx, scene) {
    ctx.clearRect(0, 0, scene.width, scene.height);

    if (scene.night)
        drawStars(ctx, scene, scene.palette);

    if (scene.hasMeteorScene)
        drawMeteors(ctx, scene);

    if (scene.hasCloudBands) {
        for (let i = scene.cloudBands.length - 1; i >= 0; --i) {
            if (scene.isRainScene)
                drawRainLayer(ctx, scene, i);
            if (scene.weatherType === "storm" && i === 0)
                drawLightning(ctx, scene);
            const band = scene.cloudBands[i];
            drawCloudBand(ctx, scene, band.offset, band.height, band.arch, cloudFillColor(band.toneIndex, scene.palette));
        }
    }

    if (scene.isRainScene)
        drawSplashes(ctx, scene);

    if (scene.hasSnowScene)
        drawSnow(ctx, scene, scene.palette);
}
