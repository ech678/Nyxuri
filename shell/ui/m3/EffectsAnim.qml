pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

// Material 3 Expressive effects animation primitive (opacity and non-spatial
// visual properties). Critically damped (zeta = 1.0) — never overshoots.
NumberAnimation {
    id: root

    property int speed: M3Motion.normal
    property string schemeOverride: ""

    readonly property var _spec: M3Motion.effectsSpec(root.speed, root.schemeOverride)

    duration: M3Motion.scaledDuration(root._spec.duration)
    easing.type: Easing.BezierSpline
    easing.bezierCurve: root._spec.bezierCurve
}
