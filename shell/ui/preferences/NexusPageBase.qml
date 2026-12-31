import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

// Detail page scaffold (Caelestia Nexus PageBase on M3Tokens): single canonical
// header aligned 100% with the centered content column (capped at 800dp),
// tonal circular back button on subpages, and a scrollable content column.
ColumnLayout {
    id: root

    required property string title
    property bool isSubPage: false
    property bool showCompactBack: false
    property real maxContentWidth: M3Tokens.dp(800)
    readonly property int cappedWidth: Math.min(maxContentWidth, width)
    readonly property alias flickable: flick
    readonly property bool rendersPageTitle: root.title.length > 0
    property real maskCornerRadius: 0
    property bool maskTopCorners: true
    property bool maskBottomCorners: true

    default property Item contentChild

    signal backRequested
    signal compactBackRequested

    spacing: M3Tokens.spacing.large

    MouseArea {
        z: 1
        visible: root.isSubPage || root.title.length > 0
        Layout.fillWidth: true
        implicitHeight: visible ? header.implicitHeight : 0

        onClicked: root.forceActiveFocus()

        RowLayout {
            id: header

            width: Math.min(root.width, root.maxContentWidth)
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: M3Tokens.padding.medium

            M3.IconButton {
                visible: root.isSubPage || root.showCompactBack
                Layout.preferredWidth: visible ? implicitWidth : 0
                size: "s"
                variant: "tonal"
                icon: "arrow_back"
                accessibleName: I18n.tr("Go back")
                onClicked: {
                    if (root.isSubPage)
                        root.backRequested();
                    else
                        root.compactBackRequested();
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.title
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
                font.weight: M3Tokens.type.emphasized.titleLarge.weight
                elide: Text.ElideRight
            }
        }
    }

    StyledFlickable {
        id: flick

        Layout.fillWidth: true
        Layout.fillHeight: true
        topMargin: M3Tokens.padding.extraSmall
        bottomMargin: M3Tokens.padding.large

        contentHeight: root.contentChild ? root.contentChild.implicitHeight : 0
        contentItem.children: root.contentChild ? [root.contentChild] : []
        layer.enabled: root.maskCornerRadius > 0 && (root.maskTopCorners || root.maskBottomCorners)
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: flick.width
                height: flick.height
                color: "white"
                antialiasing: true
                topLeftRadius: root.maskTopCorners ? root.maskCornerRadius : 0
                topRightRadius: root.maskTopCorners ? root.maskCornerRadius : 0
                bottomLeftRadius: root.maskBottomCorners ? root.maskCornerRadius : 0
                bottomRightRadius: root.maskBottomCorners ? root.maskCornerRadius : 0
            }
        }

        TapHandler {
            onTapped: root.forceActiveFocus()
        }
    }
}
