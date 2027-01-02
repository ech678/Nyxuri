import QtQuick
import "WeatherSceneMath.js" as WeatherSceneMath
import "WeatherSceneRenderer.js" as WeatherSceneRenderer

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
        return WeatherSceneMath.scenePalette(root.weatherType, root.windy, root.night);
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

    function makeMeteorState(delaySeconds) {
        return WeatherSceneMath.makeMeteorState(delaySeconds, width, height);
    }

    function hasLeafScene() {
        return WeatherSceneMath.hasLeafScene(root.windy, root.weatherType);
    }

    function leafTargetCount() {
        return hasLeafScene() ? windLeafTargetCount : 0;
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

    function canvasScene() {
        return {
            width: width,
            height: height,
            fade: Math.max(0, 1 - root.scrollProgress),
            phase: canvas.phase,
            night: root.night,
            palette: root.palette(),
            cloudBands: root.cloudBands,
            cloudMaskOpacity: root.cloudMaskOpacity,
            weatherType: root.weatherType,
            isRainScene: root.isRainScene(),
            hasCloudBands: root.hasCloudBands(),
            hasMeteorScene: root.hasMeteorScene(),
            hasSnowScene: root.hasSnowScene(),
            snowflakes: root.snowflakes,
            rainLayers: root.rainLayers,
            rainBounceY: root.rainBounceY,
            splashes: root.splashes,
            lightningStrikes: root.lightningStrikes,
            meteors: root.meteors
        };
    }

    WeatherSceneBackdrop {
        anchors.fill: parent
        palette: root.palette()
        scrollProgress: root.scrollProgress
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
        renderTarget: Canvas.Image
        id: canvas
        anchors.fill: parent
        visible: root.hasCanvasScene
        opacity: Math.max(0, 0.92 - root.scrollProgress * 0.34)
        renderStrategy: Canvas.Threaded

        property real phase: 0

        onPaint: {
            root.paintCount += 1;
            WeatherSceneRenderer.paintScene(getContext("2d"), root.canvasScene());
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
