import QtQuick
import "WeatherSceneMath.js" as WeatherSceneMath

Item {
    id: root

    property int weatherCode: -1
    property string iconName: "cloud"
    property bool night: false
    property real windSpeedMs: 0
    property real windGustsMs: 0
    property real scrollProgress: 0
    property bool animate: visible
    property bool fullCardParticleBounds: false
    property string weatherType: "overcast"
    property bool windy: false
    property bool componentReady: false

    property real rainBounceY: height
    property var cloudBands: []
    property var rainLayers: [[], [], []]
    property var splashes: []
    property var lightningStrikes: []
    property var meteors: []
    property real lightningCooldown: 0
    property real cloudMaskOpacity: 0.18
    property real frameBaseDt: 33 / 1000.0
    property int windLeafTargetCount: 3
    property int nextLeafId: 0
    property int snowflakeTargetCount: 24
    property var snowflakes: []
    readonly property bool fastParticleScene: weatherType === "rain" || weatherType === "storm" || weatherType === "snow" || windy
    readonly property int targetFps: fastParticleScene ? 30 : 15
    readonly property int sceneFrameInterval: fastParticleScene ? 33 : 66
    // Clear daytime has only the static gradient layers below. Keeping a
    // transparent Canvas alive would otherwise repaint an empty frame at 15 FPS.
    readonly property bool hasCanvasScene: night || hasCloudBands() || isRainScene() || hasSnowScene()
    readonly property bool animationTimerRunning: sceneTimer.running
    property int simulationFrameCount: 0
    property int paintCount: 0
    property bool _paintQueued: false
    property bool _geometryResetQueued: false

    function scheduleCanvasPaint() {
        if (_paintQueued)
            return;
        _paintQueued = true;
        Qt.callLater(() => {
            _paintQueued = false;
            if (canvas)
                canvas.requestPaint();
        });
    }

    function scheduleGeometryReset() {
        if (_geometryResetQueued)
            return;
        _geometryResetQueued = true;
        Qt.callLater(() => {
            _geometryResetQueued = false;
            initCloudBands();
            resetRainScene();
            resetLightningScene();
            resetMeteorScene();
            resetSnowScene();
            resetLeafScene();
        });
    }

    function classifyWeatherType() {
        return WeatherSceneMath.classifyWeatherType(root.weatherCode, root.iconName);
    }

    function classifyWindy(type) {
        return WeatherSceneMath.classifyWindy(type, root.windSpeedMs, root.windGustsMs);
    }

    function updateWeatherClassification() {
        const nextType = root.classifyWeatherType();
        const nextWindy = root.classifyWindy(nextType);
        const sceneChanged = nextType !== root.weatherType || nextWindy !== root.windy;

        root.weatherType = nextType;
        root.windy = nextWindy;
        if (root.componentReady && sceneChanged)
            root.resetVisualScenes();
    }

    function resetVisualScenes() {
        root.initCloudBands();
        root.resetRainScene();
        root.resetLightningScene();
        root.resetMeteorScene();
        root.resetSnowScene();
        root.resetLeafScene();
    }

    function palette() {
        switch (visualWeatherType() + (night ? "_night" : "_day")) {
        case "clear_day":
            return {
                top: "#7fc5e5",
                mid: "#dde7ec",
                bottom: "#f7fbfd",
                glow: "#fff6cd",
                cloud1: "#f0efed",
                cloud2: "#e0dfdd",
                cloud3: "#cecdcb",
                particle: "#fff2c0"
            };
        case "clear_night":
            return {
                top: "#45578f",
                mid: "#8ca0d8",
                bottom: "#c0cbef",
                glow: "#e8edff",
                cloud1: "#eef2fb",
                cloud2: "#d7dce8",
                cloud3: "#c4cad8",
                particle: "#eef2ff"
            };
        case "partly_day":
            return {
                top: "#7fc5e5",
                mid: "#dde7ec",
                bottom: "#f7fbfd",
                glow: "#fff6cd",
                cloud1: "#f0efed",
                cloud2: "#e0dfdd",
                cloud3: "#cecdcb",
                particle: "#fff2c0"
            };
        case "partly_night":
            return {
                top: "#45578f",
                mid: "#8ca0d8",
                bottom: "#c0cbef",
                glow: "#e8edff",
                cloud1: "#eef2fb",
                cloud2: "#d7dce8",
                cloud3: "#c4cad8",
                particle: "#eef2ff"
            };
        case "overcast_day":
            return {
                top: "#9aadb9",
                mid: "#c8d2d8",
                bottom: "#eef3f5",
                glow: "#f7fafb",
                cloud1: "#ecebea",
                cloud2: "#dddcd9",
                cloud3: "#cbc9c6",
                particle: "#eaf0f5"
            };
        case "overcast_night":
            return {
                top: "#53657a",
                mid: "#8a9bad",
                bottom: "#c1ccd4",
                glow: "#e7edf1",
                cloud1: "#dde2eb",
                cloud2: "#c3c8d2",
                cloud3: "#aeb4c0",
                particle: "#dae6f4"
            };
        case "rain_day":
            return {
                top: "#a5b7d2",
                mid: "#ced8e4",
                bottom: "#edf2f7",
                glow: "#f6f9fd",
                cloud1: "#ecebea",
                cloud2: "#dddcd9",
                cloud3: "#cbc9c6",
                particle: "#d8ecff"
            };
        case "rain_night":
            return {
                top: "#4a617d",
                mid: "#879cb7",
                bottom: "#bcc9d9",
                glow: "#e3ebf4",
                cloud1: "#dde2eb",
                cloud2: "#c3c8d2",
                cloud3: "#aeb4c0",
                particle: "#cee5ff"
            };
        case "snow_day":
            return {
                top: "#a5bdd5",
                mid: "#d1dfe9",
                bottom: "#f7fbfd",
                glow: "#ffffff",
                cloud1: "#f2f2f1",
                cloud2: "#e4e3e1",
                cloud3: "#d3d2d0",
                particle: "#ffffff"
            };
        case "snow_night":
            return {
                top: "#566d91",
                mid: "#9ab0cb",
                bottom: "#d1dce8",
                glow: "#f0f5fa",
                cloud1: "#edf1f8",
                cloud2: "#d5dae4",
                cloud3: "#c4ccd8",
                particle: "#ffffff"
            };
        case "storm_day":
            return {
                top: "#78879a",
                mid: "#adb8c9",
                bottom: "#dbe1ea",
                glow: "#f5f7fc",
                cloud1: "#9fa4ad",
                cloud2: "#8b8e98",
                cloud3: "#7b7988",
                particle: "#d7e8ff"
            };
        case "storm_night":
            return {
                top: "#49516f",
                mid: "#8790b0",
                bottom: "#c0c6da",
                glow: "#e9ecf8",
                cloud1: "#8f949d",
                cloud2: "#7d8089",
                cloud3: "#6d6c79",
                particle: "#d3dfff"
            };
        default:
            return {
                top: "#86a0b5",
                mid: "#bccad5",
                bottom: "#e4ebf1",
                glow: "#f6f9fb",
                cloud1: "#f0efed",
                cloud2: "#e0dfdd",
                cloud3: "#cecdcb",
                particle: "#eef3f8"
            };
        }
    }

    function alphaColor(hex, alpha) {
        return WeatherSceneMath.alphaColor(hex, alpha);
    }

    function makeEmptyRainLayers() {
        return [[], [], []];
    }

    function resetRainScene() {
        rainLayers = makeEmptyRainLayers();
        splashes = [];
        scheduleCanvasPaint();
    }

    function randomLightningDelay() {
        return WeatherSceneMath.randomLightningDelay();
    }

    function resetLightningScene() {
        lightningStrikes = [];
        lightningCooldown = randomLightningDelay();
        scheduleCanvasPaint();
    }

    function visualWeatherType() {
        return WeatherSceneMath.visualWeatherType(root.weatherType, root.windy);
    }

    function hasMeteorScene() {
        return WeatherSceneMath.hasMeteorScene(root.night, root.weatherType, root.windy);
    }

    function meteorSlotCount() {
        return WeatherSceneMath.meteorSlotCount();
    }

    function meteorRespawnDelay(firstSpawn) {
        return WeatherSceneMath.meteorRespawnDelay(firstSpawn);
    }

    function meteorColors() {
        return WeatherSceneMath.meteorColors();
    }

    function makeMeteorState(delaySeconds) {
        return WeatherSceneMath.makeMeteorState(delaySeconds, width, height);
    }

    function hasLeafScene() {
        return WeatherSceneMath.hasLeafScene(root.windy, root.weatherType);
    }

    function leafTargetCount() {
        return hasLeafScene() ? windLeafTargetCount : 0;
    }

    function leafColors() {
        return WeatherSceneMath.leafColors();
    }

    function leafFlightBounds() {
        return WeatherSceneMath.leafFlightBounds(leafLayer.height);
    }

    function nextLeafSpawnInterval() {
        return WeatherSceneMath.nextLeafSpawnInterval();
    }

    // Match the reference leaf generator, but keep everything inside one clipped sidebar layer.
    function makeLeafState() {
        const state = WeatherSceneMath.makeLeafState(nextLeafId + 1, leafLayer.width, leafLayer.height);
        nextLeafId = state.leafId;
        return state;
    }

    function spawnLeaf() {
        if (!hasLeafScene() || leafModel.count >= leafTargetCount())
            return;
        if (leafLayer.width <= 0 || leafLayer.height <= 0)
            return;
        leafModel.append(makeLeafState());
    }

    function scheduleLeafSpawn(delayMs) {
        if (!hasLeafScene() || !animate || leafModel.count >= leafTargetCount()) {
            leafSpawnTimer.stop();
            return;
        }

        leafSpawnTimer.interval = delayMs === undefined ? nextLeafSpawnInterval() : delayMs;
        leafSpawnTimer.restart();
    }

    function ensureLeafPopulation() {
        if (!hasLeafScene()) {
            leafSpawnTimer.stop();
            return;
        }

        if (leafModel.count < leafTargetCount()) {
            spawnLeaf();
            if (leafModel.count < leafTargetCount())
                scheduleLeafSpawn();
        } else {
            leafSpawnTimer.stop();
        }
    }

    function removeLeaf(leafId) {
        for (let i = 0; i < leafModel.count; ++i) {
            if (leafModel.get(i).leafId === leafId) {
                leafModel.remove(i);
                break;
            }
        }
        if (hasLeafScene() && animate)
            scheduleLeafSpawn();
    }

    function resetLeafScene() {
        leafSpawnTimer.stop();
        leafModel.clear();
        if (hasLeafScene() && animate)
            scheduleLeafSpawn(0);
    }

    function hasSnowScene() {
        return WeatherSceneMath.hasSnowScene(weatherType);
    }

    function activeSnowflakeTargetCount() {
        return WeatherSceneMath.activeSnowflakeTargetCount(weatherType, snowflakeTargetCount);
    }

    function snowFloorY(radius) {
        return WeatherSceneMath.snowFloorY(radius, height, rainBounceY, fullCardParticleBounds);
    }

    function configureSnowflake(flake, ageOverride) {
        WeatherSceneMath.configureSnowflake(flake, ageOverride, width, height, rainBounceY, fullCardParticleBounds);
    }

    function makeSnowflake(ageOverride) {
        return WeatherSceneMath.makeSnowflake(ageOverride, width, height, rainBounceY, fullCardParticleBounds);
    }

    function resetSnowScene() {
        snowflakes = [];
        if (!hasSnowScene() || width <= 40 || height <= 0)
            return;
        const next = [];
        const target = activeSnowflakeTargetCount();
        for (let i = 0; i < target; ++i) {
            const flake = makeSnowflake();
            flake.age = Math.random() * flake.fallDuration;
            next.push(flake);
        }
        snowflakes = next;
    }

    function updateSnow(dt) {
        if (!hasSnowScene()) {
            if (snowflakes.length > 0)
                snowflakes = [];
            return;
        }

        const target = activeSnowflakeTargetCount();
        for (let i = 0; i < snowflakes.length; ++i) {
            const flake = snowflakes[i];
            flake.age += dt;
            if (flake.age >= flake.fallDuration)
                configureSnowflake(flake, 0);
        }

        while (snowflakes.length < target)
            snowflakes.push(makeSnowflake());
        while (snowflakes.length > target)
            snowflakes.pop();
    }

    function resetMeteorScene() {
        meteors = [];
        if (hasMeteorScene()) {
            const slots = [];
            const count = meteorSlotCount();
            for (let i = 0; i < count; ++i)
                slots.push(makeMeteorState(meteorRespawnDelay(true)));
            meteors = slots;
        }
        scheduleCanvasPaint();
    }

    function updateMeteors(dt) {
        if (!hasMeteorScene()) {
            if (meteors.length > 0)
                meteors = [];
            return;
        }

        let next = meteors.slice(0, meteorSlotCount());
        while (next.length < meteorSlotCount())
            next.push(makeMeteorState(meteorRespawnDelay(true)));

        for (let i = 0; i < next.length; ++i) {
            const meteor = next[i];
            if (!meteor.active) {
                meteor.delay -= dt;
                if (meteor.delay <= 0) {
                    meteor.active = true;
                    meteor.progress = 0;
                }
                continue;
            }

            meteor.progress += dt * meteor.travel * 1.85;
            if (meteor.progress >= meteor.travel) {
                next[i] = makeMeteorState(meteorRespawnDelay(false));
            }
        }

        meteors = next;
    }

    function isRainScene() {
        return WeatherSceneMath.isRainScene(weatherType);
    }

    function cloudBandCount() {
        return WeatherSceneMath.cloudBandCount(weatherType, windy);
    }

    function hasCloudBands() {
        return WeatherSceneMath.hasCloudBands(weatherType, windy);
    }

    function rainStrokeColor() {
        return WeatherSceneMath.rainStrokeColor(weatherType);
    }

    function rainTargetCount() {
        return WeatherSceneMath.rainTargetCount(weatherType);
    }

    function cloudSpeedFactor(index) {
        return WeatherSceneMath.cloudSpeedFactor(index);
    }

    // Match the reference card: each strike is a temporary jagged polyline
    // that spans the card height and quickly fades out.
    function makeLightningStrike() {
        const strike = WeatherSceneMath.makeLightningStrike(width, height);
        if (strike)
            lightningStrikes = lightningStrikes.concat([strike]);
    }

    function updateLightning(dt) {
        if (weatherType !== "storm") {
            if (lightningStrikes.length > 0)
                lightningStrikes = [];
            return;
        }

        for (let i = lightningStrikes.length - 1; i >= 0; --i) {
            const strike = lightningStrikes[i];
            strike.age += dt;
            if (strike.age >= strike.duration)
                lightningStrikes.splice(i, 1);
        }

        lightningCooldown -= dt;
        while (lightningCooldown <= 0) {
            makeLightningStrike();
            lightningCooldown += randomLightningDelay();
        }
    }

    function cloudProfile(index) {
        return WeatherSceneMath.cloudProfile(index, width);
    }

    function cloudSourceIndex(slotIndex) {
        return WeatherSceneMath.cloudSourceIndex(slotIndex, weatherType, windy);
    }

    function initCloudBands() {
        const bands = [];
        const count = cloudBandCount();
        const wide = Math.max(width, 1);
        for (let i = 0; i < count; ++i) {
            const sourceIndex = cloudSourceIndex(i);
            const profile = cloudProfile(sourceIndex);
            const existing = i < cloudBands.length ? cloudBands[i] : null;
            const preservedOffset = existing && typeof existing.offset === "number" ? (existing.offset % wide) : Math.random() * wide;
            bands.push({
                offset: preservedOffset,
                height: profile.h,
                arch: profile.arch,
                speed: profile.speed,
                toneIndex: sourceIndex
            });
        }
        cloudBands = bands;
        canvas.requestPaint();
    }

    function driftBaseSpeed() {
        return WeatherSceneMath.driftBaseSpeed(windy, weatherType);
    }

    function makeRainDrop() {
        const created = WeatherSceneMath.makeRainDrop(weatherType, width);
        rainLayers[created.layerIndex].push(created.drop);
    }

    function makeSplash(x, stroke) {
        splashes.push(WeatherSceneMath.makeSplash(x, weatherType, width, height, rainBounceY, stroke));
    }

    function updateRain(dt) {
        for (let layerIndex = 0; layerIndex < rainLayers.length; ++layerIndex) {
            const layer = rainLayers[layerIndex];
            for (let i = layer.length - 1; i >= 0; --i) {
                const drop = layer[i];
                drop.age += dt;
                if (drop.age >= drop.delay + drop.duration) {
                    if (drop.width > 2)
                        makeSplash(drop.x, rainStrokeColor());
                    layer.splice(i, 1);
                }
            }
        }

        let dropCount = 0;
        for (let layerIndex = 0; layerIndex < rainLayers.length; ++layerIndex)
            dropCount += rainLayers[layerIndex].length;

        while (dropCount < rainTargetCount()) {
            makeRainDrop();
            ++dropCount;
        }
    }

    function updateSplashes(dt) {
        for (let i = splashes.length - 1; i >= 0; --i) {
            const splash = splashes[i];
            splash.age += dt;
            if (splash.age >= splash.duration)
                splashes.splice(i, 1);
        }
    }

    function quadraticPoint(startX, startY, controlX, controlY, endX, endY, t) {
        return WeatherSceneMath.quadraticPoint(startX, startY, controlX, controlY, endX, endY, t);
    }

    function makeQuadraticSamples(startX, startY, controlX, controlY, endX, endY) {
        return WeatherSceneMath.makeQuadraticSamples(startX, startY, controlX, controlY, endX, endY);
    }

    function sampleAtLength(samples, targetLength) {
        return WeatherSceneMath.sampleAtLength(samples, targetLength);
    }

    function rainDropTop(drop, bounceY) {
        return WeatherSceneMath.rainDropTop(drop, bounceY);
    }

    function drawCloudBandShape(ctx, offset, bandHeight, archHeight) {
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

    function drawCloudBand(ctx, offset, bandHeight, archHeight, fillColor) {
        ctx.fillStyle = fillColor;
        drawCloudBandShape(ctx, offset, bandHeight, archHeight);
        ctx.fill();

        ctx.fillStyle = alphaColor("#6a7078", cloudMaskOpacity);
        ctx.fill();
    }

    function cloudFillColor(index, palette) {
        if (index === 0)
            return palette.cloud1;
        if (index === 1)
            return palette.cloud2;
        return palette.cloud3;
    }

    function drawMeteors(ctx, fade) {
        ctx.lineCap = "round";
        for (let i = 0; i < meteors.length; ++i) {
            const meteor = meteors[i];
            if (!meteor.active)
                continue;
            const progress = Math.max(0, Math.min(1, meteor.progress / meteor.travel));
            const opacity = Math.sin(progress * Math.PI) * 0.92 * fade;
            if (opacity <= 0.02)
                continue;
            const headX = meteor.startX + meteor.dx * meteor.progress;
            const headY = meteor.startY + meteor.dy * meteor.progress;
            const tailX = headX - meteor.dx * meteor.len;
            const tailY = headY - meteor.dy * meteor.len;

            ctx.strokeStyle = alphaColor(meteor.color, opacity * 0.16);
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
                ctx.strokeStyle = alphaColor(meteor.color, segmentAlpha);
                ctx.lineWidth = segmentWidth;
                ctx.beginPath();
                ctx.moveTo(segmentStartX, segmentStartY);
                ctx.lineTo(segmentEndX, segmentEndY);
                ctx.stroke();
            }

            ctx.fillStyle = alphaColor("#ffffff", Math.min(1, opacity * 0.95));
            ctx.beginPath();
            ctx.arc(headX, headY, meteor.strokeWidth * 0.45, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    function drawStars(ctx, fade, palette) {
        for (let i = 0; i < 34; ++i) {
            const twinkle = 0.4 + 0.6 * (0.5 + 0.5 * Math.sin(canvas.phase * (0.5 + (i % 4) * 0.09) + i * 1.3));
            const x = (i * 43 + (i % 3) * 29) % Math.max(width, 1);
            const y = (i * 27 + (i % 6) * 15) % Math.max(80, height * 0.48);
            const r = 0.9 + (i % 3) * 0.35;
            ctx.fillStyle = alphaColor(palette.particle, twinkle * 0.56 * fade);
            ctx.beginPath();
            ctx.arc(x, y, r, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    function drawRainLayer(ctx, fade, layerIndex) {
        const layer = rainLayers[layerIndex];
        const bounceY = Math.max(0, Math.min(height, rainBounceY));
        ctx.lineCap = "butt";
        ctx.strokeStyle = alphaColor(rainStrokeColor(), fade);
        for (let i = 0; i < layer.length; ++i) {
            const drop = layer[i];
            if (drop.age < drop.delay)
                continue;
            const dropTop = rainDropTop(drop, bounceY);
            ctx.lineWidth = drop.width;
            ctx.beginPath();
            ctx.moveTo(drop.x, dropTop);
            ctx.lineTo(drop.x, dropTop + drop.len);
            ctx.stroke();
        }
    }

    function drawSplashes(ctx, fade) {
        ctx.lineCap = "butt";
        for (let i = 0; i < splashes.length; ++i) {
            const splash = splashes[i];
            const progress = splash.age / splash.duration;
            const strokeWidth = 2 * (1 - progress);
            const startLength = progress * splash.totalLength;
            const endLength = Math.min(splash.totalLength, startLength + splash.segmentLength);
            if (strokeWidth <= 0.02 || endLength <= startLength)
                continue;

            // Approximate Snap's animated dash by drawing only the visible curve segment.
            const startPoint = sampleAtLength(splash.samples, startLength);
            const endPoint = sampleAtLength(splash.samples, endLength);
            ctx.strokeStyle = alphaColor(splash.color, fade);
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

    function drawSnow(ctx, fade, palette) {
        if (fade <= 0 || snowflakes.length === 0)
            return;
        ctx.fillStyle = palette.particle;
        for (let i = 0; i < snowflakes.length; ++i) {
            const flake = snowflakes[i];
            const fallProgress = Math.max(0, Math.min(1, flake.age * flake.fallInverse));
            const growProgress = Math.max(0, Math.min(1, flake.age));
            const growEase = 0.5 - 0.5 * Math.cos(growProgress * Math.PI);
            const sway = flake.swayTarget * 0.5 * (1 - Math.cos(flake.age * flake.swayFactor));
            const x = flake.x + sway;
            const y = flake.y + (flake.endY - flake.y) * fallProgress;
            const radius = flake.radiusBase * growEase;
            if (radius <= 0.05)
                continue;
            ctx.globalAlpha = flake.alphaBase * fade;
            ctx.beginPath();
            ctx.arc(x, y, radius, 0, Math.PI * 2);
            ctx.fill();
        }
        ctx.globalAlpha = 1;
    }

    function drawLightning(ctx, fade) {
        let flashOpacity = 0;
        for (let i = 0; i < lightningStrikes.length; ++i) {
            const strike = lightningStrikes[i];
            const progress = Math.max(0, Math.min(1, strike.age / strike.duration));
            flashOpacity = Math.max(flashOpacity, Math.pow(1 - progress, 10) * 0.22 * fade);
        }

        if (flashOpacity > 0.01) {
            ctx.fillStyle = "rgba(255,255,255," + flashOpacity + ")";
            ctx.fillRect(0, 0, width, height);
        }

        ctx.lineJoin = "round";
        ctx.lineCap = "round";
        for (let i = 0; i < lightningStrikes.length; ++i) {
            const strike = lightningStrikes[i];
            const progress = Math.max(0, Math.min(1, strike.age / strike.duration));
            const opacity = Math.pow(1 - progress, 4) * fade;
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

    Rectangle {
        anchors.fill: parent
        opacity: Math.max(0.46, 0.96 - root.scrollProgress * 0.28)
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: root.palette().top
            }
            GradientStop {
                position: 0.54
                color: root.palette().mid
            }
            GradientStop {
                position: 1.0
                color: root.palette().bottom
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        opacity: Math.max(0, 0.20 - root.scrollProgress * 0.08)
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: root.alphaColor(root.palette().glow, 0.18)
            }
            GradientStop {
                position: 0.44
                color: root.alphaColor(root.palette().glow, 0.04)
            }
            GradientStop {
                position: 1.0
                color: "transparent"
            }
        }
    }

    ListModel {
        id: leafModel
    }

    Timer {
        id: leafSpawnTimer
        repeat: false
        onTriggered: root.ensureLeafPopulation()
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        visible: root.hasCanvasScene
        opacity: Math.max(0, 0.92 - root.scrollProgress * 0.34)
        renderStrategy: Canvas.Threaded

        property real phase: 0

        onPaint: {
            root.paintCount += 1;
            const ctx = getContext("2d");
            const fade = Math.max(0, 1 - root.scrollProgress);
            const colors = root.palette();

            ctx.clearRect(0, 0, width, height);

            if (root.night)
                root.drawStars(ctx, fade, colors);

            if (root.hasMeteorScene())
                root.drawMeteors(ctx, fade);

            if (root.hasCloudBands()) {
                for (let i = root.cloudBands.length - 1; i >= 0; --i) {
                    if (root.isRainScene())
                        root.drawRainLayer(ctx, fade, i);
                    if (root.weatherType === "storm" && i === 0)
                        root.drawLightning(ctx, fade);
                    const band = root.cloudBands[i];
                    root.drawCloudBand(ctx, band.offset, band.height, band.arch, root.cloudFillColor(band.toneIndex, colors));
                }
            }

            if (root.isRainScene())
                root.drawSplashes(ctx, fade);

            if (root.hasSnowScene())
                root.drawSnow(ctx, fade, colors);
        }
    }

    Item {
        id: leafLayer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.fullCardParticleBounds ? parent.height : Math.max(150, Math.min(parent.height * 0.56, rainBounceY > 0 ? rainBounceY - 18 : parent.height * 0.56))
        clip: true
        opacity: Math.max(0, 0.90 - root.scrollProgress * 0.34)
        visible: root.hasLeafScene() || leafModel.count > 0

        Repeater {
            model: leafModel

            delegate: LeafItem {
                leafId: model.leafId
                leafColor: model.color
                leafScale: model.scale
                x0: model.x0
                y0: model.y0
                x1: model.x1
                y1: model.y1
                x2: model.x2
                y2: model.y2
                startRotation: model.startRotation
                endRotation: model.endRotation
                animationRunning: root.animate
                onFinished: root.removeLeaf(leafId)
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        opacity: Math.max(0, 0.18 - root.scrollProgress * 0.08)
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: "transparent"
            }
            GradientStop {
                position: 0.62
                color: "transparent"
            }
            GradientStop {
                position: 1.0
                color: root.alphaColor("#0d1220", root.night ? 0.12 : 0.09)
            }
        }
    }

    Timer {
        id: sceneTimer

        interval: root.sceneFrameInterval
        running: root.animate && root.hasCanvasScene && root.visible
        repeat: true

        property double lastTickMs: 0

        onRunningChanged: {
            if (!running)
                lastTickMs = 0;
        }

        onTriggered: {
            const now = Date.now();
            const dt = lastTickMs > 0 ? Math.min(0.05, (now - lastTickMs) / 1000.0) : interval / 1000.0;
            const stepScale = dt / root.frameBaseDt;
            lastTickMs = now;
            root.simulationFrameCount += 1;
            const base = root.driftBaseSpeed();
            for (let i = 0; i < root.cloudBands.length; ++i) {
                const band = root.cloudBands[i];
                if (base > 0) {
                    band.offset += base * band.speed * stepScale;
                    if (band.offset > root.width)
                        band.offset -= root.width;
                }
            }
            if (root.isRainScene()) {
                root.updateRain(dt);
                root.updateSplashes(dt);
            } else {
                if (root.rainLayers[0].length > 0 || root.rainLayers[1].length > 0 || root.rainLayers[2].length > 0)
                    root.rainLayers = root.makeEmptyRainLayers();
                if (root.splashes.length > 0)
                    root.splashes = [];
            }
            root.updateSnow(dt);
            root.updateLightning(dt);
            root.updateMeteors(dt);
            canvas.phase += 0.04 * stepScale;
            canvas.requestPaint();
        }
    }

    Component.onCompleted: {
        updateWeatherClassification();
        componentReady = true;
        resetVisualScenes();
    }
    onWidthChanged: scheduleGeometryReset()
    onHeightChanged: scheduleGeometryReset()
    onWeatherCodeChanged: updateWeatherClassification()
    onIconNameChanged: updateWeatherClassification()
    onWindSpeedMsChanged: updateWeatherClassification()
    onWindGustsMsChanged: updateWeatherClassification()
    onNightChanged: {
        resetMeteorScene();
        scheduleCanvasPaint();
    }
    onAnimateChanged: {
        if (animate) {
            if (hasSnowScene())
                resetSnowScene();
            if (hasLeafScene())
                resetLeafScene();
            ensureLeafPopulation();
        } else {
            leafSpawnTimer.stop();
            // Animation can be disabled while the item remains alive. Clear
            // transient particle state as well as stopping the frame timer so
            // hidden/paused weather does not retain a growing scene graph.
            resetRainScene();
            resetLightningScene();
            resetMeteorScene();
            resetSnowScene();
            resetLeafScene();
            scheduleCanvasPaint();
        }
    }
    onRainBounceYChanged: {
        if (!animate)
            return;
        if (hasSnowScene())
            resetSnowScene();
        if (hasLeafScene())
            resetLeafScene();
    }
    onFullCardParticleBoundsChanged: {
        if (hasSnowScene())
            resetSnowScene();
        if (hasLeafScene())
            resetLeafScene();
    }
}
