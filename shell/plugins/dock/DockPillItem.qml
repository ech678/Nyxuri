pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import "."
import qs.ui.m3 as M3

// Pill-style background for a single dock icon: translucent capsule on focused/active app.
Item {
    id: root

    property bool appIsActive: false
    property bool hasWindows: false
    property int windowCount: 1
    property int focusedWindowIndex: 0
    property bool vertical: false
    property real countDotWidth: 10
    property real countDotHeight: 4
    property bool smartIndicator: DockService.smartIndicator
    property bool showAllDots: DockService.showAllWindowDots
    property int maxDots: 5

    readonly property real pillRadius: Appearance.rounding.small
    readonly property color _pillBg: appIsActive ? Appearance.applyAlpha(Appearance.colors.colLayer1, 0.65) : "transparent"
    readonly property color _pillBorder: appIsActive ? Appearance.applyAlpha(Appearance.colors.colPrimary, 0.45) : "transparent"

    Rectangle {
        anchors.fill: parent
        radius: root.pillRadius
        color: root._pillBg
        border.width: root.appIsActive ? 1 : 0
        border.color: root._pillBorder

        Behavior on color {
            enabled: Appearance.animationsEnabled
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }
        Behavior on border.color {
            enabled: Appearance.animationsEnabled
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }
    }

    Row {
        id: indicatorRow
        opacity: root.hasWindows ? 1 : 0
        visible: opacity > 0
        spacing: 3
        anchors {
            bottom: parent.bottom
            bottomMargin: 2
            horizontalCenter: parent.horizontalCenter
        }

        Behavior on opacity {
            enabled: Appearance.animationsEnabled
            M3.EffectsAnim {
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
                implicitWidth: isFocused ? root.countDotWidth : root.countDotHeight + 2
                implicitHeight: isFocused ? root.countDotHeight : root.countDotHeight + 2
                color: isFocused ? Appearance.colors.colPrimary : Appearance.applyAlpha(Appearance.colors.colOnLayer0, 0.5)

                Behavior on implicitWidth {
                    enabled: Appearance.animationsEnabled
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }
                Behavior on implicitHeight {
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
