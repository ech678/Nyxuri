import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import "../../services/BarDefaults.js" as BarDefaults
import "BarStyle.js" as BarStyle

// Real-time miniature preview reflecting Bar morphology (standard / floating /
// framed), canvas (backplate, lanePill), widget capsule style (capsule / fused
// / flat), circular single-icon widgets, and reversible capsuleGroup clusters.
Rectangle {
    id: root

    readonly property var axes: PersonalizationConfig.barAxes
    readonly property var style: BarStyle.resolve(root.axes)
    readonly property bool isVertical: root.axes.position === "left" || root.axes.position === "right"
    readonly property bool isBottom: root.axes.position === "bottom"
    readonly property bool isRight: root.axes.position === "right"
    readonly property color resolvedSurface: PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, root.axes)
    readonly property color capsuleBaseFill: {
        if (root.style.isFlat || root.style.isTransparent)
            return "transparent";
        if (root.style.tint)
            return Appearance.colors.colPrimaryContainer;
        const g = String(root.style.groupColor || "");
        if (BarDefaults.isCustomColor(g))
            return g;
        switch (g) {
        case "surfaceContainerLowest":
            return Appearance.m3colors.m3surfaceContainerLowest;
        case "surfaceContainerLow":
            return Appearance.m3colors.m3surfaceContainerLow;
        case "surfaceContainer":
            return Appearance.m3colors.m3surfaceContainer;
        case "surfaceContainerHigh":
            return Appearance.m3colors.m3surfaceContainerHigh;
        case "surfaceContainerHighest":
            return Appearance.m3colors.m3surfaceContainerHighest;
        case "primaryContainer":
            return Appearance.m3colors.m3primaryContainer;
        case "secondaryContainer":
            return Appearance.m3colors.m3secondaryContainer;
        case "tertiaryContainer":
            return Appearance.m3colors.m3tertiaryContainer;
        case "layer0":
            return Appearance.colors.colLayer0;
        default:
            return Appearance.colors.colLayer1;
        }
    }
    readonly property color capsuleOutlineResolved: PersonalizationConfig.barWidgetOutlineColor(Appearance.colors.colOutline, root.axes)
    readonly property color previewInkColor: {
        const raw = String(root.axes.widgetTextColor || "");
        if (BarDefaults.isCustomColor(raw))
            return raw;
        switch (raw) {
        case "primary":
            return Appearance.m3colors.m3primary;
        case "secondary":
            return Appearance.m3colors.m3secondary;
        case "tertiary":
            return Appearance.m3colors.m3tertiary;
        case "onSurface":
            return Appearance.m3colors.m3onSurface;
        case "onSurfaceVariant":
            return Appearance.m3colors.m3onSurfaceVariant;
        case "onPrimaryContainer":
            return Appearance.m3colors.m3onPrimaryContainer;
        case "onSecondaryContainer":
            return Appearance.m3colors.m3onSecondaryContainer;
        case "onTertiaryContainer":
            return Appearance.m3colors.m3onTertiaryContainer;
        default:
            return Appearance.colors.colOnLayer1;
        }
    }
    readonly property color capsuleFill: Qt.alpha(root.capsuleBaseFill, root.style.isFlat || root.style.isTransparent ? 0 : (root.axes.widgetTransparency ?? 1.0))

    implicitHeight: 96
    radius: Appearance.rounding.normal
    color: Appearance.m3colors.m3surfaceContainerLowest
    border.width: 1
    border.color: Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.4)
    clip: true

    // Subtle simulated wallpaper gradient backdrop so transparent floating bars read clearly.
    Rectangle {
        id: monitorFrame
        anchors.fill: parent
        anchors.margins: 6
        radius: Appearance.rounding.small
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(Appearance.m3colors.m3primaryContainer, 0.28) }
            GradientStop { position: 1.0; color: Qt.alpha(Appearance.m3colors.m3surfaceContainerHigh, 0.45) }
        }
        border.width: 1
        border.color: Qt.alpha(Appearance.m3colors.m3outline, 0.25)
        clip: true

        // Framed border simulation
        Rectangle {
            visible: root.style.isFramed
            anchors.fill: parent
            color: "transparent"
            border.width: Math.max(3, Math.round((root.axes.frameThickness ?? 8) * 0.45))
            border.color: Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97)
            radius: parent.radius
        }

        // Bar simulation bar strip
        Rectangle {
            id: previewBar
            readonly property real pad: root.style.isFloating ? Math.max(3, Math.min(8, Math.round((root.axes.edgeMargin ?? 8) * 0.45))) : 0
            x: root.isVertical ? (root.isRight ? parent.width - width - pad : pad) : pad
            y: root.isVertical ? pad : (root.isBottom ? parent.height - height - pad : pad)
            width: root.isVertical ? 22 : Math.max(60, parent.width - pad * 2)
            height: root.isVertical ? Math.max(40, parent.height - pad * 2) : 22
            radius: root.style.isFloating ? (root.axes.squareCorners ? 0 : Math.min(10, (root.axes.radius >= 0 ? root.axes.radius : 8))) : 0
            color: root.style.showBackplateFill ? Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97) : "transparent"
            border.width: root.axes.borderEnabled && root.style.showBackplateFill ? 1 : 0
            border.color: PersonalizationConfig.barSurfaceBorderColor(Appearance.colors.colOutlineVariant, root.axes)

            component PreviewCapsule: Rectangle {
                property bool wide: false
                property bool isGroup: false
                property color accentFill: root.capsuleFill
                readonly property real capSize: Math.max(10, Math.round(16 - (root.axes.capsuleVerticalInset ?? 4) * 0.5))
                readonly property real capR: root.axes.squareCorners ? 0 : (root.axes.capsuleRadius === "px" ? Math.min(capSize / 2, Math.max(0, (root.axes.widgetRadius >= 0 ? root.axes.widgetRadius : 6) * 0.55)) : (root.axes.capsuleRadius === "rounded" ? 4 : capSize / 2))

                implicitWidth: root.isVertical ? capSize : (isGroup ? 30 : (wide ? 26 : capSize))
                implicitHeight: root.isVertical ? (isGroup ? 24 : (wide ? 20 : capSize)) : capSize
                radius: root.style.isFused && !isGroup ? Math.min(capR, 4) : capR
                color: accentFill
                border.width: root.axes.widgetOutlineEnabled && !root.style.isFlat ? Math.max(1, Math.round((root.axes.widgetOutlineThickness ?? 1) * 0.6)) : 0
                border.color: root.capsuleOutlineResolved

                Row {
                    anchors.centerIn: parent
                    spacing: 2
                    visible: !root.isVertical && isGroup
                    Rectangle { width: 5; height: 5; radius: 2.5; color: root.previewInkColor }
                    Rectangle { width: 10; height: 5; radius: 2.5; color: Appearance.colors.colPrimary }
                    Rectangle { width: 5; height: 5; radius: 2.5; color: root.previewInkColor }
                }
            }

            // Horizontal lanes
            RowLayout {
                visible: !root.isVertical
                anchors.fill: parent
                anchors.leftMargin: 5
                anchors.rightMargin: 5
                spacing: 4

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: leftRow.implicitWidth + (root.style.lanePill ? 6 : 0)
                    implicitHeight: 16
                    radius: root.axes.squareCorners ? 0 : 8
                    color: root.style.lanePill ? Qt.alpha(root.resolvedSurface, 0.85) : "transparent"

                    Row {
                        id: leftRow
                        anchors.centerIn: parent
                        spacing: root.style.isFused ? 2 : 4
                        PreviewCapsule { accentFill: root.style.tint ? Appearance.colors.colPrimary : root.capsuleFill }
                        PreviewCapsule { wide: true }
                    }
                }

                Item { Layout.fillWidth: true }

                PreviewCapsule {
                    wide: true
                    Layout.alignment: Qt.AlignVCenter
                    accentFill: root.style.tint ? Appearance.colors.colSecondaryContainer : root.capsuleFill
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: rightRow.implicitWidth + (root.style.lanePill ? 6 : 0)
                    implicitHeight: 16
                    radius: root.axes.squareCorners ? 0 : 8
                    color: root.style.lanePill ? Qt.alpha(root.resolvedSurface, 0.85) : "transparent"

                    Row {
                        id: rightRow
                        anchors.centerIn: parent
                        spacing: root.style.isFused ? 2 : 4
                        PreviewCapsule {
                            isGroup: true
                            accentFill: root.style.tint ? Appearance.colors.colTertiaryContainer : root.capsuleFill
                        }
                        PreviewCapsule {}
                        PreviewCapsule {}
                    }
                }
            }

            // Vertical lanes
            ColumnLayout {
                visible: root.isVertical
                anchors.fill: parent
                anchors.topMargin: 5
                anchors.bottomMargin: 5
                spacing: 3

                PreviewCapsule { Layout.alignment: Qt.AlignHCenter }
                Item { Layout.fillHeight: true }
                PreviewCapsule { wide: true; Layout.alignment: Qt.AlignHCenter }
                Item { Layout.fillHeight: true }
                PreviewCapsule { isGroup: true; Layout.alignment: Qt.AlignHCenter }
                PreviewCapsule { Layout.alignment: Qt.AlignHCenter }
            }
        }
    }
}
