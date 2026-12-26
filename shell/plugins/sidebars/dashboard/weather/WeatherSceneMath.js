.pragma library

function classifyWeatherType(weatherCode, iconName) {
    const name = (iconName || "").toLowerCase();
    if (weatherCode >= 95 || name.indexOf("thunder") >= 0)
        return "storm";
    if ((weatherCode >= 71 && weatherCode <= 77) || weatherCode === 85 || weatherCode === 86 || name.indexOf("snow") >= 0)
        return "snow";
    if ((weatherCode >= 51 && weatherCode <= 67) || (weatherCode >= 80 && weatherCode <= 82) || name.indexOf("rain") >= 0 || name.indexOf("drizzle") >= 0 || name.indexOf("shower") >= 0 || name.indexOf("sleet") >= 0)
        return "rain";
    if (weatherCode === 0 || name.indexOf("clear") >= 0 || name.indexOf("sunny") >= 0 || name.indexOf("sun") >= 0)
        return "clear";
    if (weatherCode === 1 || weatherCode === 2 || name.indexOf("partly") >= 0 || name.indexOf("mostly") >= 0)
        return "partly";
    if (weatherCode === 45 || weatherCode === 48 || weatherCode === 3 || name.indexOf("fog") >= 0 || name.indexOf("overcast") >= 0 || name.indexOf("cloud") >= 0)
        return "overcast";
    return "overcast";
}

function classifyWindy(type, windSpeedMs, windGustsMs) {
    const sustained = isNaN(windSpeedMs) ? 0 : windSpeedMs;
    const gusts = isNaN(windGustsMs) ? 0 : windGustsMs;
    const strength = Math.max(sustained, gusts);
    return strength >= 8.0 && (type === "clear" || type === "partly" || type === "overcast");
}

function visualWeatherType(weatherType, windy) {
    if (windy && (weatherType === "clear" || weatherType === "partly" || weatherType === "overcast"))
        return "overcast";
    return weatherType;
}

function hasMeteorScene(night, weatherType, windy) {
    return night && visualWeatherType(weatherType, windy) === "clear";
}

function meteorSlotCount() {
    return 3;
}

function meteorRespawnDelay(firstSpawn) {
    return (firstSpawn ? 1.0 : 5.0) + Math.random() * (firstSpawn ? 6.0 : 12.0);
}

function meteorColors() {
    return ["#d2f7ff", "#d0e9ff", "#afd0ec", "#a4c2dc", "#ecead5", "#f0dc97"];
}

function hasLeafScene(windy, weatherType) {
    return windy && (weatherType === "clear" || weatherType === "partly" || weatherType === "overcast");
}

function leafColors() {
    return ["#76993E", "#4A5E23", "#6D632F"];
}

function leafFlightBounds(layerHeight) {
    const top = 0;
    const bottom = Math.max(120, layerHeight);
    return {
        top: top,
        bottom: bottom,
        span: Math.max(48, bottom - top)
    };
}

function nextLeafSpawnInterval() {
    return 260 + Math.random() * 420;
}

function randomLightningDelay() {
    return Math.max(0.08, Math.random() * 6.0);
}

function alphaColor(hex, alpha) {
    const value = hex.replace("#", "");
    const r = parseInt(value.slice(0, 2), 16);
    const g = parseInt(value.slice(2, 4), 16);
    const b = parseInt(value.slice(4, 6), 16);
    return "rgba(" + r + "," + g + "," + b + "," + alpha + ")";
}

