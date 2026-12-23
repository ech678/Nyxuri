pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n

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
            clip: true

            Item {
                anchors.fill: parent
                visible: !root.pathEditing

                Flickable {
                    id: breadcrumbFlick

                    function revealCurrent() {
                        contentX = Math.max(0, contentWidth - width);
                    }

                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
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
                                    font.pixelSize: NexusStyle.font.monoSmall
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
                font.pixelSize: NexusStyle.font.monoSmall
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

    component BreadcrumbButton: RippleButton {
        id: breadcrumbButton

        required property string label
        required property string path
        property string iconName: ""
        property bool current: false

        implicitWidth: breadcrumbContent.implicitWidth + 22
        implicitHeight: 36
        padding: 0
        toggled: current
        buttonRadius: Appearance.rounding.small
        containerColor: breadcrumbButton.current ? Appearance.colors.colLayer3 : "transparent"
        stateLayerColor: Appearance.colors.colLayer3Hover
        rippleColor: Appearance.colors.colOnSurface
        releaseAction: () => {
            if (breadcrumbButton.current)
                root.beginEditingRequested();
            else
                root.breadcrumbRequested(breadcrumbButton.path);
        }

        contentItem: Item {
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
                    color: Appearance.colors.colOnSurfaceVariant
                }

                StyledText {
                    Layout.alignment: Qt.AlignVCenter
                    text: breadcrumbButton.label
                    color: Appearance.colors.colOnSurface
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodySmall
                    font.weight: breadcrumbButton.current ? Font.DemiBold : Font.Medium
                }
            }
        }
    }
}
