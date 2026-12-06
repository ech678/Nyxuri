import QtQuick
import QtQuick.Shapes
import qs.commons

Item {
    id: root

    property color waveColor: Appearance.colors.colPrimary
    property color trackColor: waveColor
    property real trackOpacity: 0.28
    property real wavePortion: 0.72
    property real lineWidth: Math.max(2, Math.min(5, height * 0.22))
    property real gap: Math.max(8, lineWidth * 2.4)
    property real waveAmplitude: Math.max(1.2, height * 0.16)
    property real cycles: 4.2
    property real step: Math.max(4, width / 24)
    property int phaseDuration: 1500
    property bool flowing: true
    property real endDotSize: Math.max(3, lineWidth * 0.8)
    property color endDotColor: waveColor

    implicitHeight: 18

    Item {
        id: waveContainer

        anchors.fill: parent

        property real wavePhase: 0
        readonly property real centerY: height / 2
        readonly property real startX: root.lineWidth / 2
        readonly property real endX: Math.max(startX, Math.min(width - root.lineWidth / 2, width
                                                               * root.wavePortion))

        readonly property real trackStartX: Math.min(width - root.lineWidth / 2, endX + root.gap)
        readonly property real span: Math.max(1, endX - startX)
        readonly property real wavelength: span / Math.max(0.1, root.cycles)
        readonly property string wavePath: buildWavePath()

        function waveY(localX) {
            return centerY + Math.sin((localX / wavelength) * Math.PI * 2) * root.waveAmplitude;
        }

        function waveSlope(localX) {
            const angle = (localX / wavelength) * Math.PI * 2;
            const angleSlope = (Math.PI * 2) / wavelength;
            return root.waveAmplitude * Math.cos(angle) * angleSlope;
        }

        function buildWavePath() {
            if (endX <= startX || width <= 0 || height <= 0)
                return "";

            const minX = -root.lineWidth / 2;
            const maxX = span + wavelength + root.lineWidth / 2;
            let path = "M " + minX.toFixed(2) + " " + waveY(minX).toFixed(2);
            const sampleStep = Math.max(1, root.step);

            for (let x = minX; x < maxX; x += sampleStep) {
                const nextX = Math.min(maxX, x + sampleStep);
                const y0 = waveY(x);
                const y1 = waveY(nextX);
                const dx = nextX - x;
                const c1x = x + dx / 3;
                const c1y = y0 + waveSlope(x) * dx / 3;
                const c2x = nextX - dx / 3;
                const c2y = y1 - waveSlope(nextX) * dx / 3;

                path += " C " + c1x.toFixed(2) + " " + c1y.toFixed(2) + " " + c2x.toFixed(2) + " "
                        + c2y.toFixed(2) + " " + nextX.toFixed(2) + " " + y1.toFixed(2);
            }

            return path;
        }

        NumberAnimation on wavePhase {
            from: 0
            to: Math.PI * 2
            duration: root.phaseDuration
            loops: Animation.Infinite
            running: root.visible && root.flowing
        }

        Rectangle {
            x: waveContainer.trackStartX - root.lineWidth / 2
            y: waveContainer.centerY - root.lineWidth / 2
            width: Math.max(0, waveContainer.width - waveContainer.trackStartX + root.lineWidth / 2)
            height: root.lineWidth
            radius: height / 2
            color: root.trackColor
            opacity: root.trackOpacity
        }

        Item {
            x: waveContainer.startX - root.lineWidth / 2
            y: 0
            width: waveContainer.span + root.lineWidth
            height: waveContainer.height
            clip: true

            Shape {
                x: root.lineWidth / 2
                y: 0
                width: waveContainer.span + waveContainer.wavelength + root.lineWidth
                height: waveContainer.height
                preferredRendererType: Shape.CurveRenderer

                transform: Translate {
                    x: -(waveContainer.wavePhase / (Math.PI * 2)) * waveContainer.wavelength
                }

                ShapePath {
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    strokeWidth: root.lineWidth
                    strokeColor: root.waveColor
                    fillColor: "transparent"

                    PathSvg {
                        path: waveContainer.wavePath
                    }
                }
            }
        }

        Rectangle {
            width: root.endDotSize
            height: root.endDotSize
            radius: width / 2
            color: root.endDotColor
            opacity: 1
            antialiasing: true
            x: waveContainer.width - root.lineWidth / 2 - width / 2
            y: waveContainer.centerY - height / 2
        }
    }
}
