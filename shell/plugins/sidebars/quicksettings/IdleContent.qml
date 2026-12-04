import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n

WidgetPanel {
    id: panelRoot

    property bool foreground: false
    property real pendingDimFraction: IdleService.dimFraction
    readonly property var timeoutPresetSeconds: [60, 120, 300, 600, 900, 1800, 3600, 7200]

    title: I18n.tr("Idle management")
    icon: "schedule"
    showBackButton: true
    backAction: () => WidgetState.quickSettingsView = "settings"

    function formatTimeout(seconds) {
        const value = Math.max(0, Number(seconds || 0));
        if (value < 60)
            return I18n.tr("%n second(s)", Math.round(value));
        const minutes = value / 60;
        return Math.abs(minutes - Math.round(minutes)) < 0.001 ? I18n.tr("%n minute(s)", Math.round(minutes)) :
                                                                 I18n.tr("%1 minutes").arg(minutes.toFixed(
                                                                                               1));
    }

    function timeoutOptions(currentSeconds) {
        const values = timeoutPresetSeconds.slice();
        const current = Math.max(0, Number(currentSeconds || 0));
        if (current > 0 && values.indexOf(current) === -1)
            values.push(current);
        values.sort((a, b) => a - b);
        return values.map(value => ({
            "seconds": value,
            "label": panelRoot.formatTimeout(value)
        }));
    }

        Timer {
        id: dimFractionCommitTimer
        interval: 250
        repeat: false
        onTriggered: IdleService.setDimFraction(panelRoot.pendingDimFraction)
    }

        SidebarFlickable {
        id: sidebarScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: content.implicitHeight + sidebarScroll.contentTopInset

        ColumnLayout {
        id: content
        y: sidebarScroll.contentTopInset
        width: parent.width
        spacing: Metrics.spacingL

        InlineStatusBanner {
        Layout.topMargin: sidebarScroll.gapFor(0, 1)

        Layout.fillWidth: true
        visible: IdleService.lastError.length > 0
        tone: "error"
        message: IdleService.lastError
    }

        SettingsSection {
        pullExpansion: sidebarScroll.detailExpansion
        Layout.topMargin: sidebarScroll.gapFor(1, 1)

        Layout.fillWidth: true

        SettingsRow {
        Layout.fillWidth: true
        iconName: "coffee"
        title: I18n.tr("Keep awake")
        trailing: StyledSwitch {
        checked: IdleService.inhibited
        enabled: !IdleService.busy
        Accessible.name: I18n.tr("Keep awake")
        onToggled: IdleService.setInhibited(checked)
    }
    }

        SettingsRow {
        Layout.fillWidth: true
        iconName: "schedule"
        title: I18n.tr("Automatic idle")
        trailing: StyledSwitch {
        checked: IdleService.policyEnabled
        enabled: IdleService.policyReady
        Accessible.name: I18n.tr("Automatic idle")
        onToggled: IdleService.setPolicyEnabled(checked)
    }
    }
    }

        StageEditor {
        Layout.topMargin: sidebarScroll.gapFor(2, 1)

        Layout.fillWidth: true
        stageName: "dim"
        stageTitle: I18n.tr("Dim screen")
        stageIcon: "brightness_4"
        showDimFraction: true
    }
        StageEditor {
        Layout.topMargin: sidebarScroll.gapFor(3, 1)

        Layout.fillWidth: true
        stageName: "lock"
        stageTitle: I18n.tr("Lock session")
        stageIcon: "lock"
    }
        StageEditor {
        Layout.topMargin: sidebarScroll.gapFor(4, 1)

        Layout.fillWidth: true
        stageName: "displayOff"
        stageTitle: I18n.tr("Turn off displays")
        stageIcon: "display_settings"
    }
        StageEditor {
        Layout.topMargin: sidebarScroll.gapFor(5, 1)

        Layout.fillWidth: true
        stageName: "suspend"
        stageTitle: I18n.tr("Suspend system")
        stageIcon: "mode_standby"
    }

        SettingsSection {
        Layout.fillWidth: true
        title: I18n.tr("Plugged-in policy")
        iconName: "power"
        supportingText: I18n.tr("These idle actions apply while external power is connected.")
        flat: true
    }

        StageEditor {
        Layout.topMargin: sidebarScroll.gapFor(6, 1)
        Layout.fillWidth: true
        stageName: "dim"
        stageTitle: I18n.tr("Dim screen when plugged in")
        stageIcon: "brightness_4"
        pluggedIn: true
    }
        StageEditor {
        Layout.topMargin: sidebarScroll.gapFor(7, 1)
        Layout.fillWidth: true
        stageName: "lock"
        stageTitle: I18n.tr("Lock session when plugged in")
        stageIcon: "lock"
        pluggedIn: true
    }
        StageEditor {
        Layout.topMargin: sidebarScroll.gapFor(8, 1)
        Layout.fillWidth: true
        stageName: "displayOff"
        stageTitle: I18n.tr("Turn off displays when plugged in")
        stageIcon: "display_settings"
        pluggedIn: true
    }
        StageEditor {
        Layout.topMargin: sidebarScroll.gapFor(9, 1)
        Layout.fillWidth: true
        stageName: "suspend"
        stageTitle: I18n.tr("Suspend system when plugged in")
        stageIcon: "mode_standby"
        pluggedIn: true
    }
    }
    }

        component StageEditor: SettingsSection {
        id: stageEditor
        pullExpansion: sidebarScroll.detailExpansion

        required property string stageName
        required property string stageTitle
        required property string stageIcon
        property bool pluggedIn: false
        property bool showDimFraction: false
        readonly property string propertyPrefix: IdleService.stagePropertyPrefix(stageName, pluggedIn)
        readonly property bool stageEnabled: !!IdleService[propertyPrefix + "Enabled"]
        readonly property real stageTimeout: Number(IdleService[propertyPrefix + "Timeout"] || 0)
        readonly property bool respectInhibitors: pluggedIn ? true : !!IdleService[propertyPrefix + "RespectInhibitors"]
        readonly property bool stageActive: IdleService.stages.some(stage => stage.name === stageName
        && stage.active)
        contentSpacing: Metrics.spacingS

        SettingsRow {
        Layout.fillWidth: true
        iconName: stageEditor.stageIcon
        title: stageEditor.stageTitle
        supportingText: stageEditor.stageActive ? I18n.tr("Triggered") : ""
        trailing: StyledSwitch {
        checked: stageEditor.stageEnabled
        enabled: IdleService.policyReady
        Accessible.name: stageEditor.stageTitle
        onToggled: IdleService.configureStage(stageEditor.stageName, checked, stageEditor.stageTimeout,
        stageEditor.respectInhibitors, stageEditor.pluggedIn)
    }
    }

        SettingsRow {
        Layout.fillWidth: true
        title: I18n.tr("Wait time")
        trailing: SearchSelectMenuField {
        Layout.preferredWidth: 180
        options: panelRoot.timeoutOptions(stageEditor.stageTimeout)
        value: String(stageEditor.stageTimeout)
        textRole: "label"
        valueRole: "seconds"
        maxVisibleItems: 8
        popupBoundsItem: panelRoot
        closeOnAccept: true
        enabled: IdleService.policyReady
        Accessible.name: I18n.tr("%1 wait time").arg(stageEditor.stageTitle)
        onAccepted: value => IdleService.configureStage(stageEditor.stageName, stageEditor.stageEnabled,
        Number(value), stageEditor.respectInhibitors, stageEditor.pluggedIn)
    }
    }

        ColumnLayout {
        Layout.fillWidth: true
        visible: stageEditor.showDimFraction
        spacing: Metrics.spacingS

        Text {
        text: I18n.tr("Dim percentage")
        color: Appearance.colors.colOnLayer2
        font.family: Fonts.ui
        font.pixelSize: NexusStyle.font.bodyMedium
    }

        MaterialSplitSlider {
        id: dimFractionSlider
        Layout.fillWidth: true
        enabled: IdleService.policyReady
        configuration: MaterialSplitSlider.Configuration.M
        from: 0.1
        to: 0.8
        stepSize: 0.05
        stopIndicatorValues: []
        showTooltipOnHover: true
        usePercentTooltip: false
        tooltipContent: Math.round(value * 100) + "%"
        Accessible.name: I18n.tr("Screen dim percentage")
        Binding {
        target: dimFractionSlider
        property: "value"
        value: IdleService.dimFraction
        when: !dimFractionSlider.pressed
    }
        onMoved: {
        panelRoot.pendingDimFraction = value;
        dimFractionCommitTimer.restart();
    }
    }
    }

        SettingsRow {
        Layout.fillWidth: true
        visible: !stageEditor.pluggedIn
        iconName: "coffee"
        title: I18n.tr("Skip while keeping awake")
        trailing: StyledSwitch {
        checked: stageEditor.respectInhibitors
        enabled: IdleService.policyReady
        Accessible.name: I18n.tr("%1: respect keep-awake").arg(stageEditor.stageTitle)
        onToggled: IdleService.configureStage(stageEditor.stageName, stageEditor.stageEnabled,
        stageEditor.stageTimeout, checked)
    }
    }
    }
    }