function scenePalette(weatherType, windy, night) {
    switch (visualWeatherType(weatherType, windy) + (night ? "_night" : "_day")) {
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

function makeMeteorState(delaySeconds, width, height) {
    const colors = meteorColors();
    const scale = 0.45 + Math.random() * 0.55;
    const size = Math.max(1, Math.min(width, height));
    const angle = (108 + Math.random() * 18) * Math.PI / 180.0;
    return {
        active: false,
        delay: delaySeconds,
        progress: 0,
        startX: width * (0.22 + Math.random() * 0.96),
        startY: height * (-0.30 + Math.random() * 0.42),
        dx: Math.cos(angle),
        dy: Math.sin(angle),
        travel: size * (0.50 + Math.random() * 0.26),
        len: size * (0.24 + Math.random() * 0.14) * scale,
        strokeWidth: 1.5 + scale * 1.5,
        color: colors[Math.floor(Math.random() * colors.length)]
    };
}

function makeLeafState(leafId, layerWidth, layerHeight) {
    const colors = leafColors();
    const scale = 0.5 + Math.random() * 0.5;
    const bounds = leafFlightBounds(layerHeight);
    const areaY = bounds.span / 2;
    const startY = areaY + Math.random() * areaY;
    const endY = startY - ((Math.random() * (areaY * 2)) - areaY);
    const controlY = Math.random() * endY + endY / 3;
    return {
        leafId: leafId,
        scale: scale,
        color: colors[Math.floor(Math.random() * colors.length)],
        startRotation: Math.random() * 180,
        endRotation: Math.random() * 360,
        x0: -100,
        y0: startY,
        x1: layerWidth / 2,
        y1: controlY,
        x2: layerWidth + 50,
        y2: endY
    };
}

function hasSnowScene(weatherType) {
    return weatherType === "snow";
}

function activeSnowflakeTargetCount(weatherType, target) {
    return hasSnowScene(weatherType) ? target : 0;
}

function snowFloorY(radius, height, rainBounceY, fullCardParticleBounds) {
    const margin = radius === undefined ? 0 : radius;
    if (fullCardParticleBounds)
        return height + margin * 2;
    return Math.max(margin, Math.min(height, rainBounceY - margin));
}

function configureSnowflake(flake, ageOverride, width, height, rainBounceY, fullCardParticleBounds) {
    const scale = 0.5 + Math.random() * 0.5;
    const fallDuration = 3.0 + Math.random() * 5.0;
    const radiusBase = 5 * scale;
    flake.age = ageOverride === undefined ? 0 : ageOverride;
    flake.x = 20 + Math.random() * Math.max(0, width - 40);
    flake.y = -10;
    flake.endY = snowFloorY(radiusBase, height, rainBounceY, fullCardParticleBounds);
    flake.swayTarget = (Math.random() * 150) - 75;
    flake.swayFactor = Math.PI / 3.0;
    flake.fallDuration = fallDuration;
    flake.fallInverse = 1.0 / fallDuration;
    flake.radiusBase = radiusBase;
    flake.alphaBase = 0.34 + scale * 0.42;
}

function makeSnowflake(ageOverride, width, height, rainBounceY, fullCardParticleBounds) {
    const flake = {};
    configureSnowflake(flake, ageOverride, width, height, rainBounceY, fullCardParticleBounds);
    return flake;
}

function isRainScene(weatherType) {
    return weatherType === "rain" || weatherType === "storm";
}

function cloudBandCount(weatherType, windy) {
    const type = visualWeatherType(weatherType, windy);
    if (type === "clear")
        return 0;
    if (type === "partly")
        return 2;
    return 3;
}

function hasCloudBands(weatherType, windy) {
    return cloudBandCount(weatherType, windy) > 0;
}

function rainStrokeColor(weatherType) {
    return weatherType === "storm" ? "#d7deec" : "#0000ff";
}

function rainTargetCount(weatherType) {
    return weatherType === "storm" ? 60 : 20;
}

function cloudSpeedFactor(index) {
    const factors = [1.0, 0.72, 0.48];
    return factors[Math.max(0, Math.min(index, factors.length - 1))];
}

function makeLightningStrike(width, height) {
    if (width <= 0 || height <= 0)
        return null;
    const steps = 20;
    const horizontalMargin = Math.min(width * 0.25, Math.max(24, width * 0.10));
    const horizontalJitter = Math.max(20, width * 0.07);
    const pathX = horizontalMargin + Math.random() * Math.max(1, width - horizontalMargin * 2);
    const points = [
        {
            x: pathX,
            y: 0
        }
    ];

    for (let i = 0; i < steps; ++i) {
        const x = pathX + (Math.random() * horizontalJitter - horizontalJitter * 0.5);
        const y = (height / steps) * (i + 1);
        points.push({
            x: x,
            y: y
        });
    }

    return {
        points: points,
        age: 0,
        duration: 1.0,
        strokeWidth: 2.8 + Math.random() * 1.2
    };
}

function cloudProfile(index, width) {
    const wide = Math.max(width, 1);
    const configs = [
        {
            height: wide * 0.255,
            archBase: wide * 0.124,
            archVariance: wide * 0.124,
            speed: cloudSpeedFactor(0)
        },
        {
            height: wide * 0.335,
            archBase: wide * 0.124,
            archVariance: wide * 0.124,
            speed: cloudSpeedFactor(1)
        },
        {
            height: wide * 0.405,
            archBase: wide * 0.124,
            archVariance: wide * 0.124,
            speed: cloudSpeedFactor(2)
        }
    ];
    const config = configs[Math.max(0, Math.min(index, configs.length - 1))];
    return {
        y: 0,
        h: config.height,
        arch: config.height + config.archBase + Math.random() * config.archVariance,
        speed: config.speed
    };
}

function cloudSourceIndex(slotIndex, weatherType, windy) {
    return visualWeatherType(weatherType, windy) === "clear" ? slotIndex + 1 : slotIndex;
}

function driftBaseSpeed(windy, weatherType) {
    if (!hasCloudBands(weatherType, windy))
        return 0;
    return windy ? 0.25 : 0.12;
}

function quadraticPoint(startX, startY, controlX, controlY, endX, endY, t) {
    const inverse = 1 - t;
    return {
        x: inverse * inverse * startX + 2 * inverse * t * controlX + t * t * endX,
        y: inverse * inverse * startY + 2 * inverse * t * controlY + t * t * endY
    };
}

function makeQuadraticSamples(startX, startY, controlX, controlY, endX, endY) {
    const steps = 20;
    const points = [
        {
            x: startX,
            y: startY,
            len: 0
        }
    ];
    let previous = {
        x: startX,
        y: startY
    };
    let totalLength = 0;
    for (let i = 1; i <= steps; ++i) {
        const point = quadraticPoint(startX, startY, controlX, controlY, endX, endY, i / steps);
        const dx = point.x - previous.x;
        const dy = point.y - previous.y;
        totalLength += Math.sqrt(dx * dx + dy * dy);
        points.push({
            x: point.x,
            y: point.y,
            len: totalLength
        });
        previous = point;
    }
    return {
        points: points,
        totalLength: totalLength
    };
}

function sampleAtLength(samples, targetLength) {
    if (samples.length === 0)
        return {
            x: 0,
            y: 0
        };
    if (targetLength <= 0)
        return {
            x: samples[0].x,
            y: samples[0].y
        };

    const endSample = samples[samples.length - 1];
    if (targetLength >= endSample.len)
        return {
            x: endSample.x,
            y: endSample.y
        };

    for (let i = 1; i < samples.length; ++i) {
        const current = samples[i];
        if (targetLength <= current.len) {
            const previous = samples[i - 1];
            const span = Math.max(0.0001, current.len - previous.len);
            const ratio = (targetLength - previous.len) / span;
            return {
                x: previous.x + (current.x - previous.x) * ratio,
                y: previous.y + (current.y - previous.y) * ratio
            };
        }
    }

    return {
        x: endSample.x,
        y: endSample.y
    };
}

function rainDropTop(drop, bounceY) {
    if (drop.age <= drop.delay)
        return -drop.len;
    const progress = Math.min(1, (drop.age - drop.delay) / drop.duration);
    return -drop.len + (bounceY + drop.len) * progress * progress;
}

function makeRainDrop(weatherType, width) {
    const lineWidth = Math.random() * 3;
    const lineLength = weatherType === "storm" ? 35 : 14;
    const layerIndex = Math.max(0, Math.min(2, 2 - Math.floor(lineWidth)));
    return {
        layerIndex: layerIndex,
        drop: {
            x: 20 + Math.random() * Math.max(1, width - 40),
            width: lineWidth,
            len: lineLength,
            age: 0,
            delay: Math.random(),
            duration: 1
        }
    };
}

function makeSplash(x, weatherType, width, height, rainBounceY, stroke) {
    const splashLength = weatherType === "storm" ? 30 : 20;
    const splashBounce = weatherType === "storm" ? 120 : 100;
    const splashDistance = 80;
    const randomX = (Math.random() * splashDistance) - (splashDistance / 2);
    const curve = makeQuadraticSamples(0, 0, randomX, -(Math.random() * splashBounce), randomX * 2, splashDistance);
    return {
        x: x,
        y: Math.max(0, Math.min(height, rainBounceY)),
        segmentLength: splashLength,
        duration: weatherType === "storm" ? 0.7 : 0.5,
        age: 0,
        color: stroke,
        samples: curve.points,
        totalLength: curve.totalLength
    };
}
