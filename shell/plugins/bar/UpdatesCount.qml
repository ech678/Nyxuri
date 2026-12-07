pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.commons
import qs.ui
import "BarStyle.js" as BarStyle

MouseArea {
    id: root
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    property bool isMaterial: BarStyle.isTinted(root.barAxes)
    readonly property color statusContainer: UpdatesService.updateStronglyAdvised
        ? M3Palette.error
        : UpdatesService.updateAdvised ? M3Palette.tertiary : M3Palette.primary
    readonly property color statusInk: UpdatesService.updateStronglyAdvised
        ? M3Palette.errorForeground
        : UpdatesService.updateAdvised ? M3Palette.tertiaryForeground : M3Palette.primaryForeground

    implicitWidth: vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : (contentLoader.item?.implicitWidth ?? 0)
    implicitHeight: vertical ? (contentLoader.item?.implicitHeight ?? 0) : PersonalizationConfig.resolvedBarHeight(root.barAxes)

    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onClicked: mouse => {
        UpdatesService.refresh()
        if (mouse.button === Qt.LeftButton || mouse.button === Qt.RightButton) {
            ActionGateway.execute(["notify-send",
                I18n.tr("Updates"),
                I18n.tr("Checking for updates..."),
                "-a", "Shell"
            ], "bar.updates")
        }
    }

    Component {
        id: textComp
        StyledText {
            leftPadding: 5
            rightPadding: 3
            font.pixelSize: NexusStyle.font.bodyMedium * BarScale.fontFor(root.widgetBar)
            color: root.isMaterial
                ? M3Palette.pillInk("updatesCount")
                : Appearance.colors.colOnLayer1
            text: UpdatesService.count
        }
    }

    Loader {
        id: contentLoader
        anchors.centerIn: parent
        sourceComponent: root.vertical ? colContent : rowContent
    }

    Component {
        id: rowContent
        RowLayout {
            spacing: 4

            MaterialSymbol {
                visible: !root.isMaterial
                Layout.alignment: Qt.AlignVCenter
                text: "deployed_code_update"
                iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar)
                color: UpdatesService.updateStronglyAdvised ? Appearance.m3colors.m3error
                    : UpdatesService.updateAdvised ? Appearance.colors.colTertiary
                    : Appearance.colors.colOnLayer1
            }

            Rectangle {
                visible: root.isMaterial
                width: 24
                height: 24
                radius: Appearance.rounding.full
                color: root.statusContainer

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "deployed_code_update"
                    iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar)
                    color: root.statusInk
                }
            }

            Loader {
                Layout.alignment: Qt.AlignVCenter
                sourceComponent: textComp
            }
        }
    }

    Component {
        id: colContent
        ColumnLayout {
            spacing: 4

            MaterialSymbol {
                visible: !root.isMaterial
                Layout.alignment: Qt.AlignHCenter
                text: "deployed_code_update"
                iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar)
                color: UpdatesService.updateStronglyAdvised ? Appearance.m3colors.m3error
                    : UpdatesService.updateAdvised ? Appearance.colors.colTertiary
                    : Appearance.colors.colOnLayer1
            }

            Rectangle {
                visible: root.isMaterial
                width: 24
                height: 24
                radius: Appearance.rounding.full
                color: root.statusContainer
                Layout.alignment: Qt.AlignHCenter

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "deployed_code_update"
                    iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar)
                    color: root.statusInk
                }
            }

            Loader {
                Layout.alignment: Qt.AlignHCenter
                sourceComponent: textComp
            }
        }
    }
}
