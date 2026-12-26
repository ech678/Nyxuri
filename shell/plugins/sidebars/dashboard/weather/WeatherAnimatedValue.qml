import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

QtObject {
    id: root

    property real targetValue: NaN
    property bool enabled: false
    property bool active: true
    property int initialDuration: 1000
    property int updateDuration: 500

    readonly property bool valid: !isNaN(targetValue) && isFinite(targetValue)
    property real currentValue: valid && !enabled ? targetValue : (valid ? 0 : NaN)
    property bool hasAnimated: false

    property M3.SpatialAnim valueAnimation: M3.SpatialAnim {
        speed: M3Motion.fast
        target: root
        property: "currentValue"
    }

    function animateToTarget(duration) {
        if (!valid)
            return;
        valueAnimation.stop();
        valueAnimation.from = isNaN(currentValue) ? 0 : currentValue;
        valueAnimation.to = targetValue;
        valueAnimation.duration = duration;
        valueAnimation.restart();
    }

    function syncValue() {
        if (!valid) {
            valueAnimation.stop();
            currentValue = NaN;
            return;
        }

        if (!enabled) {
            valueAnimation.stop();
            currentValue = targetValue;
            hasAnimated = false;
            return;
        }

        if (!active) {
            valueAnimation.stop();
            return;
        }

        if (!hasAnimated) {
            currentValue = 0;
            hasAnimated = true;
            animateToTarget(initialDuration);
        } else {
            animateToTarget(updateDuration);
        }
    }

    onTargetValueChanged: syncValue()
    onEnabledChanged: syncValue()
    onActiveChanged: syncValue()
    Component.onCompleted: syncValue()
}
