pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import "FilePickerMath.js" as FilePickerMath
import qs.ui.m3 as M3

Rectangle {
    id: root

    property string currentPath: "/"
    property string homeDir: ""
    property string desktopDir: ""
    property string documentsDir: ""
    property string musicDir: ""
    property string picturesDir: ""
    property string videosDir: ""
    property string downloadsDir: ""
    property string formatSummary: ""

    signal navigateRequested(string path)

    function normalizePath(path) {
        return FilePickerMath.normalizePath(path, root.homeDir);
    }

    Layout.preferredWidth: 184
    Layout.fillHeight: true
    radius: Appearance.rounding.large
    color: Appearance.colors.colSurfaceContainer

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 5

        StyledText {
            Layout.leftMargin: 12
            Layout.topMargin: 4
            Layout.bottomMargin: 6
            text: I18n.tr("Location")
            color: Appearance.colors.colOnSurface
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.type.baseline.bodyMedium.size
            font.weight: Font.DemiBold
        }

        LocationButton {
            label: I18n.tr("Home")
            iconName: "home"
            path: root.homeDir
        }
        LocationButton {
            label: I18n.tr("Desktop")
            iconName: "desktop_windows"
            path: root.desktopDir
            visible: path !== ""
        }
        LocationButton {
            label: I18n.tr("Documents")
            iconName: "description"
            path: root.documentsDir
            visible: path !== ""
        }
        LocationButton {
            label: I18n.tr("Music")
            iconName: "music_note"
            path: root.musicDir
            visible: path !== ""
        }
        LocationButton {
            label: I18n.tr("Pictures")
            iconName: "image"
            path: root.picturesDir
            visible: path !== ""
        }
        LocationButton {
            label: I18n.tr("Videos")
            iconName: "movie"
            path: root.videosDir
            visible: path !== ""
        }
        LocationButton {
            label: I18n.tr("Downloads")
            iconName: "download"
            path: root.downloadsDir
            visible: path !== ""
        }

        Item {
            Layout.fillHeight: true
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: formatLabel.implicitHeight + 20
            radius: Appearance.rounding.normal
            color: Appearance.colors.colSurfaceContainerHigh

            StyledText {
                id: formatLabel

                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                text: root.formatSummary
                color: Appearance.colors.colOnSurfaceVariant
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.type.baseline.labelSmall.size
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                visible: root.formatSummary !== ""
            }
        }
    }

    component LocationButton: Item {
        id: locationButton

        required property string label
        required property string iconName
        required property string path
        readonly property string normalizedPath: root.normalizePath(path)
        readonly property bool active: root.currentPath === normalizedPath

        Layout.fillWidth: true
        Layout.preferredHeight: 44

        Rectangle {
            anchors.fill: parent
            radius: Math.min(width, height) / 2
            color: locationButton.active ? M3Tokens.color.m3secondaryContainer : "transparent"

            M3.StateLayer {
                id: locState
                anchors.fill: parent
                radius: Math.min(width, height) / 2
                hovered: locMouse.containsMouse
                pressed: locMouse.pressed
                color: locationButton.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
            }
        }

        RowLayout {
            anchors.fill: parent
            spacing: 10

            Item {
                Layout.preferredWidth: 2
            }

            MaterialSymbol {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                text: locationButton.iconName
                iconSize: 20
                fill: locationButton.active ? 1 : 0
                color: locationButton.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurfaceVariant
            }

            StyledText {
                Layout.fillWidth: true
                text: locationButton.label
                color: locationButton.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                font.weight: locationButton.active ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }

            Item {
                Layout.preferredWidth: 4
            }
        }

        MouseArea {
            id: locMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => locState.startRipple(mouse.x, mouse.y)
            onReleased: locState.finishRipple()
            onCanceled: locState.clearRipple()
            onClicked: root.navigateRequested(locationButton.normalizedPath)
        }
    }
}
