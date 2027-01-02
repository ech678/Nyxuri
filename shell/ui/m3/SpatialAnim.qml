pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

// Material 3 Expressive spatial animation primitive (position, size, scale,
// rotation, corner radius). May overshoot according to the active M3Motion
// scheme (expressive bounces, standard stays restrained).
NumberAnimation {
    id: root

    property int speed: M3Motion.normal
    property string schemeOverride: ""
    property bool exiting: false

    readonly property var _spec: root.exiting
        ? M3Motion.exitSpatial
        : M3Motion.spatialSpec(root.speed, root.schemeOverride)

    duration: M3Motion.scaledDuration(root._spec.duration)
    easing.type: Easing.BezierSpline
    easing.bezierCurve: root._spec.bezierCurve
}
