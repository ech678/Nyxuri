import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Offscreen visual showcase for the Android 16 Material 3 Expressive Settings
// reset (D5 Phase 4 Settings + Phase 5 variant knobs). Uses real atom components
// and NexusNavPane/NexusNavRow with synthetic data — zero Quickshell runtime.
Rectangle {
    id: root

    property string mode: "dark"

    function applyPalette(m) {
        Appearance.matugenMode = m;
        if (m === "light") {
            Appearance.m3colors.m3background = "#f7f9fb";
            Appearance.m3colors.m3onBackground = "#181c20";
            Appearance.m3colors.m3surface = "#f7f9fb";
            Appearance.m3colors.m3surfaceDim = "#d7dadf";
            Appearance.m3colors.m3surfaceBright = "#f7f9fb";
            Appearance.m3colors.m3surfaceContainerLowest = "#ffffff";
            Appearance.m3colors.m3surfaceContainerLow = "#f1f4f8";
            Appearance.m3colors.m3surfaceContainer = "#ebeff4";
            Appearance.m3colors.m3surfaceContainerHigh = "#e5e9ee";
            Appearance.m3colors.m3surfaceContainerHighest = "#dfe3e8";
            Appearance.m3colors.m3onSurface = "#181c20";
            Appearance.m3colors.m3onSurfaceVariant = "#41474e";
            Appearance.m3colors.m3outline = "#72787e";
            Appearance.m3colors.m3outlineVariant = "#c1c7ce";
            Appearance.m3colors.m3primary = "#1b6585";
            Appearance.m3colors.m3onPrimary = "#ffffff";
            Appearance.m3colors.m3primaryContainer = "#c4e7ff";
            Appearance.m3colors.m3onPrimaryContainer = "#004c69";
            Appearance.m3colors.m3secondary = "#4d616c";
            Appearance.m3colors.m3onSecondary = "#ffffff";
            Appearance.m3colors.m3secondaryContainer = "#d0e6f3";
            Appearance.m3colors.m3onSecondaryContainer = "#354954";
            Appearance.m3colors.m3tertiary = "#5e5b7d";
            Appearance.m3colors.m3onTertiary = "#ffffff";
            Appearance.m3colors.m3tertiaryContainer = "#e4dfff";
            Appearance.m3colors.m3onTertiaryContainer = "#464364";
            Appearance.m3colors.m3error = "#ba1a1a";
            Appearance.m3colors.m3onError = "#ffffff";
            Appearance.m3colors.m3errorContainer = "#ffdad6";
            Appearance.m3colors.m3onErrorContainer = "#93000a";
            Appearance.m3colors.m3inverseSurface = "#2d3135";
            Appearance.m3colors.m3inverseOnSurface = "#eff1f5";
            Appearance.m3colors.m3inversePrimary = "#8fd0f3";
            Appearance.m3colors.m3scrim = "#000000";
            Appearance.m3colors.m3shadow = "#000000";
        } else {
            Appearance.m3colors.m3background = "#0f1417";
            Appearance.m3colors.m3onBackground = "#dfe3e7";
            Appearance.m3colors.m3surface = "#0f1417";
            Appearance.m3colors.m3surfaceDim = "#0f1417";
            Appearance.m3colors.m3surfaceBright = "#353a3d";
            Appearance.m3colors.m3surfaceContainerLowest = "#0a0f12";
            Appearance.m3colors.m3surfaceContainerLow = "#171c1f";
            Appearance.m3colors.m3surfaceContainer = "#1b2023";
            Appearance.m3colors.m3surfaceContainerHigh = "#262b2e";
            Appearance.m3colors.m3surfaceContainerHighest = "#303639";
            Appearance.m3colors.m3onSurface = "#dfe3e7";
            Appearance.m3colors.m3onSurfaceVariant = "#c1c7ce";
            Appearance.m3colors.m3outline = "#8b9198";
            Appearance.m3colors.m3outlineVariant = "#41474e";
            Appearance.m3colors.m3primary = "#8fd0f3";
            Appearance.m3colors.m3onPrimary = "#003549";
            Appearance.m3colors.m3primaryContainer = "#004c69";
            Appearance.m3colors.m3onPrimaryContainer = "#c4e7ff";
            Appearance.m3colors.m3secondary = "#b4cad6";
            Appearance.m3colors.m3onSecondary = "#1f333d";
            Appearance.m3colors.m3secondaryContainer = "#354954";
            Appearance.m3colors.m3onSecondaryContainer = "#d0e6f3";
            Appearance.m3colors.m3tertiary = "#c8c2ea";
            Appearance.m3colors.m3onTertiary = "#302d4d";
            Appearance.m3colors.m3tertiaryContainer = "#464364";
            Appearance.m3colors.m3onTertiaryContainer = "#e4dfff";
            Appearance.m3colors.m3error = "#ffb4ab";
            Appearance.m3colors.m3onError = "#690005";
            Appearance.m3colors.m3errorContainer = "#93000a";
            Appearance.m3colors.m3onErrorContainer = "#ffdad6";
            Appearance.m3colors.m3inverseSurface = "#dfe3e7";
            Appearance.m3colors.m3inverseOnSurface = "#2c3134";
            Appearance.m3colors.m3inversePrimary = "#1b6585";
            Appearance.m3colors.m3scrim = "#000000";
            Appearance.m3colors.m3shadow = "#000000";
        }
    }

    onModeChanged: applyPalette(mode)
    Component.onCompleted: {
        applyPalette(mode);
        Appearance.densityScale = 1.0;
        Appearance.motionScheme = "expressive";
        Appearance.cornerRadiusScale = 1.0;
    }

    color: M3Tokens.color.m3surface

    readonly property var demoRoutes: [
        { "id": "account", "title": "Account", "description": "Profile, avatar, and banner", "icon": "account_circle", "group": "personalization" },
        { "id": "theme", "title": "Theme", "description": "Colors, density, and motion", "icon": "palette", "group": "personalization" },
        { "id": "wallpaper", "title": "Wallpaper", "description": "Sources and transitions", "icon": "wallpaper", "group": "personalization" },
        { "id": "bar", "title": "Bar", "description": "Position, modules, and island", "icon": "dock_to_bottom", "group": "surfaces" },
        { "id": "dock", "title": "Dock", "description": "Appearance and autohide", "icon": "apps", "group": "surfaces" },
        { "id": "network", "title": "Network", "description": "Wi-Fi and wired connections", "icon": "wifi", "group": "connectivity" },
        { "id": "bluetooth", "title": "Connected devices", "description": "Bluetooth and pairing", "icon": "devices_other", "group": "connectivity" },
        { "id": "system", "title": "System", "description": "Language, plugins, diagnostics", "icon": "tune", "group": "system" },
        { "id": "about", "title": "About", "description": "System info and versions", "icon": "info", "group": "about" }
    ]

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Left full-height nav zone on m3surfaceContainerLow
        Rectangle {
            Layout.preferredWidth: M3Tokens.dp(320)
            Layout.fillHeight: true
            color: M3Tokens.color.m3surfaceContainerLow

            NexusNavPane {
                anchors.fill: parent
                anchors.margins: M3Tokens.padding.large
                currentIndex: 1
                routes: root.demoRoutes
                searchEntries: root.demoRoutes
            }
        }

        // Right transparent detail canvas (28dp inset, unified NexusPageBase header)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: M3Tokens.dp(28)

            ColumnLayout {
                anchors.fill: parent
                spacing: M3Tokens.spacing.large

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(M3Tokens.dp(800), parent.width)
                    spacing: M3Tokens.padding.medium

                    M3.IconButton {
                        size: "s"
                        variant: "tonal"
                        icon: "arrow_back"
                        accessibleName: "Go back"
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "Theme"
                        color: M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
                        font.weight: M3Tokens.type.emphasized.titleLarge.weight
                    }
                }

                // Detail page content
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: detailCol.implicitHeight + M3Tokens.padding.large
                    clip: true

                    ColumnLayout {
                        id: detailCol

                        width: Math.min(M3Tokens.dp(800), parent.width)
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: M3Tokens.dp(2)

                        // Theme mode tabs
                        M3.ButtonGroup {
                            Layout.topMargin: M3Tokens.padding.extraSmall
                            Layout.bottomMargin: M3Tokens.padding.small
                            Layout.alignment: Qt.AlignLeft
                            variant: "connected"
                            size: "s"
                            buttonVariant: "tonal"
                            selectionMode: "single"
                            selectionRequired: true
                            selectedIndex: 0
                            model: [
                                { "label": "Appearance", "icon": "palette" },
                                { "label": "Templates", "icon": "dashboard_customize" }
                            ]
                        }

                        PreferenceHeader {
                            text: "Color scheme"
                        }

                        ConnectedRect {
                            first: true
                            last: false
                            Layout.fillWidth: true
                            implicitHeight: extractRow.implicitHeight + M3Tokens.padding.medium * 2

                            RowLayout {
                                id: extractRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: M3Tokens.padding.largeIncreased
                                anchors.rightMargin: M3Tokens.padding.largeIncreased
                                spacing: M3Tokens.spacing.small

                                MaterialSymbol {
                                    text: "palette"
                                    iconSize: M3Tokens.size.iconM
                                    fill: 1
                                    color: M3Tokens.color.m3primary
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: "Extract M3 colors from wallpaper"
                                        color: M3Tokens.color.m3onSurface
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: "Re-generate dynamic Material 3 palette from the active wallpaper"
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    }
                                }

                                M3.Button {
                                    size: "s"
                                    variant: "filled"
                                    icon: "colorize"
                                    text: "Extract now"
                                }
                            }
                        }

                        PreferenceSelect {
                            last: true
                            icon: "style"
                            label: "Palette variant"
                            subtext: "Controls tonal saturation and contrast across the shell"
                            currentValue: "tonal-spot"
                            model: [
                                { "value": "tonal-spot", "label": "Tonal spot" },
                                { "value": "expressive", "label": "Expressive" },
                                { "value": "vibrant", "label": "Vibrant" }
                            ]
                        }

                        PreferenceHeader {
                            text: "Interface & motion"
                        }

                        ConnectedRect {
                            first: true
                            last: false
                            Layout.fillWidth: true
                            implicitHeight: densityRow.implicitHeight + M3Tokens.padding.medium * 2

                            RowLayout {
                                id: densityRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: M3Tokens.padding.largeIncreased
                                anchors.rightMargin: M3Tokens.padding.largeIncreased
                                spacing: M3Tokens.spacing.small

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: "Interface density"
                                        color: M3Tokens.color.m3onSurface
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: "Adjust spacing and control scale across M3 surfaces"
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    }
                                }

                                M3.ButtonGroup {
                                    variant: "connected"
                                    size: "xs"
                                    buttonVariant: "tonal"
                                    selectionMode: "single"
                                    selectionRequired: true
                                    selectedIndex: 1
                                    model: [
                                        { "label": "Compact" },
                                        { "label": "Standard" },
                                        { "label": "Comfortable" }
                                    ]
                                }
                            }
                        }

                        PreferenceSlider {
                            icon: "rounded_corner"
                            label: "Corner roundness"
                            valueLabel: "100 %"
                            from: 0
                            to: 200
                            stepSize: 10
                            value: 100
                        }

                        PreferenceToggle {
                            icon: "motion_photos_off"
                            text: "Reduce motion"
                            subtext: "Use subtle fades instead of spring motion"
                            checked: false
                        }

                        PreferenceInput {
                            label: "Custom theme suffix"
                            subtext: "Optional identifier appended to generated exports"
                            value: "nyxuri-m3e"
                        }

                        PreferenceAction {
                            icon: "wallpaper"
                            text: "Wallpaper & transitions"
                            subtext: "Configure sources, auto-cycle, and overview backdrop"
                        }

                        PreferenceInfo {
                            last: true
                            icon: "info"
                            label: "Active scheme"
                            value: root.mode === "dark" ? "Dark · Expressive" : "Light · Expressive"
                        }
                    }
                }
            }
        }
    }
}
