pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

ColumnLayout {
    id: root

    readonly property var schemeRow1: PersonalizationConfig.matugenSchemes.slice(0, 5)
    readonly property var schemeRow2: PersonalizationConfig.matugenSchemes.slice(5, 9)

    function indexInList(list, value) {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return -1;
    }

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    // matugen color scheme
    PreferenceHeader {
        text: I18n.tr("Color scheme")
    }

    ConnectedRect {
        id: wallpaperExtractCard

        first: true
        last: false
        Layout.fillWidth: true
        implicitHeight: Math.max(M3Tokens.dp(72), extractRow.implicitHeight + M3Tokens.padding.medium * 2)

        SettingsSearchAnchor {
            target: wallpaperExtractCard
            anchorId: "theme.section.matugen-extract"
        }

        RowLayout {
            id: extractRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.large

            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                text: "palette"
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: M3Tokens.color.m3primary
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: M3Tokens.dp(2)

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Extract M3 colors from wallpaper")
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                    font.weight: M3Tokens.type.baseline.bodyLarge.weight
                    color: M3Tokens.color.m3onSurface
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Re-generate dynamic Material 3 palette from the active wallpaper")
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                    color: M3Tokens.color.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            M3.Button {
                Layout.alignment: Qt.AlignVCenter
                size: "s"
                variant: "filled"
                icon: ColorExtractionService.generating ? "sync" : "colorize"
                text: ColorExtractionService.generating ? I18n.tr("Extracting...") : I18n.tr("Extract now")
                enabled: !ColorExtractionService.generating
                onClicked: ColorExtractionService.regenerateFromCurrentWallpaper()
            }
        }
    }

    ConnectedRect {
        id: schemeRow

        first: false
        last: true
        Layout.fillWidth: true
        implicitHeight: schemeColumn.implicitHeight + M3Tokens.padding.medium * 2

        SettingsSearchAnchor {
            target: schemeRow
            anchorId: "theme.section.matugen-color-scheme"
        }

        ColumnLayout {
            id: schemeColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.small

            M3.ButtonGroup {
                Layout.alignment: Qt.AlignLeft
                variant: "connected"
                size: "xs"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                model: root.schemeRow1
                selectedIndex: root.indexInList(root.schemeRow1, PersonalizationConfig.matugenScheme)
                onItemClicked: idx => ThemeService.setMatugenScheme(root.schemeRow1[idx].value)
            }

            M3.ButtonGroup {
                Layout.alignment: Qt.AlignLeft
                variant: "connected"
                size: "xs"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                model: root.schemeRow2
                selectedIndex: root.indexInList(root.schemeRow2, PersonalizationConfig.matugenScheme)
                onItemClicked: idx => ThemeService.setMatugenScheme(root.schemeRow2[idx].value)
            }
        }
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: ColorExtractionService.generationError !== ""
        tone: "error"
        message: I18n.tr("Color extraction failed") + ": " + ColorExtractionService.generationError
    }
}
