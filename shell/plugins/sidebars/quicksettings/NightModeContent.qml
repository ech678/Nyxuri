pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.theme
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"

// Focused M3 Expressive Night Mode & Display Tuning submenu.
// Replaces the heavy embedded desktop settings form while preserving 100% of
// DisplayColor functionality (advanced schedule/location folds away cleanly).
WidgetPanel {
    id: root

    property string roleId: "quicksettings"
    property bool showAdvancedSchedule: false

    readonly property var preferences: DisplayColor.preferences
    readonly property var timePattern: /^([01][0-9]|2[0-3]):[0-5][0-9]$/
    readonly property var scheduleOptions: [
        { "label": I18n.tr("Fixed"), "value": "fixed" },
        { "label": I18n.tr("Time"), "value": "time" },
        { "label": I18n.tr("Sunrise"), "value": "location" }
    ]
    readonly property int activeScheduleIndex: {
        const idx = root.scheduleOptions.findIndex(opt => opt.value === root.preferences.mode);
        return idx >= 0 ? idx : 0;
    }

    function timeText(minutes) {
        return Math.floor(minutes / 60).toString().padStart(2, "0") + ":" + (minutes % 60).toString().padStart(2, "0");
    }

    function setTime(key, text) {
        const parts = String(text || "").split(":").map(Number);
        if (parts.length === 2 && parts[0] >= 0 && parts[0] < 24 && parts[1] >= 0 && parts[1] < 60)
            DisplayColor.setPreference(key, parts[0] * 60 + parts[1]);
    }

    Component.onCompleted: DisplayColor.setConsumer("night-mode-subview", true)
    Component.onDestruction: DisplayColor.setConsumer("night-mode-subview", false)

    title: I18n.tr("Night Mode")
    icon: "nightlight"
    showBackButton: true
    backAction: () => WidgetState.setSidebarView(root.roleId, SidebarPolicy.defaultView(root.roleId))

    headerTools: M3.Switch {
        checked: root.preferences.nightEnabled
        enabled: DisplayColor.ready && DisplayColor.available
        accessibleName: I18n.tr("Night Mode")
        onToggled: checked => DisplayColor.setPreference("nightEnabled", checked)
    }

    SidebarFlickable {
        id: sidebarScroll
        maskCornerRadius: M3Tokens.shape.large
        maskTopCorners: true
        maskBottomCorners: true
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: content.implicitHeight + sidebarScroll.contentTopInset

        ColumnLayout {
            id: content
            y: sidebarScroll.contentTopInset
            width: parent.width
            spacing: 0

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: M3Tokens.spacing.small
                visible: !DisplayColor.available
                message: I18n.tr("The compositor does not provide Gamma control")
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: M3Tokens.spacing.small
                visible: DisplayColor.error !== ""
                tone: "error"
                message: DisplayColor.error
            }

            // 1. Night light (primary controls)
            SectionLabel {
                first: true
                text: I18n.tr("Night light")
            }

            SegmentedGroup {
                SliderRow {
                    Layout.fillWidth: true
                    label: I18n.tr("Color temperature")
                    valueLabel: Math.round(root.preferences.nightTemperature) + " K"
                    from: 1000
                    to: 6500
                    stepSize: 100
                    value: root.preferences.nightTemperature
                    enabled: DisplayColor.ready && root.preferences.nightEnabled
                    onMoved: v => DisplayColor.setPreference("nightTemperature", v)
                }

                M3.MorphSurface {
                    property bool isSegmentedRow: true
                    property bool first: false
                    property bool last: true
                    Layout.fillWidth: true
                    implicitHeight: modeCol.implicitHeight + M3Tokens.padding.small * 2
                    surfaceColor: M3Tokens.color.m3surfaceContainerHigh
                    animateRadius: false
                    topLeftRadius: first ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
                    topRightRadius: first ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
                    bottomLeftRadius: last ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
                    bottomRightRadius: last ? M3Tokens.shape.large : M3Tokens.shape.extraSmall

                    ColumnLayout {
                        id: modeCol
                        anchors.fill: parent
                        anchors.leftMargin: M3Tokens.padding.medium
                        anchors.rightMargin: M3Tokens.padding.medium
                        anchors.topMargin: M3Tokens.padding.small
                        anchors.bottomMargin: M3Tokens.padding.small
                        spacing: M3Tokens.spacing.small

                        M3.Label {
                            role: "labelLarge"
                            emphasized: true
                            text: I18n.tr("Schedule")
                            color: M3Tokens.color.m3onSurface
                        }

                        M3.ButtonGroup {
                            Layout.fillWidth: true
                            variant: "connected"
                            size: "xs"
                            buttonVariant: "tonal"
                            fillWidth: true
                            selectionMode: "single"
                            selectionRequired: true
                            selectedIndex: root.activeScheduleIndex
                            model: root.scheduleOptions
                            onItemClicked: idx => DisplayColor.setPreference("mode", root.scheduleOptions[idx].value)
                        }
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    visible: root.preferences.nightEnabled && root.preferences.mode !== "fixed"
                    iconName: "schedule"
                    title: I18n.tr("%1 K").arg(DisplayColor.schedule.temperature) + " · " + (DisplayColor.schedule.period === "day" ? I18n.tr("Daytime") : I18n.tr("Nighttime"))
                    supportingText: DisplayColor.schedule.next > 0
                        ? (DisplayColor.schedule.transitioning ? I18n.tr("Transition ends") : I18n.tr("Next transition")) + ": " + Qt.formatDateTime(new Date(DisplayColor.schedule.next), "ddd hh:mm")
                        : ""
                }
            }

            // 2. Display tuning (dimming / gamma / contrast)
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.medium
                Layout.bottomMargin: M3Tokens.spacing.extraSmall
                Layout.leftMargin: M3Tokens.padding.extraSmall
                Layout.rightMargin: M3Tokens.padding.extraSmall

                M3.Label {
                    Layout.fillWidth: true
                    role: "labelLarge"
                    emphasized: true
                    text: I18n.tr("Display tuning")
                    color: M3Tokens.color.m3primary
                }

                M3.Button {
                    size: "xs"
                    variant: "text"
                    visible: Math.round(root.preferences.dimming * 100) !== 100
                        || Math.round(root.preferences.gamma * 100) !== 100
                        || Math.round(root.preferences.contrast * 100) !== 100
                    text: I18n.tr("Reset")
                    onClicked: {
                        DisplayColor.setDimming(1.0);
                        DisplayColor.setPreference("gamma", 1.0);
                        DisplayColor.setPreference("contrast", 1.0);
                    }
                }
            }

            SegmentedGroup {
                SliderRow {
                    Layout.fillWidth: true
                    label: I18n.tr("Software dimming")
                    valueLabel: Math.round(root.preferences.dimming * 100) + "%"
                    from: 25
                    to: 100
                    stepSize: 1
                    value: root.preferences.dimming * 100
                    enabled: DisplayColor.ready
                    onMoved: v => DisplayColor.setDimming(v / 100)
                }

                SliderRow {
                    Layout.fillWidth: true
                    label: I18n.tr("Gamma")
                    valueLabel: Math.round(root.preferences.gamma * 100) + "%"
                    from: 50
                    to: 200
                    stepSize: 1
                    value: root.preferences.gamma * 100
                    enabled: DisplayColor.ready
                    onMoved: v => DisplayColor.setPreference("gamma", v / 100)
                }

                SliderRow {
                    Layout.fillWidth: true
                    label: I18n.tr("Contrast")
                    valueLabel: Math.round(root.preferences.contrast * 100) + "%"
                    from: 50
                    to: 200
                    stepSize: 1
                    value: root.preferences.contrast * 100
                    enabled: DisplayColor.ready
                    onMoved: v => DisplayColor.setPreference("contrast", v / 100)
                }
            }

            // 3. Collapsible advanced schedule & location (zero lost functionality)
            Item {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.medium
                visible: root.preferences.nightEnabled && root.preferences.mode !== "fixed"
                implicitHeight: advCol.implicitHeight

                ColumnLayout {
                    id: advCol
                    width: parent.width
                    spacing: M3Tokens.dp(2)

                    SettingsRow {
                        Layout.fillWidth: true
                        first: true
                        last: !root.showAdvancedSchedule
                        iconName: root.preferences.mode === "location" ? "location_on" : "access_time"
                        title: I18n.tr("Schedule & location")
                        interactive: true
                        onClicked: root.showAdvancedSchedule = !root.showAdvancedSchedule

                        trailing: MaterialSymbol {
                            text: root.showAdvancedSchedule ? "expand_less" : "expand_more"
                            iconSize: M3Tokens.size.iconS
                            color: M3Tokens.color.m3onSurfaceVariant
                        }
                    }

                    SegmentedGroup {
                        visible: root.showAdvancedSchedule
                        connectTop: false

                        // Time mode fields
                        FieldRow {
                            visible: root.preferences.mode === "time"
                            label: I18n.tr("Night starts")
                            textValue: root.timeText(root.preferences.start)
                            onCommitted: v => {
                                if (root.timePattern.test(v))
                                    root.setTime("start", v);
                            }
                        }

                        FieldRow {
                            visible: root.preferences.mode === "time"
                            label: I18n.tr("Day starts")
                            textValue: root.timeText(root.preferences.end)
                            onCommitted: v => {
                                if (root.timePattern.test(v))
                                    root.setTime("end", v);
                            }
                        }

                        // Location mode fields
                        FieldRow {
                            visible: root.preferences.mode === "location"
                            label: I18n.tr("Latitude")
                            textValue: root.preferences.latitude === null ? "" : String(root.preferences.latitude)
                            onCommitted: v => {
                                const trimmed = String(v || "").trim();
                                if (trimmed === "" || (!isNaN(Number(trimmed)) && Number(trimmed) >= -90 && Number(trimmed) <= 90))
                                    DisplayColor.setPreference("latitude", trimmed === "" ? null : Number(trimmed));
                            }
                        }

                        FieldRow {
                            visible: root.preferences.mode === "location"
                            label: I18n.tr("Longitude")
                            textValue: root.preferences.longitude === null ? "" : String(root.preferences.longitude)
                            onCommitted: v => {
                                const trimmed = String(v || "").trim();
                                if (trimmed === "" || (!isNaN(Number(trimmed)) && Number(trimmed) >= -180 && Number(trimmed) <= 180))
                                    DisplayColor.setPreference("longitude", trimmed === "" ? null : Number(trimmed));
                            }
                        }

                        SettingsRow {
                            visible: root.preferences.mode === "location"
                            Layout.fillWidth: true
                            title: I18n.tr("Automatic IP location")
                            trailing: M3.Switch {
                                checked: root.preferences.useIP
                                onToggled: checked => DisplayColor.setPreference("useIP", checked)
                            }
                        }

                        SettingsRow {
                            visible: root.preferences.mode === "location" && root.preferences.useIP
                            Layout.fillWidth: true
                            iconName: "refresh"
                            title: I18n.tr("Refresh location")
                            interactive: !DisplayColor.locating
                            enabled: !DisplayColor.locating
                            onClicked: DisplayColor.locate()
                        }

                        SettingsRow {
                            visible: root.preferences.mode === "location"
                            Layout.fillWidth: true
                            iconName: "cloud"
                            title: I18n.tr("Use weather location")
                            interactive: DisplayColor.ready
                            enabled: DisplayColor.ready
                            onClicked: DisplayColor.useWeatherLocation()
                        }

                        SliderRow {
                            Layout.fillWidth: true
                            label: I18n.tr("Day temperature")
                            valueLabel: Math.round(root.preferences.dayTemperature) + " K"
                            from: 1000
                            to: 10000
                            stepSize: 100
                            value: root.preferences.dayTemperature
                            onMoved: v => DisplayColor.setPreference("dayTemperature", v)
                        }

                        SliderRow {
                            Layout.fillWidth: true
                            label: I18n.tr("Transition duration")
                            valueLabel: Math.round(root.preferences.transition) + I18n.tr(" min")
                            from: 0
                            to: 180
                            stepSize: 1
                            value: root.preferences.transition
                            onMoved: v => DisplayColor.setPreference("transition", v)
                        }
                    }
                }
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.small
                visible: DisplayColor.locationError !== ""
                message: DisplayColor.locationError
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.small
                visible: DisplayColor.scheduleWarning !== ""
                message: DisplayColor.scheduleWarning
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.small
                readonly property var failedOutputs: DisplayColor.outputs.filter(o => o.state === "failed" || o.state === "unavailable")
                visible: DisplayColor.available && failedOutputs.length > 0
                tone: "error"
                message: I18n.tr("Gamma control unavailable: %1").arg(failedOutputs.map(o => o.name).join(", "))
            }

            // Bottom scroll clearance for rounded viewport mask
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: M3Tokens.dp(24)
            }
        }
    }

    component SliderRow: M3.MorphSurface {
        id: sRow
        property bool isSegmentedRow: true
        property bool first: true
        property bool last: true
        property string label: ""
        property string valueLabel: ""
        property real from: 0
        property real to: 100
        property real stepSize: 1
        property real value: 0

        signal moved(real value)

        implicitHeight: sCol.implicitHeight + M3Tokens.padding.small * 2
        tonalElevation: 2
        surfaceColor: M3Tokens.color.m3surfaceContainerHigh
        animateRadius: false
        topLeftRadius: sRow.first ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
        topRightRadius: sRow.first ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
        bottomLeftRadius: sRow.last ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
        bottomRightRadius: sRow.last ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
        opacity: enabled ? 1 : M3Tokens.stateOpacity.disabledContent

        ColumnLayout {
            id: sCol
            anchors.fill: parent
            anchors.leftMargin: M3Tokens.padding.medium
            anchors.rightMargin: M3Tokens.padding.medium
            anchors.topMargin: M3Tokens.padding.small
            anchors.bottomMargin: M3Tokens.padding.small
            spacing: M3Tokens.dp(2)

            RowLayout {
                Layout.fillWidth: true

                M3.Label {
                    Layout.fillWidth: true
                    role: "labelLarge"
                    emphasized: true
                    text: sRow.label
                    color: M3Tokens.color.m3onSurface
                }

                M3.Label {
                    role: "labelMedium"
                    fontKind: "numeric"
                    text: sRow.valueLabel
                    color: M3Tokens.color.m3onSurfaceVariant
                }
            }

            M3.Slider {
                Layout.fillWidth: true
                size: "m"
                from: sRow.from
                to: sRow.to
                stepSize: sRow.stepSize
                value: sRow.value
                showStops: false
                outerCornerOverride: M3Tokens.shape.large
                autoUpdateValue: false
                wheelEnabled: true
                enabled: sRow.enabled
                accessibleName: sRow.label
                onMoved: v => sRow.moved(v)
            }
        }
    }

    component FieldRow: M3.MorphSurface {
        id: fRow
        property bool isSegmentedRow: true
        property bool first: false
        property bool last: false
        property string label: ""
        property string textValue: ""

        signal committed(string value)

        implicitHeight: fLayout.implicitHeight + M3Tokens.padding.small * 2
        tonalElevation: 2
        surfaceColor: M3Tokens.color.m3surfaceContainerHigh
        animateRadius: false
        topLeftRadius: fRow.first ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
        topRightRadius: fRow.first ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
        bottomLeftRadius: fRow.last ? M3Tokens.shape.large : M3Tokens.shape.extraSmall
        bottomRightRadius: fRow.last ? M3Tokens.shape.large : M3Tokens.shape.extraSmall

        RowLayout {
            id: fLayout
            anchors.fill: parent
            anchors.leftMargin: M3Tokens.padding.medium
            anchors.rightMargin: M3Tokens.padding.medium
            anchors.topMargin: M3Tokens.padding.small
            anchors.bottomMargin: M3Tokens.padding.small
            spacing: M3Tokens.spacing.small

            M3.Label {
                Layout.fillWidth: true
                role: "bodyMedium"
                text: fRow.label
                color: M3Tokens.color.m3onSurface
            }

            M3.TextField {
                id: fieldInput
                Layout.preferredWidth: M3Tokens.dp(120)
                variant: "outlined"
                text: fRow.textValue
                onAccepted: fRow.committed(fieldInput.text)
                onEditingFinished: fRow.committed(fieldInput.text)
            }
        }
    }
}
