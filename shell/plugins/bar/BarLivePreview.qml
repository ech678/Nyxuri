import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import "../../services/BarDefaults.js" as BarDefaults
import "BarStyle.js" as BarStyle

// Live miniature desktop + bar preview card for GeneralBarPage: reflects the
// active barConfig's position, shellMode (including Framed), backplate,
// lanePill, tint, widgetStyle, capsuleRadius, edgeMargin, surfaceColor,
// groupColor, opacity, border and shadow in real time.
ConnectedRect {
    id: root

    readonly property var barConfig: PersonalizationConfig.activeBarConfig()
    readonly property var axes: root.barConfig ? root.barConfig.axes : BarDefaults.DEFAULTS
    readonly property var style: BarStyle.resolve(root.axes)
    readonly property string position: root.axes.position ?? "top"
    readonly property bool isVertical: root.position === "left" || root.position === "right"
    readonly property color resolvedSurface: PersonalizationConfig.resolvedBarSurfaceColor(Appearance.colors.colLayer0, root.axes)
    readonly property color resolvedCapsule: {
        const name = root.axes.groupColor ?? "layer1";
        if (name === "transparent")
            return "transparent";
        if (BarDefaults.isCustomColor(String(name)))
            return String(name);
        const key = `col${name.charAt(0).toUpperCase()}${name.slice(1)}`;
        return Appearance.colors[key] ?? Appearance.colors.colLayer1;
    }

    first: true
    last: true
    Layout.fillWidth: true
    implicitHeight: 96

    Rectangle {
        id: desktopCanvas

        anchors.fill: parent
        anchors.margins: NexusStyle.padding.small
        radius: NexusStyle.rounding.medium
        color: Appearance.m3colors.m3surfaceContainerLowest
        border.width: 1
        border.color: Appearance.m3colors.m3outlineVariant
        clip: true

        // Subtle wallpaper gradient hint
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Qt.alpha(Appearance.m3colors.m3primaryContainer, 0.25)
                }
                GradientStop {
                    position: 1.0
                    color: Qt.alpha(Appearance.m3colors.m3tertiaryContainer, 0.2)
                }
            }
        }

        // Framed border simulation
        Rectangle {
            visible: root.style.isFramed
            anchors.fill: parent
            color: "transparent"
            border.width: Math.max(3, Math.round((root.axes.frameThickness ?? 8) * 0.45))
            border.color: Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97)
            radius: parent.radius
        }

        // Miniature Bar
        Rectangle {
            id: previewBar

            readonly property real pad: root.style.isFramed ? 0 : Math.min(10, Math.round((root.axes.edgeMargin ?? 12) * 0.45))
            readonly property real sidePad: root.style.isFramed ? 0 : Math.min(16, Math.round(PersonalizationConfig.resolvedBarSideMargin(root.axes) * 0.45))
            readonly property real barThick: Math.max(12, Math.min(24, Math.round((root.isVertical ? (root.axes.verticalThickness ?? 36) : (root.axes.barThickness ?? 36)) * 0.5)))

            x: root.isVertical ? (root.position === "right" ? parent.width - width - pad : pad) : sidePad
            y: root.isVertical ? sidePad : (root.position === "bottom" ? parent.height - height - pad : pad)
            width: root.isVertical ? barThick : Math.max(40, parent.width - sidePad * 2)
            height: root.isVertical ? Math.max(24, parent.height - sidePad * 2) : barThick
            radius: root.style.isFloating ? Math.min(height / 2, NexusStyle.rounding.small) : 0
            color: root.style.showBackplateFill ? Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97) : "transparent"
            border.width: root.axes.borderEnabled && root.style.showBackplateFill ? 1 : 0
            border.color: PersonalizationConfig.barSurfaceBorderColor(Appearance.colors.colOutlineVariant, root.axes)

            // Left / Middle / Right preview capsules
            RowLayout {
                visible: !root.isVertical
                anchors.fill: parent
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                spacing: 4

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    width: 28
                    height: previewBar.height - 4
                    radius: root.style.capsuleRadius === "rounded" ? 4 : height / 2
                    color: root.style.lanePill ? Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97) : (root.style.isFlat ? "transparent" : (root.style.tint ? Appearance.colors.colPrimaryContainer : root.resolvedCapsule))
                    border.width: root.axes.widgetOutlineEnabled ? 1 : 0
                    border.color: Appearance.colors.colOutline
                }

                Item {
                    Layout.fillWidth: true
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    width: 42
                    height: previewBar.height - 4
                    radius: height / 2
                    color: root.style.lanePill ? Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97) : (root.style.isFlat ? "transparent" : (root.style.tint ? Appearance.colors.colSecondaryContainer : root.resolvedCapsule))
                }

                Item {
                    Layout.fillWidth: true
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    width: 34
                    height: previewBar.height - 4
                    radius: root.style.capsuleRadius === "rounded" ? 4 : height / 2
                    color: root.style.lanePill ? Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97) : (root.style.isFlat ? "transparent" : (root.style.tint ? Appearance.colors.colTertiaryContainer : root.resolvedCapsule))
                    border.width: root.axes.widgetOutlineEnabled ? 1 : 0
                    border.color: Appearance.colors.colOutline
                }
            }

            ColumnLayout {
                visible: root.isVertical
                anchors.fill: parent
                anchors.topMargin: 4
                anchors.bottomMargin: 4
                spacing: 3

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: previewBar.width - 4
                    height: 16
                    radius: height / 2
                    color: root.style.lanePill ? Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97) : (root.style.isFlat ? "transparent" : (root.style.tint ? Appearance.colors.colPrimaryContainer : root.resolvedCapsule))
                }

                Item {
                    Layout.fillHeight: true
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: previewBar.width - 4
                    height: 22
                    radius: height / 2
                    color: root.style.lanePill ? Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97) : (root.style.isFlat ? "transparent" : (root.style.tint ? Appearance.colors.colSecondaryContainer : root.resolvedCapsule))
                }

                Item {
                    Layout.fillHeight: true
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: previewBar.width - 4
                    height: 18
                    radius: height / 2
                    color: root.style.lanePill ? Qt.alpha(root.resolvedSurface, root.axes.barOpacity ?? 0.97) : (root.style.isFlat ? "transparent" : (root.style.tint ? Appearance.colors.colTertiaryContainer : root.resolvedCapsule))
                }
            }
        }
    }
}
