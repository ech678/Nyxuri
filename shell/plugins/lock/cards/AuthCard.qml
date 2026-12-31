import QtQuick
import QtQuick.Layouts
import ".."
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import "../components"

FocusScope {
    id: root

    property var context: null
    readonly property var passwordShapeQueue: ["circle"]
    readonly property bool hasText: context && context.currentText.length > 0
    readonly property bool busy: context && context.unlockInProgress
    readonly property bool enterEnabled: hasText && !busy
    readonly property bool enterHovered: frameMouse.containsMouse && frameMouse.mouseX >= enterButton.x
    readonly property bool enterPressed: frameMouse.pressed && frameMouse.mouseX >= enterButton.x

    signal requestUnlock

    Layout.fillWidth: true
    Layout.preferredHeight: LockMetrics.authHeight
    function forceAuthFocus() {
        capture.forceAuthFocus();
    }

    Connections {
        target: root.context
        ignoreUnknownSignals: true
        function onShouldReFocus() {
            capture.forceActiveFocus();
        }
    }

    Component.onCompleted: capture.forceActiveFocus()
    onActiveFocusChanged: {
        if (activeFocus)
            capture.forceActiveFocus();
    }

    Rectangle {
        id: inputFrame

        anchors.fill: parent
        color: M3Tokens.color.m3surfaceContainer
        radius: height / 2

        M3.StateLayer {
            id: inputStateLayer

            anchors.fill: parent
            color: M3Tokens.color.m3onSurface
            radius: inputFrame.radius
            showFocusRing: false
            hovered: frameMouse.containsMouse && frameMouse.mouseX < enterButton.x
            pressed: frameMouse.pressed && frameMouse.mouseX < enterButton.x
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.spacing.extraSmall
            spacing: M3Tokens.spacing.large

            Item {
                Layout.preferredWidth: M3Tokens.size.controlM
                Layout.fillHeight: true

                Item {
                    id: progressHost

                    anchors.centerIn: parent
                    width: M3Tokens.dp(32)
                    height: M3Tokens.dp(32)

                    M3.LoadingIndicator {
                        anchors.centerIn: parent
                        size: M3Tokens.dp(32)
                        contained: false
                        indicatorColor: M3Tokens.color.m3secondary
                        running: root.busy
                        opacity: root.busy ? 1 : 0

                        Behavior on opacity {
                            M3.EffectsAnim {
                                speed: M3Motion.fast
                            }
                        }
                    }

                    Text {
                        id: lockIcon

                        anchors.centerIn: parent
                        text: "lock"
                        renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                        font.hintingPreference: Font.PreferNoHinting
                        color: M3Tokens.color.m3onSurface
                        font.family: M3Tokens.font.iconRounded
                        font.pixelSize: M3Tokens.size.iconM
                        opacity: root.busy ? 0 : 1

                        Behavior on opacity {
                            M3.EffectsAnim {
                                speed: M3Motion.fast
                            }
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                PasswordCapture {
                    id: capture
                    anchors.fill: parent
                    context: root.context
                    onKeyPressed: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            placeholder.animateOnNextShow = false;
                            if (!root.busy)
                                root.requestUnlock();
                        }
                    }
                }

                Connections {
                    function onCurrentTextChanged() {
                        const length = root.context ? root.context.currentText.length : 0;
                        if (length > dotsModel.count)
                            dotsList.bindImplicitWidth();
                        else if (length === 0)
                            placeholder.animateOnNextShow = true;
                        while (dotsModel.count < length)
                            dotsModel.append({});
                        while (dotsModel.count > length)
                            dotsModel.remove(dotsModel.count - 1);
                    }

                    target: root.context
                    ignoreUnknownSignals: true
                }

                M3.Label {
                    id: placeholder

                    property bool animateOnNextShow: true

                    anchors.centerIn: parent
                    role: "bodyLarge"
                    fontKind: "numeric"
                    text: root.busy ? I18n.tr("Loading…") : I18n.tr("Enter password")
                    color: root.busy ? M3Tokens.color.m3secondary : M3Tokens.color.m3onSurfaceVariant
                    opacity: root.hasText ? 0 : 1
                    scale: root.hasText ? 0.96 : 1

                    Behavior on opacity {
                        enabled: placeholder.animateOnNextShow

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                        }
                    }

                    Behavior on scale {
                        M3.SpatialAnim {
                            speed: M3Motion.fast
                        }
                    }
                }

                ListModel {
                    id: dotsModel
                }

                ListView {
                    id: dotsList

                    readonly property real fullWidth: {
                        if (count === 0)
                            return 0;

                        let width = (count - 1) * spacing + dotSize;
                        for (let i = 0; i < count; ++i) {
                            const item = itemAtIndex(i);
                            width += (item ? item.nonAnimatedWidthScale : 1) * dotSize;
                        }
                        return width;
                    }
                    property int dotSize: 17

                    function bindImplicitWidth() {
                        implicitWidthBehavior.enabled = false;
                        implicitWidth = Qt.binding(() => {
                            return fullWidth;
                        });
                        implicitWidthBehavior.enabled = true;
                    }

                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: implicitWidth > parent.width ? -(implicitWidth - parent.width) / 2 : 0
                    implicitWidth: fullWidth
                    implicitHeight: dotSize
                    orientation: ListView.Horizontal
                    spacing: M3Tokens.spacing.small
                    interactive: false
                    model: dotsModel

                    Behavior on implicitWidth {
                        id: implicitWidthBehavior

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                        }
                    }

                    delegate: Item {
                        id: character

                        required property int index
                        property real nonAnimatedWidthScale: 1

                        implicitWidth: dotsList.dotSize
                        width: implicitWidth
                        height: dotsList.dotSize
                        ListView.onRemove: {
                            appearAnimation.stop();
                            removeAnimation.start();
                        }

                        Rectangle {
                            id: characterShape

                            anchors.centerIn: parent
                            width: dotsList.dotSize * 1.2
                            height: dotsList.dotSize * 1.2
                            radius: width / 2
                            color: M3Tokens.color.m3onSurface

                            SequentialAnimation {
                                id: appearAnimation

                                running: true

                                ParallelAnimation {
                                    M3.EffectsAnim {
                                        speed: M3Motion.fast
                                        target: characterShape
                                        property: "opacity"
                                        from: 0
                                        to: 1
                                    }

                                    M3.SpatialAnim {
                                        speed: M3Motion.fast
                                        target: characterShape
                                        property: "scale"
                                        from: 0
                                        to: 1
                                    }

                                    M3.SpatialAnim {
                                        speed: M3Motion.normal
                                        target: character
                                        property: "implicitWidth"
                                        from: dotsList.dotSize
                                        to: dotsList.dotSize * 1.3
                                    }

                                    PropertyAction {
                                        target: character
                                        property: "nonAnimatedWidthScale"
                                        value: 1.5
                                    }
                                }

                                PauseAnimation {
                                    duration: Math.round(M3Motion.effectsSpec(M3Motion.normal).duration * 0.9)
                                }

                                ParallelAnimation {
                                    M3.SpatialAnim {
                                        speed: M3Motion.fast
                                        target: characterShape
                                        property: "scale"
                                        to: 2 / 3
                                    }

                                    M3.SpatialAnim {
                                        speed: M3Motion.normal
                                        target: character
                                        property: "implicitWidth"
                                        to: dotsList.dotSize
                                    }

                                    PropertyAction {
                                        target: character
                                        property: "nonAnimatedWidthScale"
                                        value: 1
                                    }
                                }
                            }

                            SequentialAnimation {
                                id: removeAnimation

                                PropertyAction {
                                    target: character
                                    property: "ListView.delayRemove"
                                    value: true
                                }

                                ParallelAnimation {
                                    M3.EffectsAnim {
                                        speed: M3Motion.fast
                                        target: characterShape
                                        property: "opacity"
                                        to: 0
                                    }

                                    M3.SpatialAnim {
                                        speed: M3Motion.fast
                                        target: characterShape
                                        property: "scale"
                                        to: 0.5
                                    }
                                }

                                PropertyAction {
                                    target: character
                                    property: "ListView.delayRemove"
                                    value: false
                                }
                            }

                            Behavior on color {
                                M3.ColorAnim {
                                    speed: M3Motion.normal
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: enterButton

                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: implicitWidth + (root.enterPressed ? LockMetrics.outerPadding * 2 : root.hasText ? LockMetrics.outerPadding : 0)
                implicitWidth: enterIcon.implicitWidth + LockMetrics.outerPadding * 2
                implicitHeight: enterIcon.implicitHeight + M3Tokens.spacing.medium * 2
                radius: root.hasText || root.enterPressed ? LockMetrics.cardRadiusSmall : Math.min(implicitWidth, implicitHeight) / 2
                color: root.hasText ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainerHigh

                M3.StateLayer {
                    anchors.fill: parent
                    radius: parent.radius
                    rippleEnabled: false
                    showFocusRing: false
                    hovered: root.enterHovered
                    pressed: root.enterPressed
                    color: root.hasText ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                }

                Text {
                    id: enterIcon

                    anchors.centerIn: parent
                    text: "arrow_forward"
                    renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                    font.hintingPreference: Font.PreferNoHinting
                    color: root.hasText ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                    font.family: M3Tokens.font.iconRounded
                    font.pixelSize: M3Tokens.size.iconM
                    font.weight: 500
                }

                Behavior on Layout.preferredWidth {
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }

                Behavior on radius {
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                    }
                }

                Behavior on color {
                    M3.ColorAnim {
                        speed: M3Motion.normal
                    }
                }
            }
        }

        MouseArea {
            id: frameMouse

            anchors.fill: parent
            z: 10
            hoverEnabled: true
            cursorShape: root.enterEnabled && mouseX >= enterButton.x ? Qt.PointingHandCursor : Qt.IBeamCursor
            onPressed: mouse => {
                inputStateLayer.startRipple(mouse.x, mouse.y);
                capture.forceActiveFocus();
            }
            onReleased: inputStateLayer.finishRipple()
            onCanceled: inputStateLayer.clearRipple()
            onClicked: mouse => {
                capture.forceActiveFocus();
                if (root.enterEnabled && mouse.x >= enterButton.x)
                    root.requestUnlock();
            }
        }
    }
}
