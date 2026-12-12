// Material 3 Expressive LinearWavyProgressIndicator (AndroidX Compose WavyProgressIndicator.kt).
import QtQuick
import qs.commons

Item {
    id: root

    property real progress: 0
    property bool animate: false
    property bool animationsEnabled: Appearance.animationsEnabled
    property bool indeterminate: false
    property bool transitionEnabled: false
    property color color: Appearance.colors.colPrimary
    property color trackColor: Appearance.applyAlpha(color, 0.30)

    property real determinateWavelength: 24
    property real indeterminateWavelength: 20
    property real waveLength: indeterminate ? indeterminateWavelength : determinateWavelength
    property real waveAmplitude: 4.5
    property real waveSpeed: waveLength
    property real strokeWidth: 4
    property real trackStrokeWidth: strokeWidth
    property real gapSize: 4
    property real stopSize: 4
    property real handleGap: 0
    property real amplitudeMultiplier: 1.0
    property bool useProgressAmplitudeRamp: true

    property real waveOffset: 0
    readonly property real phase: waveOffset * waveLength
    property real amplitudeFraction: root.animate ? 1.0 : 0.0
    readonly property bool animating: waveAnim.running || indeterminateAnim.running || ampAnim.running

    property real _indeterminateProgress: 0.25

    implicitHeight: Math.max(20, Math.ceil(waveAmplitude * 2 + Math.max(strokeWidth, trackStrokeWidth) + 6))

    Behavior on amplitudeFraction {
        enabled: root.animationsEnabled && root.visible
        NumberAnimation {
            id: ampAnim

            duration: 500
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.animate ? [0.05, 0.7, 0.1, 1.0, 1.0, 1.0] : [0.2, 0.0, 0.0, 1.0, 1.0, 1.0]
        }
    }

    NumberAnimation {
        id: waveAnim

        target: root
        property: "waveOffset"
        from: 0
        to: 1
        duration: Math.max(16, Math.round(1000 * Math.max(0.01, root.waveLength) / Math.max(0.01, Math.abs(root.waveSpeed))))
        loops: Animation.Infinite
        running: root.visible && root.animationsEnabled && root.animate && root.waveSpeed !== 0 && root.waveAmplitude > 0 && root.strokeWidth > 0 && root.width > 0 && root.height > 0
    }

    NumberAnimation {
        id: indeterminateAnim

        target: root
        property: "_indeterminateProgress"
        from: 0
        to: 1
        duration: 1800
        loops: Animation.Infinite
        running: root.visible && root.animationsEnabled && root.animate && root.indeterminate && root.width > 0 && root.height > 0
    }

    function _clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function _cubicPointX(c, t) {
        const u = 1 - t;
        return u * u * u * c.a0x + 3 * u * u * t * c.c0x + 3 * u * t * t * c.c1x + t * t * t * c.a1x;
    }

    function _splitCubic(c, t) {
        const u = 1 - t;
        const p01x = u * c.a0x + t * c.c0x;
        const p01y = u * c.a0y + t * c.c0y;
        const p12x = u * c.c0x + t * c.c1x;
        const p12y = u * c.c0y + t * c.c1y;
        const p23x = u * c.c1x + t * c.a1x;
        const p23y = u * c.c1y + t * c.a1y;
        const p012x = u * p01x + t * p12x;
        const p012y = u * p01y + t * p12y;
        const p123x = u * p12x + t * p23x;
        const p123y = u * p12y + t * p23y;
        const midX = u * p012x + t * p123x;
        const midY = u * p012y + t * p123y;
        return {
            first: {
                a0x: c.a0x,
                a0y: c.a0y,
                c0x: p01x,
                c0y: p01y,
                c1x: p012x,
                c1y: p012y,
                a1x: midX,
                a1y: midY
            },
            second: {
                a0x: midX,
                a0y: midY,
                c0x: p123x,
                c0y: p123y,
                c1x: p23x,
                c1y: p23y,
                a1x: c.a1x,
                a1y: c.a1y
            }
        };
    }

    function _parameterAtX(c, x) {
        if (x <= c.a0x)
            return 0;
        if (x >= c.a1x)
            return 1;
        let lo = 0;
        let hi = 1;
        for (let i = 0; i < 24; i++) {
            const mid = (lo + hi) * 0.5;
            if (_cubicPointX(c, mid) < x)
                lo = mid;
            else
                hi = mid;
        }
        return (lo + hi) * 0.5;
    }

    function _cubicBezierY(p1x, p1y, p2x, p2y, x) {
        if (x <= 0)
            return 0;
        if (x >= 1)
            return 1;
        let t = x;
        for (let i = 0; i < 8; i++) {
            const u = 1 - t;
            const bx = 3 * u * u * t * p1x + 3 * u * t * t * p2x + t * t * t;
            const dbx = 3 * u * u * p1x + 6 * u * t * (p2x - p1x) + 3 * t * t * (1 - p2x);
            if (Math.abs(dbx) < 1e-6)
                break;
            t = _clamp(t - (bx - x) / dbx, 0, 1);
        }
        const u = 1 - t;
        return 3 * u * u * t * p1y + 3 * u * t * t * p2y + t * t * t;
    }

    function _indicatorAmplitude(p) {
        if (root.indeterminate || !root.useProgressAmplitudeRamp)
            return 1.0;
        if (p <= 0.005 || p >= 0.999)
            return 0.0;
        if (p < 0.05)
            return _clamp((p - 0.005) / (0.05 - 0.005), 0, 1);
        if (p > 0.95)
            return _clamp((0.995 - p) / (0.995 - 0.95), 0, 1);
        return 1.0;
    }

    function _appendWaveRange(subpaths, left, right, start, half, center, amp) {
        if (right <= left + 0.05)
            return false;
        if (amp <= 0.05) {
            subpaths.push({
                startX: left,
                startY: center,
                segments: [
                    {
                        type: "L",
                        x: right,
                        y: center
                    }
                ]
            });
            return false;
        }
        // AndroidX Compose WavyProgressIndicator.kt cubic sine approximation constant
        const k = 1 - 2 / Math.PI;
        let subpath = null;
        let sign = 1;
        let y0 = sign * amp;
        for (let x = start; x < right; x += half) {
            sign = -sign;
            const y1 = sign * amp;
            if (x + half > left) {
                const curve = {
                    a0x: x,
                    a0y: center + y0,
                    c0x: x + k * half,
                    c0y: center + y0,
                    c1x: x + (1 - k) * half,
                    c1y: center + y1,
                    a1x: x + half,
                    a1y: center + y1
                };
                const a = _parameterAtX(curve, left);
                const b = _parameterAtX(curve, right);
                if (b - a > 1e-5) {
                    let part = b < 1 ? _splitCubic(curve, b).first : curve;
                    if (a > 0 && b > 0)
                        part = _splitCubic(part, a / b).second;
                    if (subpath === null) {
                        subpath = {
                            startX: part.a0x,
                            startY: part.a0y,
                            segments: []
                        };
                    }
                    subpath.segments.push({
                        type: "C",
                        c0x: part.c0x,
                        c0y: part.c0y,
                        c1x: part.c1x,
                        c1y: part.c1y,
                        a1x: part.a1x,
                        a1y: part.a1y
                    });
                }
            }
            y0 = y1;
        }
        if (subpath !== null && subpath.segments.length > 0) {
            subpaths.push(subpath);
            return true;
        }
        return false;
    }

    function _appendLineRange(lines, left, right, center) {
        if (right <= left + 0.05)
            return;
        lines.push({
            x0: left,
            y0: center,
            x1: right,
            y1: center
        });
    }

    function _indeterminateFraction(elapsedMs, delay, dur, p1x, p1y, p2x, p2y) {
        const f = _clamp((elapsedMs - delay) / dur, 0, 1);
        return _cubicBezierY(p1x, p1y, p2x, p2y, f);
    }

    function _computeGeometry(wOpt, hOpt) {
        const w = wOpt !== undefined ? wOpt : (waveCanvas.width > 0 ? waveCanvas.width : root.width);
        const h = hOpt !== undefined ? hOpt : (waveCanvas.height > 0 ? waveCanvas.height : root.height);
        if (!Number.isFinite(w) || !Number.isFinite(h) || w <= 0 || h <= 0 || !Number.isFinite(root.waveLength) || root.waveLength <= 0 || !Number.isFinite(root.waveAmplitude) || root.waveAmplitude < 0) {
            return {
                valid: false,
                minX: 0,
                maxX: 0,
                center: 0,
                activeSubpaths: [],
                inactiveLines: [],
                hasCurves: false,
                activeRange: null
            };
        }

        const pad = Math.max(root.strokeWidth, root.trackStrokeWidth) * 0.5;
        const minX = pad;
        const maxX = w - pad;
        const usable = Math.max(0, maxX - minX);
        if (usable <= 0) {
            return {
                valid: false,
                minX: minX,
                maxX: maxX,
                center: h * 0.5,
                activeSubpaths: [],
                inactiveLines: [],
                hasCurves: false,
                activeRange: null
            };
        }

        const center = h * 0.5;
        const wavelength = Math.max(root.waveLength, w / 4096);
        const half = wavelength * 0.5;
        const rawOffset = root.waveSpeed >= 0 ? root.waveOffset : -root.waveOffset;
        const normOffset = ((rawOffset % 1) + 1) % 1;
        // Positive waveSpeed shifts crests forward (left-to-right) by 1 wavelength per cycle.
        const start = (normOffset - 1) * wavelength;

        const p = _clamp(Number(root.progress) || 0, 0, 1);
        const amp = root.waveAmplitude * _clamp(root.amplitudeMultiplier, 0, 1) * _clamp(root.amplitudeFraction, 0, 1) * _indicatorAmplitude(p);

        const activeSubpaths = [];
        const inactiveLines = [];
        let hasCurves = false;
        let activeRange = null;

        if (root.indeterminate) {
            const cyc = (((root._indeterminateProgress % 1) + 1) % 1) * 1800;
            const h1 = _indeterminateFraction(cyc, 0, 750, 0.2, 0.0, 0.8, 1.0);
            const t1 = _indeterminateFraction(cyc, 333, 850, 0.4, 0.0, 1.0, 1.0);
            const h2 = _indeterminateFraction(cyc, 1000, 567, 0.0, 0.0, 0.65, 1.0);
            const t2 = _indeterminateFraction(cyc, 1267, 533, 0.1, 0.0, 0.45, 1.0);

            const rawBars = [];
            if (h1 - t1 > 0.005)
                rawBars.push([minX + t1 * usable, minX + h1 * usable]);
            if (h2 - t2 > 0.005)
                rawBars.push([minX + t2 * usable, minX + h2 * usable]);
            rawBars.sort((a, b) => a[0] - b[0]);

            const bars = [];
            for (let i = 0; i < rawBars.length; i++) {
                const b = rawBars[i];
                if (bars.length === 0 || b[0] > bars[bars.length - 1][1])
                    bars.push([b[0], b[1]]);
                else
                    bars[bars.length - 1][1] = Math.max(bars[bars.length - 1][1], b[1]);
            }

            const gapInset = root.gapSize + root.strokeWidth;
            let cursor = minX;
            for (let i = 0; i < bars.length; i++) {
                const bStart = bars[i][0];
                const bEnd = bars[i][1];
                if (_appendWaveRange(activeSubpaths, bStart, bEnd, start, half, center, amp))
                    hasCurves = true;
                if (activeRange === null)
                    activeRange = [bStart, bEnd];
                else
                    activeRange = [Math.min(activeRange[0], bStart), Math.max(activeRange[1], bEnd)];

                const trackEnd = bStart - gapInset;
                const trackStart = i === 0 ? minX : cursor + gapInset;
                if (trackEnd > trackStart + 0.5)
                    _appendLineRange(inactiveLines, trackStart, trackEnd, center);
                cursor = bEnd;
            }
            const tailStart = bars.length > 0 ? cursor + gapInset : minX;
            if (maxX > tailStart + 0.5)
                _appendLineRange(inactiveLines, tailStart, maxX, center);
        } else {
            const splitX = minX + usable * p;
            let activeEnd;
            let inactiveStart;
            if (root.handleGap > 0) {
                activeEnd = Math.min(maxX, splitX - root.handleGap);
                inactiveStart = Math.max(minX, splitX + root.handleGap);
            } else {
                activeEnd = splitX;
                inactiveStart = p > 0 ? splitX + root.gapSize + root.strokeWidth : minX;
            }

            if (activeEnd > minX + 0.5) {
                if (_appendWaveRange(activeSubpaths, minX, activeEnd, start, half, center, amp))
                    hasCurves = true;
                activeRange = [minX, activeEnd];
            }

            if (maxX > inactiveStart + 0.5)
                _appendLineRange(inactiveLines, inactiveStart, maxX, center);
        }

        return {
            valid: true,
            minX: minX,
            maxX: maxX,
            center: center,
            activeSubpaths: activeSubpaths,
            inactiveLines: inactiveLines,
            hasCurves: hasCurves,
            activeRange: activeRange
        };
    }

    function _requestRepaint() {
        waveCanvas.requestPaint();
    }

    onWidthChanged: _requestRepaint()
    onHeightChanged: _requestRepaint()
    onVisibleChanged: _requestRepaint()
    onProgressChanged: _requestRepaint()
    onIndeterminateChanged: _requestRepaint()
    onDeterminateWavelengthChanged: {
        if (waveAnim.running)
            waveAnim.restart();
        _requestRepaint();
    }
    onIndeterminateWavelengthChanged: {
        if (waveAnim.running)
            waveAnim.restart();
        _requestRepaint();
    }
    onWaveLengthChanged: {
        if (waveAnim.running)
            waveAnim.restart();
        _requestRepaint();
    }
    onWaveAmplitudeChanged: _requestRepaint()
    onWaveSpeedChanged: {
        if (waveAnim.running)
            waveAnim.restart();
        _requestRepaint();
    }
    onStrokeWidthChanged: _requestRepaint()
    onTrackStrokeWidthChanged: _requestRepaint()
    onGapSizeChanged: _requestRepaint()
    onStopSizeChanged: _requestRepaint()
    onHandleGapChanged: _requestRepaint()
    onAmplitudeMultiplierChanged: _requestRepaint()
    onUseProgressAmplitudeRampChanged: _requestRepaint()
    onTransitionEnabledChanged: _requestRepaint()
    onColorChanged: _requestRepaint()
    onTrackColorChanged: _requestRepaint()
    onWaveOffsetChanged: _requestRepaint()
    onAmplitudeFractionChanged: _requestRepaint()
    on_IndeterminateProgressChanged: _requestRepaint()

    Canvas {
        id: waveCanvas

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: root.height > 0 ? Math.min(root.height, Math.max(20, Math.ceil(root.waveAmplitude * 2 + Math.max(root.strokeWidth, root.trackStrokeWidth) + 6))) : 20
        renderTarget: Canvas.Image
        antialiasing: true
        smooth: true

        onAvailableChanged: {
            if (available)
                requestPaint();
        }

        onPaint: {
            const ctx = getContext("2d");
            if (!ctx || width <= 0 || height <= 0)
                return;

            ctx.clearRect(0, 0, width, height);

            const geom = root._computeGeometry(width, height);
            if (!geom.valid)
                return;

            if (root.trackStrokeWidth > 0 && geom.inactiveLines.length > 0) {
                ctx.strokeStyle = root.trackColor;
                ctx.lineWidth = root.trackStrokeWidth;
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                ctx.beginPath();
                for (let i = 0; i < geom.inactiveLines.length; i++) {
                    const line = geom.inactiveLines[i];
                    ctx.moveTo(line.x0, line.y0);
                    ctx.lineTo(line.x1, line.y1);
                }
                ctx.stroke();
            }

            if (root.strokeWidth > 0 && geom.activeSubpaths.length > 0) {
                ctx.strokeStyle = root.color;
                ctx.lineWidth = root.strokeWidth;
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                ctx.beginPath();
                for (let i = 0; i < geom.activeSubpaths.length; i++) {
                    const sp = geom.activeSubpaths[i];
                    ctx.moveTo(sp.startX, sp.startY);
                    for (let j = 0; j < sp.segments.length; j++) {
                        const seg = sp.segments[j];
                        if (seg.type === "C")
                            ctx.bezierCurveTo(seg.c0x, seg.c0y, seg.c1x, seg.c1y, seg.a1x, seg.a1y);
                        else
                            ctx.lineTo(seg.x, seg.y);
                    }
                }
                ctx.stroke();
            }

            if (!root.indeterminate && root.stopSize > 0 && root.progress < 0.98) {
                ctx.fillStyle = root.color;
                ctx.beginPath();
                ctx.arc(geom.maxX, geom.center, root.stopSize * 0.5, 0, Math.PI * 2);
                ctx.fill();
            }
        }
    }
}
