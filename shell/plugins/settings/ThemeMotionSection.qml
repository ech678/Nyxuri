pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

ColumnLayout {
    id: root

    readonly property var densityOptions: [
        {
            "value": 0.85,
            "label": I18n.tr("Compact")
        },
        {
            "value": 1.0,
            "label": I18n.tr("Standard")
        },
        {
            "value": 1.1,
            "label": I18n.tr("Comfortable")
        }
    ]
    readonly property int selectedDensityIndex: {
        const current = PersonalizationConfig.shellDensityScale;
        let best = 1;
        let minDiff = 99;
        for (let i = 0; i < root.densityOptions.length; ++i) {
            const diff = Math.abs(current - root.densityOptions[i].value);
            if (diff < minDiff) {
                minDiff = diff;
                best = i;
            }
        }
        return best;
    }

    readonly property var motionSchemeOptions: [
        {
            "value": "expressive",
            "label": I18n.tr("Expressive")
        },
        {
            "value": "standard",
            "label": I18n.tr("Standard")
        }
    ]
    readonly property int selectedMotionIndex: PersonalizationConfig.shellMotionScheme === "standard" ? 1 : 0

    readonly property bool anyModified: Math.abs(PersonalizationConfig.shellDensityScale - 1.0) > 0.01
        || PersonalizationConfig.shellMotionScheme !== "expressive"
        || PersonalizationConfig.shellReducedMotion

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Interface & motion")
        showReset: root.anyModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setShellDensityScale(1.0, true);
            PersonalizationConfig.setShellMotionScheme("expressive");
            PersonalizationConfig.setShellReducedMotion(false);
        }
    }

    PreferenceGroup {
        ConnectedRect {
            id: m3eDensityRow

            Layout.fillWidth: true
            implicitHeight: Math.max(M3Tokens.dp(60), densityRowLayout.implicitHeight + M3Tokens.padding.medium * 2)

            SettingsSearchAnchor {
                target: m3eDensityRow
                anchorId: "theme.section.m3-expressive"
            }

            RowLayout {
                id: densityRowLayout

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: "density_medium"
                    iconSize: M3Tokens.size.iconM
                    fill: 1
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Interface density")
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                        color: M3Tokens.color.m3onSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Adjust spacing and control scale across M3 surfaces")
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                        color: M3Tokens.color.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                M3.ButtonGroup {
                    variant: "connected"
                    size: "xs"
                    buttonVariant: "tonal"
                    selectionMode: "single"
                    selectionRequired: true
                    model: root.densityOptions
                    selectedIndex: root.selectedDensityIndex
                    onItemClicked: idx => PersonalizationConfig.setShellDensityScale(root.densityOptions[idx].value, true)
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: Math.max(M3Tokens.dp(60), motionRowLayout.implicitHeight + M3Tokens.padding.medium * 2)

            RowLayout {
                id: motionRowLayout

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: "animation"
                    iconSize: M3Tokens.size.iconM
                    fill: 1
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Motion style")
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                        color: M3Tokens.color.m3onSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Expressive uses bouncy springs; Standard stays subtle")
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                        color: M3Tokens.color.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                M3.ButtonGroup {
                    variant: "connected"
                    size: "xs"
                    buttonVariant: "tonal"
                    selectionMode: "single"
                    selectionRequired: true
                    model: root.motionSchemeOptions
                    selectedIndex: root.selectedMotionIndex
                    onItemClicked: idx => PersonalizationConfig.setShellMotionScheme(root.motionSchemeOptions[idx].value)
                }
            }
        }

        PreferenceToggle {
            icon: "motion_photos_off"
            text: I18n.tr("Reduce motion")
            subtext: I18n.tr("Use subtle fades instead of spring motion")
            checked: PersonalizationConfig.shellReducedMotion
            modified: PersonalizationConfig.shellReducedMotion
            onToggled: PersonalizationConfig.setShellReducedMotion(checked)
            onResetRequested: PersonalizationConfig.setShellReducedMotion(false)
        }
    }
}
