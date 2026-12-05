// Adapted from QmlMaterial (MIT) and AOSP SystemUI (Apache-2.0) SquigglyProgress.
import QtQuick
import QtQuick.Shapes
import qs.commons

Item {
    id: root

    property real progress: 0
    property bool animate: false
    property bool animationsEnabled: Appearance.animationsEnabled
    property bool transitionEnabled: false
    property color color: Appearance.colors.colPrimary
    property color trackColor: Appearance.applyAlpha(color, 77 / 255)
    property real waveLength: 20
    property real waveAmplitude: 1.5
    property real waveSpeed: 8
    property real strokeWidth: 2

    property real phase: 0
    property real amplitudeFraction: 0
    readonly property bool animating: frameTicker.running

    property bool _heightAnimating: false
    property real _animFrom: 0
    property real _animElapsedMs: 0
    property var _geometry: ({ active: "", inactive: "", startCapY: height / 2, valid: false })

    implicitHeight: 16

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
            first: { a0x: c.a0x, a0y: c.a0y, c0x: p01x, c0y: p01y, c1x: p012x, c1y: p012y, a1x: midX, a1y: midY },
            second: { a0x: midX, a0y: midY, c0x: p123x, c0y: p123y, c1x: p23x, c1y: p23y, a1x: c.a1x, a1y: c.a1y }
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

    function _appendSegment(segments, curve, left, right) {
        if (right <= left || curve.a1x <= left || curve.a0x >= right)
            return;
        const a = _parameterAtX(curve, left);
        const b = _parameterAtX(curve, right);
        let part = b < 1 ? _splitCubic(curve, b).first : curve;
        if (a > 0 && b > 0)
            part = _splitCubic(part, a / b).second;
        if (segments.length === 0)
            segments.push("M " + part.a0x.toFixed(2) + " " + part.a0y.toFixed(2));
        segments.push("C " + part.c0x.toFixed(2) + " " + part.c0y.toFixed(2) + " "
                      + part.c1x.toFixed(2) + " " + part.c1y.toFixed(2) + " "
                      + part.a1x.toFixed(2) + " " + part.a1y.toFixed(2));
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

    function _computeGeometry() {
        const w = root.width;
        const h = root.height;
        if (!Number.isFinite(w) || !Number.isFinite(h) || w <= 0 || h <= 0
                || !Number.isFinite(root.waveLength) || root.waveLength <= 0
                || !Number.isFinite(root.waveAmplitude) || root.waveAmplitude < 0) {
            return { active: "", inactive: "", startCapY: h * 0.5, valid: false };
        }

        const p = _clamp(Number(root.progress) || 0, 0, 1);
        const end = w * p;
        const wavelength = Math.max(root.waveLength, w / 4096);
        const ph = ((root.phase % wavelength) + wavelength) % wavelength;
        const start = -ph - wavelength * 0.5;
        const waveEnd = root.transitionEnabled ? w : end;
        const transitionEnd = w * (p > 0.6 ? p : 0.2 + p * 2 / 3);
        const amp = root.waveAmplitude * _clamp(root.amplitudeFraction, 0, 1);
        const center = h * 0.5;
        const half = wavelength * 0.5;

        const sample = (x, s) => {
            const coeff = root.transitionEnabled
                  ? _clamp((transitionEnd + 0.75 * wavelength - x) / (1.5 * wavelength), 0, 1)
                  : 1;
            return s * amp * coeff;
        };

        const activeSegs = [];
        const inactiveSegs = [];
        let sign = 1;
        let y = sample(start, sign);

        for (let x = start; x < waveEnd; x += half) {
            sign = -sign;
            const nextY = sample(x + half, sign);
            const curve = {
                a0x: x, a0y: center + y,
                c0x: x + half * 0.5, c0y: center + y,
                c1x: x + half * 0.5, c1y: center + nextY,
                a1x: x + half, a1y: center + nextY
            };
            _appendSegment(activeSegs, curve, 0, end);
            if (root.transitionEnabled)
                _appendSegment(inactiveSegs, curve, end, w);
            y = nextY;
        }

        if (!root.transitionEnabled && end < w) {
            inactiveSegs.push("M " + end.toFixed(2) + " " + center.toFixed(2));
            inactiveSegs.push("L " + w.toFixed(2) + " " + center.toFixed(2));
        }

        const startCapY = center + Math.cos(Math.abs(start) / wavelength * 2 * Math.PI) * amp;
        return {
            active: activeSegs.join(" "),
            inactive: inactiveSegs.join(" "),
            startCapY: startCapY,
            valid: true
        };
    }

    function _rebuild() {
        root._geometry = _computeGeometry();
    }

    onWidthChanged: _rebuild()
    onHeightChanged: _rebuild()
    onProgressChanged: _rebuild()
    onWaveLengthChanged: _rebuild()
    onWaveAmplitudeChanged: _rebuild()
    onTransitionEnabledChanged: _rebuild()
    onPhaseChanged: _rebuild()
    onAmplitudeFractionChanged: _rebuild()

    onAnimateChanged: {
        _animFrom = amplitudeFraction;
        _animElapsedMs = 0;
        if (!animationsEnabled) {
            _heightAnimating = false;
            amplitudeFraction = animate ? 1 : 0;
        } else {
            _heightAnimating = true;
        }
        _rebuild();
    }

    onAnimationsEnabledChanged: {
        if (!animationsEnabled) {
            _heightAnimating = false;
            amplitudeFraction = animate ? 1 : 0;
            _rebuild();
        }
    }

    Component.onCompleted: {
        if (!animationsEnabled)
            amplitudeFraction = animate ? 1 : 0;
        _rebuild();
    }

    FrameAnimation {
        id: frameTicker

        running: root.visible && root.animationsEnabled && root.width > 0 && root.height > 0
                 && (root._heightAnimating
                     || (root.animate && root.waveSpeed > 0 && root.waveAmplitude > 0 && root.strokeWidth > 0))
        onTriggered: {
            const ms = frameTime * 1000;
            if (!Number.isFinite(ms) || ms < 0)
                return;

            if (root.animate && root.waveSpeed > 0) {
                const wl = Math.max(0.01, root.waveLength);
                root.phase = (root.phase + ((ms % (1000 * wl / root.waveSpeed)) * root.waveSpeed / 1000)) % wl;
            }

            if (root._heightAnimating) {
                root._animElapsedMs += ms;
                const delay = root.animate ? 60 : 0;
                const duration = root.animate ? 800 : 550;
                const fraction = root._clamp((root._animElapsedMs - delay) / duration, 0, 1);
                const eased = root.animate
                      ? root._cubicBezierY(0.05, 0.7, 0.1, 1.0, fraction)
                      : root._cubicBezierY(0.0, 0.0, 0.0, 1.0, fraction);
                const target = root.animate ? 1.0 : 0.0;
                root.amplitudeFraction = root._animFrom + (target - root._animFrom) * eased;
                root._heightAnimating = fraction < 1;
            }
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: root._geometry.valid && root._geometry.inactive.length > 0 && root.strokeWidth > 0

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.trackColor
            strokeWidth: root.strokeWidth
            capStyle: root.transitionEnabled ? ShapePath.FlatCap : ShapePath.RoundCap

            PathSvg {
                path: root._geometry.inactive
            }
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: root._geometry.valid && root._geometry.active.length > 0 && root.strokeWidth > 0

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.color
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.FlatCap

            PathSvg {
                path: root._geometry.active
            }
        }
    }

    Rectangle {
        visible: root._geometry.valid && root.progress > 0 && root.strokeWidth > 0
        width: root.strokeWidth
        height: root.strokeWidth
        radius: width * 0.5
        color: root.color
        x: -width * 0.5
        y: root._geometry.startCapY - height * 0.5
    }
}
