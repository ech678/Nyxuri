pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import "."
import qs.ui.m3 as M3

// Floating dock icon overlay:
// - Exposes `iconScale` (cascade neighbor magnification + click pulse)
// - Renders bottom-anchored smart indicator dots
Item {
    id: root

    property bool appIsActive: false
    property bool hasWindows: false
    property bool buttonHovered: false
    property bool previewVisible: false
    property bool vertical: false
    property int neighborDistance: 99
    property int windowCount: 1
    property int focusedWindowIndex: 0
    property bool smartIndicator: DockService.smartIndicator
    property bool showAllDots: DockService.showAllWindowDots
    property int maxDots: 5

    readonly property bool effectiveHovered: buttonHovered || previewVisible
    readonly property real iconScale: _magnifyScale * _pulseScale

    function clickPulse() {
        pulseAnim.restart();
    }

    readonly property real _magnifyTarget: {
        if (effectiveHovered)
            return 1.36;
        if (neighborDistance <= 1)
            return 1.18;
        if (neighborDistance <= 2)
            return 1.07;
        return 1.0;
    }

    property real _magnifyScale: _magnifyTarget

    Behavior on _magnifyScale {
        enabled: Appearance.animationsEnabled
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    property real _pulseScale: 1.0

    SequentialAnimation {
        id: pulseAnim
        M3.SpatialAnim {
            speed: M3Motion.fast
            target: root
            property: "_pulseScale"
            to: 0.88
        }
        M3.SpatialAnim {
            speed: M3Motion.normal
            target: root
            property: "_pulseScale"
            to: 1.0
        }
    }

    Row {
        id: indicatorRow
        opacity: root.hasWindows ? 1 : 0
        visible: opacity > 0
        scale: root.hasWindows ? 1 : 0
        spacing: 3
        anchors {
            bottom: parent.bottom
            bottomMargin: 3
            horizontalCenter: parent.horizontalCenter
        }

        Behavior on opacity {
            enabled: Appearance.animationsEnabled
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }
        Behavior on scale {
            enabled: Appearance.animationsEnabled
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        Repeater {
            model: {
                if (root.appIsActive || root.showAllDots)
                    return Math.min(root.windowCount, root.maxDots);
                return 0;
            }

            delegate: Rectangle {
                required property int index

                property bool isFocused: {
                    if (!root.appIsActive)
                        return false;
                    if (!root.smartIndicator)
                        return true;
                    if (root.windowCount <= 1)
                        return true;
                    return index === root.focusedWindowIndex;
                }

                radius: Math.min(width, height) / 2
                implicitWidth: isFocused ? 10 : 4
                implicitHeight: 4
                color: isFocused ? Appearance.colors.colPrimary : Appearance.applyAlpha(Appearance.colors.colOnLayer0, 0.5)

                Behavior on implicitWidth {
                    enabled: Appearance.animationsEnabled
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }
                Behavior on color {
                    enabled: Appearance.animationsEnabled
                    M3.ColorAnim {
                        speed: M3Motion.fast
                    }
                }
            }
        }

        Rectangle {
            opacity: (!root.appIsActive && root.hasWindows && !root.showAllDots) ? 1 : 0
            visible: opacity > 0
            width: 5
            height: 5
            radius: 2.5
            color: Appearance.applyAlpha(Appearance.colors.colOnLayer0, 0.5)

            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                M3.EffectsAnim {
                    speed: M3Motion.fast
                }
            }
        }
    }
}
