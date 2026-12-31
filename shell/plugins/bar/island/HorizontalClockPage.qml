pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Horizontal clock style subpage (pure M3 Expressive): NexusPageBase subpage
// with live preview, variable font axes (live `moved` + commit-on-release
// `committed`), connected M3.ButtonGroup live-digit picker, and outlined hex input.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("bar.island-clock")
    isSubPage: true

    readonly property Item searchLeaf: root.flickable

    property string selectedDigit: "h0"
    property string customColorDraft: ""
    readonly property int currentHourTens: clockPreview.h0
    readonly property int currentHourOnes: clockPreview.h1
    readonly property int currentMinuteTens: clockPreview.m0
    readonly property int currentMinuteOnes: clockPreview.m1
    readonly property string currentPeriodLead: clockPreview.periodLead

    readonly property var digitOptions: [
        {
            "value": "h0",
            "label": String(root.currentHourTens)
        },
        {
            "value": "h1",
            "label": String(root.currentHourOnes)
        },
        {
            "value": "separator",
            "label": ":"
        },
        {
            "value": "m0",
            "label": String(root.currentMinuteTens)
        },
        {
            "value": "m1",
            "label": String(root.currentMinuteOnes)
        },
        {
            "value": "ap",
            "label": root.currentPeriodLead
        },
        {
            "value": "periodM",
            "label": "M"
        }
    ]

    readonly property int selectedDigitIndex: {
        for (let i = 0; i < root.digitOptions.length; ++i) {
            if (root.digitOptions[i].value === root.selectedDigit)
                return i;
        }
        return 0;
    }

    function selectedDigitData() {
        const defaults = PersonalizationConfig.horizontalClockDigitDefaults;
        const configured = PersonalizationConfig.horizontalClockDigits;
        return configured && configured[root.selectedDigit] ? configured[root.selectedDigit] : defaults[root.selectedDigit];
    }

    function selectedDigitCustomColor() {
        const data = root.selectedDigitData();
        return String(data && data.customColor || "");
    }

    function updateCustomColorDraft() {
        root.customColorDraft = root.selectedDigitCustomColor();
        if (customColorField && customColorField.inputItem && !customColorField.inputItem.activeFocus)
            customColorField.text = root.customColorDraft;
    }

    function selectedDigitThemeColor() {
        const data = root.selectedDigitData();
        return data && data.colorRole === "inversePrimary" ? M3Tokens.color.m3inversePrimary.toString() : M3Tokens.color.m3primary.toString();
    }

    Component.onCompleted: root.updateCustomColorDraft()
    onSelectedDigitChanged: root.updateCustomColorDraft()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        PreferenceHeader {
            first: true
            text: I18n.tr("Horizontal clock style")
        }

        PreferenceGroup {
            ConnectedRect {
                id: previewCard

                Layout.fillWidth: true
                implicitHeight: clockPreview.implicitHeight + M3Tokens.padding.medium * 2

                HorizontalClockPreview {
                    id: clockPreview

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.small
                    anchors.rightMargin: M3Tokens.padding.small
                    implicitHeight: Math.max(M3Tokens.dp(42), width * 42 / 220)
                }

                SettingsSearchAnchor {
                    id: searchAnchor0
                    target: previewCard
                    anchorId: "bar.island-clock.section.horizontal-clock-style"
                }
            }

            PreferenceToggle {
                icon: "event_busy"
                text: I18n.tr("Hide date")
                checked: PersonalizationConfig.islandHideDate
                onToggled: PersonalizationConfig.setIslandHideDate(checked)
            }

            PreferenceSlider {
                icon: "format_size"
                label: I18n.tr("Font size")
                valueLabel: "px  " + Math.round(PersonalizationConfig.horizontalClockFontSize)
                value: PersonalizationConfig.horizontalClockFontSize
                from: 16
                to: 28
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockFontSize(Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockFontSize(Math.round(value), true)
            }

            PreferenceSlider {
                icon: "format_bold"
                label: I18n.tr("Weight")
                valueLabel: "wght  " + Math.round(PersonalizationConfig.horizontalClockAxes.wght)
                value: PersonalizationConfig.horizontalClockAxes.wght
                from: 1
                to: 1000
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockAxis("wght", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockAxis("wght", Math.round(value), true)
            }

            PreferenceSlider {
                icon: "width"
                label: I18n.tr("Width")
                valueLabel: "wdth  " + Math.round(PersonalizationConfig.horizontalClockAxes.wdth)
                value: PersonalizationConfig.horizontalClockAxes.wdth
                from: 25
                to: 151
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockAxis("wdth", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockAxis("wdth", Math.round(value), true)
            }

            PreferenceSlider {
                icon: "tune"
                label: I18n.tr("Optical size")
                valueLabel: "opsz  " + Math.round(PersonalizationConfig.horizontalClockAxes.opsz)
                value: PersonalizationConfig.horizontalClockAxes.opsz
                from: 6
                to: 144
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockAxis("opsz", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockAxis("opsz", Math.round(value), true)
            }

            PreferenceSlider {
                icon: "contrast"
                label: I18n.tr("Grade")
                valueLabel: "GRAD  " + Math.round(PersonalizationConfig.horizontalClockAxes.GRAD)
                value: PersonalizationConfig.horizontalClockAxes.GRAD
                from: 0
                to: 100
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockAxis("GRAD", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockAxis("GRAD", Math.round(value), true)
            }

            PreferenceSlider {
                icon: "rounded_corner"
                label: I18n.tr("Roundness")
                valueLabel: "ROND  " + Math.round(PersonalizationConfig.horizontalClockAxes.ROND)
                value: PersonalizationConfig.horizontalClockAxes.ROND
                from: 0
                to: 100
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockAxis("ROND", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockAxis("ROND", Math.round(value), true)
            }

            PreferenceSlider {
                icon: "format_italic"
                label: I18n.tr("Slant")
                valueLabel: "slnt  " + Math.round(PersonalizationConfig.horizontalClockAxes.slnt)
                value: PersonalizationConfig.horizontalClockAxes.slnt
                from: -10
                to: 0
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockAxis("slnt", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockAxis("slnt", Math.round(value), true)
            }
        }

        PreferenceHeader {
            text: I18n.tr("Position: %1").arg(root.selectedDigit.toUpperCase())
        }

        PreferenceGroup {
            // The digit picker's labels are the live clock digits — stays a connected button group.
            ConnectedRect {
                id: digitPickerCard

                Layout.fillWidth: true
                implicitHeight: digitPickerColumn.implicitHeight + M3Tokens.padding.medium * 2

                ColumnLayout {
                    id: digitPickerColumn

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.small

                    M3.Label {
                        Layout.fillWidth: true
                        role: "bodyMedium"
                        color: M3Tokens.color.m3onSurface
                        text: I18n.tr("Current digit")
                        elide: Text.ElideRight
                    }

                    M3.ButtonGroup {
                        Layout.fillWidth: true
                        variant: "connected"
                        size: "xs"
                        buttonVariant: "tonal"
                        selectionMode: "single"
                        selectionRequired: true
                        fillWidth: true
                        model: root.digitOptions
                        selectedIndex: root.selectedDigitIndex
                        onItemClicked: idx => {
                            root.selectedDigit = String(root.digitOptions[idx].value);
                            root.updateCustomColorDraft();
                        }
                    }
                }
            }

            PreferenceSelect {
                icon: "palette"
                label: I18n.tr("Color")
                subtext: I18n.tr("Default theme colors follow the Matugen theme")
                model: [
                    {
                        "label": I18n.tr("Primary"),
                        "value": "primary"
                    },
                    {
                        "label": I18n.tr("Inverse"),
                        "value": "inversePrimary"
                    },
                    {
                        "label": I18n.tr("Custom"),
                        "value": "custom"
                    }
                ]
                currentValue: root.selectedDigitData().colorRole
                inputRegionService: PopupInputRegionService
                onSelected: value => {
                    const role = String(value);
                    const color = role === "custom" ? root.selectedDigitCustomColor() || root.selectedDigitThemeColor() : root.selectedDigitCustomColor();
                    PersonalizationConfig.setHorizontalClockDigitColor(root.selectedDigit, role, color, true);
                }
            }

            ConnectedRect {
                visible: root.selectedDigitData().colorRole === "custom"
                Layout.fillWidth: true
                implicitHeight: customColorField.implicitHeight + M3Tokens.padding.medium * 2

                M3.TextField {
                    id: customColorField

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    variant: "outlined"
                    label: I18n.tr("Custom color")
                    text: root.customColorDraft
                    placeholderText: I18n.tr("#RRGGBB or #RRGGBBAA")
                    onTextEdited: edited => root.customColorDraft = edited
                    onAccepted: PersonalizationConfig.setHorizontalClockDigitColor(root.selectedDigit, "custom", text, true)
                    onEditingFinished: PersonalizationConfig.setHorizontalClockDigitColor(root.selectedDigit, "custom", text, true)
                }
            }

            PreferenceSlider {
                icon: "swap_horiz"
                label: I18n.tr("X offset")
                valueLabel: "x  " + Math.round(root.selectedDigitData().x)
                value: root.selectedDigitData().x
                from: -8
                to: 8
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockDigitValue(root.selectedDigit, "x", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockDigitValue(root.selectedDigit, "x", Math.round(value), true)
            }

            PreferenceSlider {
                icon: "swap_vert"
                label: I18n.tr("Y offset")
                valueLabel: "y  " + Math.round(root.selectedDigitData().y)
                value: root.selectedDigitData().y
                from: -6
                to: 6
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockDigitValue(root.selectedDigit, "y", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockDigitValue(root.selectedDigit, "y", Math.round(value), true)
            }

            PreferenceSlider {
                icon: "rotate_right"
                label: I18n.tr("Rotation")
                valueLabel: "°  " + Math.round(root.selectedDigitData().rotation) + "°"
                value: root.selectedDigitData().rotation
                from: -12
                to: 12
                stepSize: 1
                onMoved: value => PersonalizationConfig.setHorizontalClockDigitValue(root.selectedDigit, "rotation", Math.round(value), false)
                onCommitted: value => PersonalizationConfig.setHorizontalClockDigitValue(root.selectedDigit, "rotation", Math.round(value), true)
            }
        }

        // NexusPageBase takes exactly one content child, so Connections rides the layout.
        Connections {
            function onHorizontalClockDigitsChanged() {
                if (customColorField.inputItem && !customColorField.inputItem.activeFocus)
                    root.updateCustomColorDraft();
            }

            target: PersonalizationConfig
        }
    }
}
