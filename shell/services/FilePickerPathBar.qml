pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property string currentPath: "/"
    property bool pathEditing: false
    property string pathDraft: ""
    property bool showHiddenFiles: false
    property var breadcrumbModel: null

    readonly property alias pathEditor: pathEditorField

    signal navigateUpRequested
    signal pathDraftEdited(string value)
    signal pathCommitRequested
    signal pathCancelRequested
    signal beginEditingRequested
    signal hiddenFilesToggled
    signal breadcrumbRequested(string path)

    function revealCurrent() {
        breadcrumbFlick.revealCurrent();
    }

    Layout.fillWidth: true
    Layout.preferredHeight: 54
    radius: Appearance.rounding.full
    color: Appearance.colors.colSurfaceContainerHigh

    RowLayout {
        anchors.fill: parent
        anchors.margins: 7
        spacing: 8

        FilePickerToolButton {
            iconName: "arrow_upward"
            tooltipText: I18n.tr("Up one level")
            enabled: root.currentPath !== "/"
            onClicked: root.navigateUpRequested()
        }

        Rectangle {
            id: pathBar

            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Appearance.rounding.full
            color: Appearance.colors.colSurfaceContainerHighest

            Item {
                anchors.fill: parent
                visible: !root.pathEditing

                Flickable {
                    id: breadcrumbFlick

                    function revealCurrent() {
                        contentX = Math.max(0, contentWidth - width);
                    }

                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    contentWidth: breadcrumbRow.implicitWidth
                    contentHeight: height
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    interactive: contentWidth > width
                    clip: true

                    onContentWidthChanged: Qt.callLater(revealCurrent)
                    onWidthChanged: Qt.callLater(revealCurrent)

                    Row {
                        id: breadcrumbRow

                        height: breadcrumbFlick.height
                        spacing: 2

                        Repeater {
                            model: root.breadcrumbModel

                            delegate: Row {
                                id: breadcrumbEntry

                                required property int index
                                required property string label
                                required property string path
                                required property string iconName
                                readonly property bool current: index === root.breadcrumbModel.count - 1

                                height: breadcrumbRow.height
                                spacing: 2

                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: breadcrumbEntry.index > 0
                                    text: "/"
                                    color: Appearance.colors.colOnSurfaceVariant
                                    font.family: Fonts.mono
                                    font.pixelSize: M3Tokens.type.monoSmall
                                }

                                BreadcrumbButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    label: breadcrumbEntry.label
                                    path: breadcrumbEntry.path
                                    iconName: breadcrumbEntry.iconName
                                    current: breadcrumbEntry.current
                                }
                            }
                        }

                        Item {
                            width: Math.max(18, breadcrumbFlick.width - x)
                            height: breadcrumbRow.height

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                onClicked: root.beginEditingRequested()
                            }
                        }
                    }
                }
            }

            TextField {
                id: pathEditorField

                anchors.fill: parent
                visible: root.pathEditing
                text: root.pathDraft
                leftPadding: 14
                rightPadding: 14
                topPadding: 0
                bottomPadding: 0
                selectByMouse: true
                selectedTextColor: Appearance.colors.colOnSecondaryContainer
                selectionColor: Appearance.colors.colSecondaryContainer
                color: Appearance.colors.colOnSurface
                verticalAlignment: TextInput.AlignVCenter
                renderType: Fonts.renderType
                font.family: Fonts.mono
                font.pixelSize: M3Tokens.type.monoSmall
                font.hintingPreference: Fonts.hintingPreference

                background: Rectangle {
                    radius: Appearance.rounding.full
                    color: Appearance.colors.colSurfaceContainerHighest
                }

                onTextEdited: root.pathDraftEdited(text)
                onAccepted: root.pathCommitRequested()

                Keys.onEscapePressed: event => {
                    root.pathCancelRequested();
                    event.accepted = true;
                }
            }
        }

        FilePickerToolButton {
            iconName: root.showHiddenFiles ? "visibility_off" : "visibility"
            tooltipText: root.showHiddenFiles ? I18n.tr("Hide hidden files") : I18n.tr("Show hidden files")
            active: root.showHiddenFiles
            onClicked: root.hiddenFilesToggled()
        }
    }

    component BreadcrumbButton: Item {
        id: breadcrumbButton

        required property string label
        required property string path
        property string iconName: ""
        property bool current: false

        implicitWidth: breadcrumbContent.implicitWidth + 22
        implicitHeight: 36

        Rectangle {
            anchors.fill: parent
            radius: M3Tokens.shape.small
            color: breadcrumbButton.current ? Appearance.colors.colLayer3 : "transparent"

            M3.StateLayer {
                id: bcState
                anchors.fill: parent
                radius: M3Tokens.shape.small
                hovered: bcMouse.containsMouse
                pressed: bcMouse.pressed
                color: M3Tokens.color.m3onSurface
            }
        }

        RowLayout {
            id: breadcrumbContent

            anchors.centerIn: parent
            spacing: 6

            MaterialSymbol {
                Layout.preferredWidth: breadcrumbButton.iconName === "" ? 0 : 18
                Layout.preferredHeight: 18
                visible: breadcrumbButton.iconName !== ""
                text: breadcrumbButton.iconName
                iconSize: 17
                fill: 1
                color: M3Tokens.color.m3onSurfaceVariant
            }

            StyledText {
                Layout.alignment: Qt.AlignVCenter
                text: breadcrumbButton.label
                color: M3Tokens.color.m3onSurface
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                font.weight: breadcrumbButton.current ? Font.DemiBold : Font.Medium
            }
        }

        MouseArea {
            id: bcMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => bcState.startRipple(mouse.x, mouse.y)
            onReleased: bcState.finishRipple()
            onCanceled: bcState.clearRipple()
            onClicked: {
                if (breadcrumbButton.current)
                    root.beginEditingRequested();
                else
                    root.breadcrumbRequested(breadcrumbButton.path);
            }
        }
    }
}
