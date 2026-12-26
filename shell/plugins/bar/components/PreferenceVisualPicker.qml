import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// M3 Expressive visual card selector grid for edge/icon/barStyle presets.
// Uses M3Surface, M3StateLayer, M3Tokens, and optical inner roundness.
ConnectedRect {
    id: root

    property var choices: []
    property string selectedKey: ""
    property string previewMode: "edge" // "edge" | "icon" | "barStyle"

    signal selected(string key)

    Layout.fillWidth: true
    implicitHeight: grid.implicitHeight + M3Tokens.padding.medium * 2

    GridLayout {
        id: grid

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        columns: Math.min(Math.max(1, root.choices.length), Math.max(1, Math.floor((width + columnSpacing) / (M3Tokens.dp(96) + columnSpacing))))
        columnSpacing: M3Tokens.spacing.small
        rowSpacing: M3Tokens.spacing.small

        Repeater {
            model: root.choices

            M3.Surface {
                id: card

                required property var modelData

                readonly property bool isActive: root.selectedKey === String(modelData.key ?? "")
                readonly property bool itemEnabled: modelData.enabled !== false

                Layout.fillWidth: true
                implicitWidth: M3Tokens.dp(88)
                implicitHeight: cardCol.implicitHeight + M3Tokens.padding.medium * 2
                radius: cardMouse.pressed ? M3Tokens.shape.small : M3Tokens.shape.medium
                surfaceColor: card.isActive ? M3Tokens.color.m3secondaryContainer : M3Tokens.color.m3surfaceContainerHigh
                border.width: card.isActive ? M3Tokens.dp(2) : M3Tokens.size.divider
                border.color: card.isActive ? M3Tokens.color.m3primary : M3Tokens.color.m3outlineVariant
                opacity: card.itemEnabled ? 1 : M3Tokens.stateOpacity.disabledContent

                M3.StateLayer {
                    id: cardState
                    anchors.fill: parent
                    color: card.isActive ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                    hovered: cardMouse.containsMouse && card.itemEnabled
                    pressed: cardMouse.pressed && card.itemEnabled
                }

                MouseArea {
                    id: cardMouse

                    anchors.fill: parent
                    enabled: card.itemEnabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => cardState.startRipple(mouse.x, mouse.y)
                    onReleased: cardState.finishRipple()
                    onCanceled: cardState.clearRipple()
                    onClicked: root.selected(String(card.modelData.key ?? ""))
                }

                ColumnLayout {
                    id: cardCol

                    anchors.centerIn: parent
                    width: parent.width - M3Tokens.padding.small * 2
                    spacing: M3Tokens.spacing.extraSmall

                    Rectangle {
                        id: previewBox

                        readonly property string edge: String(card.modelData.preview ?? card.modelData.key ?? "top")
                        readonly property bool verticalEdge: edge === "left" || edge === "right"
                        readonly property real edgePad: M3Tokens.padding.extraSmall
                        readonly property real stripSize: M3Tokens.padding.small

                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: M3Tokens.dp(56)
                        Layout.preferredHeight: M3Tokens.dp(36)
                        radius: M3Tokens.innerRadius(M3Tokens.shape.medium, M3Tokens.padding.small)
                        color: M3Tokens.color.m3surfaceContainerLowest
                        border.width: M3Tokens.size.divider
                        border.color: M3Tokens.color.m3outlineVariant
                        layer.enabled: root.previewMode === "barStyle"
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: previewBox.width
                                height: previewBox.height
                                radius: previewBox.radius
                                color: "white"
                                antialiasing: true
                            }
                        }

                        Rectangle {
                            visible: root.previewMode === "edge"
                            x: previewBox.edge === "right" ? parent.width - width - previewBox.edgePad : previewBox.edgePad
                            y: previewBox.edge === "bottom" ? parent.height - height - previewBox.edgePad : previewBox.edgePad
                            width: previewBox.verticalEdge ? previewBox.stripSize : parent.width - previewBox.edgePad * 2
                            height: previewBox.verticalEdge ? parent.height - previewBox.edgePad * 2 : previewBox.stripSize
                            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                            color: card.isActive ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                        }

                        MaterialSymbol {
                            visible: root.previewMode === "icon" && String(card.modelData.icon ?? "").length > 0
                            anchors.centerIn: parent
                            text: String(card.modelData.icon ?? "")
                            iconSize: M3Tokens.size.iconM
                            fill: card.isActive ? 1 : 0
                            color: card.isActive ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                        }

                        Item {
                            id: barStylePreview

                            readonly property string preset: String(card.modelData.preview ?? card.modelData.key ?? "floating")
                            readonly property color barAccent: card.isActive ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                            readonly property color barSubtle: Qt.alpha(barAccent, 0.35)

                            visible: root.previewMode === "barStyle"
                            anchors.fill: parent

                            Rectangle {
                                visible: barStylePreview.preset === "hug" || barStylePreview.preset === "panel"
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: M3Tokens.dp(10)
                                radius: 0
                                bottomLeftRadius: barStylePreview.preset === "hug" ? M3Tokens.shape.extraSmall : 0
                                bottomRightRadius: barStylePreview.preset === "hug" ? M3Tokens.shape.extraSmall : 0
                                color: barStylePreview.barAccent
                            }

                            Rectangle {
                                visible: barStylePreview.preset === "floating"
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: M3Tokens.dp(3)
                                height: M3Tokens.dp(9)
                                radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                                color: barStylePreview.barAccent
                            }

                            Row {
                                visible: barStylePreview.preset === "islands"
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: M3Tokens.dp(3)
                                spacing: M3Tokens.spacing.extraSmall

                                Rectangle {
                                    width: M3Tokens.dp(14)
                                    height: M3Tokens.dp(8)
                                    radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                                    color: barStylePreview.barAccent
                                }
                                Item {
                                    width: M3Tokens.dp(10)
                                    height: M3Tokens.dp(8)
                                }
                                Rectangle {
                                    width: M3Tokens.dp(16)
                                    height: M3Tokens.dp(8)
                                    radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                                    color: barStylePreview.barAccent
                                }
                            }

                            Row {
                                visible: barStylePreview.preset === "material" || barStylePreview.preset === "materialHug" || barStylePreview.preset === "nyxuri"
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.topMargin: barStylePreview.preset === "materialHug" ? 0 : M3Tokens.dp(3)
                                anchors.leftMargin: barStylePreview.preset === "materialHug" ? 0 : M3Tokens.dp(3)
                                anchors.rightMargin: barStylePreview.preset === "materialHug" ? 0 : M3Tokens.dp(3)
                                spacing: M3Tokens.spacing.extraSmall

                                Rectangle {
                                    width: M3Tokens.dp(15)
                                    height: M3Tokens.dp(9)
                                    radius: barStylePreview.preset === "materialHug" ? 0 : M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                                    bottomRightRadius: M3Tokens.shape.extraSmall
                                    color: barStylePreview.barAccent
                                }
                                Rectangle {
                                    width: M3Tokens.dp(14)
                                    height: M3Tokens.dp(9)
                                    radius: barStylePreview.preset === "materialHug" ? 0 : M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                                    bottomLeftRadius: M3Tokens.shape.extraSmall
                                    bottomRightRadius: M3Tokens.shape.extraSmall
                                    color: barStylePreview.barSubtle
                                }
                                Rectangle {
                                    width: M3Tokens.dp(15)
                                    height: M3Tokens.dp(9)
                                    radius: barStylePreview.preset === "materialHug" ? 0 : M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                                    bottomLeftRadius: M3Tokens.shape.extraSmall
                                    color: barStylePreview.barAccent
                                }
                            }

                            Rectangle {
                                visible: barStylePreview.preset === "noctaliaSimple" || barStylePreview.preset === "noctaliaFloating"
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: barStylePreview.preset === "noctaliaFloating" ? M3Tokens.dp(3) : 0
                                height: M3Tokens.dp(10)
                                radius: barStylePreview.preset === "noctaliaFloating" ? M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height) : 0
                                color: barStylePreview.barSubtle

                                Row {
                                    anchors.centerIn: parent
                                    spacing: M3Tokens.spacing.extraSmall

                                    Rectangle {
                                        width: M3Tokens.dp(12)
                                        height: M3Tokens.dp(6)
                                        radius: M3Tokens.dp(3)
                                        color: barStylePreview.barAccent
                                    }
                                    Rectangle {
                                        width: M3Tokens.dp(12)
                                        height: M3Tokens.dp(6)
                                        radius: M3Tokens.dp(3)
                                        color: barStylePreview.barAccent
                                    }
                                    Rectangle {
                                        width: M3Tokens.dp(12)
                                        height: M3Tokens.dp(6)
                                        radius: M3Tokens.dp(3)
                                        color: barStylePreview.barAccent
                                    }
                                }
                            }

                            Rectangle {
                                visible: barStylePreview.preset === "noctaliaFramed"
                                anchors.fill: parent
                                radius: M3Tokens.shape.extraSmall
                                color: "transparent"
                                border.width: M3Tokens.dp(4)
                                border.color: barStylePreview.barAccent
                            }

                            Row {
                                visible: barStylePreview.preset === "noctaliaMinimal"
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: M3Tokens.dp(5)
                                spacing: M3Tokens.spacing.small

                                Rectangle {
                                    width: M3Tokens.dp(10)
                                    height: M3Tokens.dp(4)
                                    radius: M3Tokens.dp(2)
                                    color: barStylePreview.barAccent
                                }
                                Rectangle {
                                    width: M3Tokens.dp(14)
                                    height: M3Tokens.dp(4)
                                    radius: M3Tokens.dp(2)
                                    color: barStylePreview.barSubtle
                                }
                                Rectangle {
                                    width: M3Tokens.dp(10)
                                    height: M3Tokens.dp(4)
                                    radius: M3Tokens.dp(2)
                                    color: barStylePreview.barAccent
                                }
                            }
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: String(card.modelData.label ?? "")
                        color: card.isActive ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.scaledSize(card.isActive ? M3Tokens.type.emphasized.labelMedium.size : M3Tokens.type.baseline.labelMedium.size)
                        font.weight: card.isActive ? M3Tokens.type.emphasized.labelMedium.weight : M3Tokens.type.baseline.labelMedium.weight
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
