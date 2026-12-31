import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import ".."
import qs.commons
import qs.ui
import qs.services
import qs.services.system
import qs.ui.m3 as M3

Rectangle {
    id: root

    Layout.fillWidth: true
    implicitHeight: width
    color: M3Tokens.color.m3surfaceContainer
    radius: LockMetrics.cardRadius
    clip: true

    GridLayout {
        anchors.fill: parent
        anchors.margins: LockMetrics.outerPadding
        rows: 2
        columns: 2
        rowSpacing: M3Tokens.spacing.large
        columnSpacing: M3Tokens.spacing.large

        ResourceTile {
            icon: "memory"
            value: Number(SystemMonitorService.cpu.usagePercent) / 100
            accent: M3Tokens.color.m3primary
        }

        ResourceTile {
            icon: "thermostat"
            value: Math.min(1, Math.max(0, (Number(SystemMonitorService.cpu.packageTemperatureCelsius) || Number(SystemMonitorService.cpu.temperatureCelsius)) / 90))
            accent: M3Tokens.color.m3secondary
        }

        ResourceTile {
            icon: "memory_alt"
            value: Number(SystemMonitorService.memory.usagePercent) / 100
            accent: M3Tokens.color.m3secondary
        }

        ResourceTile {
            icon: "hard_disk"
            value: (SystemMonitorService.disks.length > 0 ? Number(SystemMonitorService.disks[0].usagePercent) : 0) / 100
            accent: M3Tokens.color.m3tertiary
        }
    }

    component ResourceTile: Rectangle {
        id: tile

        property string icon: ""
        property real value: 0
        property real animatedValue: value
        property color accent: M3Tokens.color.m3primary
        readonly property real progressSize: Math.min(width, height)
        readonly property real progressPadding: Math.min(LockMetrics.resourceProgressPadding, progressSize * 0.42)
        readonly property real strokeSize: Math.min(LockMetrics.resourceProgressStroke, progressSize * 0.08)
        readonly property real progressValue: Math.max(1 / 360, Math.min(1, Math.max(0, animatedValue)))
        readonly property real arcRadius: Math.max(1, (progressSize - progressPadding - strokeSize) / 2)
        readonly property real gapAngle: ((LockMetrics.resourceProgressGap + strokeSize) / arcRadius) * (180 / Math.PI)

        Layout.fillWidth: true
        Layout.fillHeight: false
        implicitHeight: width
        color: M3Tokens.color.m3surfaceContainerHigh
        radius: LockMetrics.cardRadiusSmall

        Shape {
            id: circleShape

            anchors.fill: parent
            rotation: -90
            preferredRendererType: Shape.CurveRenderer
            asynchronous: true

            ShapePath {
                strokeColor: M3Tokens.color.m3surfaceContainerHighest
                strokeWidth: tile.strokeSize
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: tile.progressSize / 2
                    centerY: tile.progressSize / 2
                    radiusX: tile.arcRadius
                    radiusY: tile.arcRadius
                    startAngle: 360 * tile.progressValue + tile.gapAngle
                    sweepAngle: Math.max(-tile.gapAngle, 360 * (1 - tile.progressValue) - tile.gapAngle * 2)
                }
            }

            ShapePath {
                strokeColor: tile.accent
                strokeWidth: tile.strokeSize
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: tile.progressSize / 2
                    centerY: tile.progressSize / 2
                    radiusX: tile.arcRadius
                    radiusY: tile.arcRadius
                    startAngle: 0
                    sweepAngle: 360 * tile.progressValue
                }
            }
        }

        Text {
            anchors.centerIn: parent
            text: tile.icon
            renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
            font.hintingPreference: Font.PreferNoHinting
            color: tile.accent
            font.family: M3Tokens.font.iconOutlined
            font.pixelSize: Math.max(M3Tokens.size.iconL, tile.arcRadius * LockMetrics.resourceIconScale)
            font.weight: 600
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        Behavior on animatedValue {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }
    }
}
