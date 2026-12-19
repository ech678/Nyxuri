import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import ".."
import "../WidgetCatalog.js" as Catalog

Rectangle {
    id: root

    property string screenName: ""
    property string activeCategory: "all"
    property string query: ""
    readonly property var items: Catalog.filtered(root.activeCategory, root.query)

    implicitWidth: 760
    implicitHeight: 560
    radius: NexusStyle.rounding.extraLarge
    color: Appearance.m3colors.m3surfaceContainerHigh
    border.width: 1
    border.color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.5)

    // Absorb clicks inside modal so backdrop does not dismiss
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.largeIncreased
        spacing: NexusStyle.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: I18n.tr("Widget library")
                font.pixelSize: NexusStyle.font.titleLarge
                font.weight: NexusStyle.font.titleWeight
                color: Appearance.m3colors.m3onSurface
            }

            IconButton {
                iconName: "close"
                tooltipText: I18n.tr("Close")
                onClicked: DesktopWidgetState.libraryOpen = false
            }
        }

        NexusSearchBar {
            id: searchBar

            Layout.fillWidth: true
            placeholderText: I18n.tr("Search widgets...")
            onTextChanged: root.query = text
            Component.onCompleted: forceActiveFocus()
        }

        // Category filter chips
        Flow {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.small

            Repeater {
                model: Catalog.CATEGORIES

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool selected: root.activeCategory === modelData.id

                    height: 32
                    width: chipRow.implicitWidth + NexusStyle.padding.medium * 2
                    radius: NexusStyle.rounding.full
                    color: selected ? Appearance.m3colors.m3primaryContainer : Appearance.m3colors.m3surfaceContainerHighest

                    StateLayer {
                        anchors.fill: parent
                        layerRadius: NexusStyle.rounding.full
                        color: selected ? Appearance.m3colors.m3onPrimaryContainer : Appearance.m3colors.m3onSurface
                        hovered: chipHover.hovered
                        pressed: chipTap.pressed
                    }

                    HoverHandler {
                        id: chipHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        id: chipTap
                        onTapped: root.activeCategory = modelData.id
                    }

                    RowLayout {
                        id: chipRow

                        anchors.centerIn: parent
                        spacing: NexusStyle.spacing.extraSmall

                        MaterialSymbol {
                            text: modelData.icon
                            iconSize: 16
                            color: selected ? Appearance.m3colors.m3onPrimaryContainer : Appearance.m3colors.m3onSurfaceVariant
                        }

                        StyledText {
                            text: I18n.tr(modelData.label)
                            font.pixelSize: NexusStyle.font.labelMedium
                            font.weight: NexusStyle.font.labelMediumWeight
                            color: selected ? Appearance.m3colors.m3onPrimaryContainer : Appearance.m3colors.m3onSurfaceVariant
                        }
                    }
                }
            }
        }

        StyledFlickable {
            id: libFlick

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: grid.implicitHeight

            GridLayout {
                id: grid

                width: libFlick.width
                columns: Math.max(2, Math.floor(libFlick.width / 220))
                columnSpacing: NexusStyle.spacing.medium
                rowSpacing: NexusStyle.spacing.medium

                Repeater {
                    model: root.items

                    delegate: Rectangle {
                        id: card

                        required property var modelData
                        readonly property int count: DesktopWidgetState.countByKey(modelData.key)
                        readonly property bool lockedSingleton: !modelData.allowMultiple && card.count > 0

                        Layout.fillWidth: true
                        implicitHeight: 118
                        radius: NexusStyle.rounding.large
                        color: Appearance.m3colors.m3surfaceContainer
                        border.width: card.count > 0 ? 1 : 0
                        border.color: Appearance.applyAlpha(Appearance.m3colors.m3primary, 0.5)

                        StateLayer {
                            anchors.fill: parent
                            layerRadius: NexusStyle.rounding.large
                            color: Appearance.m3colors.m3onSurface
                            hovered: cardHover.hovered
                            pressed: cardTap.pressed
                        }

                        HoverHandler {
                            id: cardHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            id: cardTap
                            onTapped: {
                                DesktopWidgetState.addInstance(modelData.key, "all");
                                DesktopWidgetState.libraryOpen = false;
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: NexusStyle.padding.medium
                            spacing: NexusStyle.spacing.small

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: NexusStyle.spacing.small

                                Rectangle {
                                    width: 36
                                    height: 36
                                    radius: NexusStyle.rounding.medium
                                    color: Appearance.m3colors.m3primaryContainer

                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: modelData.icon
                                        iconSize: NexusStyle.icon.small
                                        color: Appearance.m3colors.m3onPrimaryContainer
                                    }
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: I18n.tr(modelData.name)
                                    font.pixelSize: NexusStyle.font.titleSmall
                                    font.weight: NexusStyle.font.titleWeight
                                    color: Appearance.m3colors.m3onSurface
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: card.count > 0
                                    height: 22
                                    width: badgeText.implicitWidth + NexusStyle.padding.small * 2
                                    radius: NexusStyle.rounding.full
                                    color: Appearance.m3colors.m3secondaryContainer

                                    StyledText {
                                        id: badgeText

                                        anchors.centerIn: parent
                                        text: card.lockedSingleton ? I18n.tr("Added") : String(card.count)
                                        font.pixelSize: NexusStyle.font.labelSmall
                                        color: Appearance.m3colors.m3onSecondaryContainer
                                    }
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                text: I18n.tr(modelData.description)
                                font.pixelSize: NexusStyle.font.bodySmall
                                color: Appearance.m3colors.m3onSurfaceVariant
                                wrapMode: Text.WordWrap
                                elide: Text.ElideRight
                                maximumLineCount: 2
                            }
                        }
                    }
                }
            }
        }
    }
}
