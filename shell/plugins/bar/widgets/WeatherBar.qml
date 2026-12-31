import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import QtQuick
import QtQuick.Layouts
import "../common"
import "../host"
import "../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults

// Pure weather widget content. Outer capsule chrome belongs to BarCapsule;
// no isMaterial dual layout.
MouseArea {
    id: root

    property bool hovered: false
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"

    readonly property bool showTemp: BarWidgetDefaults.option("weather", root.widgetEntry, "showTemp") !== false
    readonly property bool showConditionIcon: BarWidgetDefaults.option("weather", root.widgetEntry, "showConditionIcon") !== false
    readonly property bool compactMode: BarWidgetDefaults.option("weather", root.widgetEntry, "compactMode") === true
    readonly property color resolvedIconColor: root.iconColorOverridden ? root.iconColor : root.contentColor
    readonly property bool circularWhenCompact: root.showConditionIcon && !root.showTemp
    readonly property bool consumesRightClick: true

    readonly property bool hasData: WeatherService.hasValidData
    readonly property string tempText: root.hasData ? (Math.round(UiPreferences.weatherTemperature(WeatherService.currentTemperatureC)) + "°") : "--°"
    readonly property string iconName: root.hasData ? WeatherService.currentIconName : "cloud"

    implicitWidth: root.vertical ? Math.max(24, contentLoader.implicitWidth) : (contentLoader.item?.implicitWidth ?? 0)
    implicitHeight: root.vertical ? (contentLoader.item?.implicitHeight ?? 0) : Math.max(20, contentLoader.implicitHeight)

    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    hoverEnabled: true
    readonly property bool clickForDetails: !root.barAxes.hoverPopouts
    onEntered: root.hovered = true
    onExited: root.hovered = false
    property string weatherLeaseOwner: ""
    Component.onCompleted: {
        root.weatherLeaseOwner = WeatherService.allocateLeaseId("bar.weather");
        WeatherService.acquire(root.weatherLeaseOwner);
    }
    Component.onDestruction: WeatherService.release(root.weatherLeaseOwner)

    onClicked: mouse => {
        if (BarWidgetActions.dispatchMouse("weather", root.widgetEntry, mouse.button)) {
            mouse.accepted = true;
            return;
        }
        if (mouse.button === Qt.LeftButton && root.clickForDetails)
            weatherPopup.active = !weatherPopup.active;
    }

    onPressed: mouse => {
        if (mouse.button === Qt.RightButton) {
            WeatherService.refresh();
            ActionGateway.execute(["notify-send", I18n.tr("Weather"), I18n.tr("Refreshing (manually triggered)"), "-a", "Shell"], "bar.weather");
            mouse.accepted = false;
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
            spacing: 5

            MaterialSymbol {
                visible: root.showConditionIcon
                fill: 1
                text: root.iconName
                iconSize: (root.compactMode ? NexusStyle.font.bodyMedium : NexusStyle.font.bodyLarge) * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                color: root.resolvedIconColor
                Layout.alignment: Qt.AlignVCenter
            }

            StyledText {
                visible: root.showTemp
                font.pixelSize: (root.compactMode ? NexusStyle.font.bodySmall : NexusStyle.font.bodyMedium) * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                color: root.contentColor
                text: root.tempText
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    Component {
        id: colContent
        ColumnLayout {
            spacing: 2

            MaterialSymbol {
                visible: root.showConditionIcon
                fill: 1
                text: root.iconName
                iconSize: (root.compactMode ? NexusStyle.font.bodyMedium : NexusStyle.font.bodyLarge) * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                color: root.resolvedIconColor
                Layout.alignment: Qt.AlignHCenter
            }

            StyledText {
                visible: root.showTemp
                font.pixelSize: (root.compactMode ? NexusStyle.font.labelSmall : NexusStyle.font.bodySmall) * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                color: root.contentColor
                text: root.tempText
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }

    WeatherPopup {
        id: weatherPopup
        widgetBar: root.widgetBar
        hoverTarget: root
        hoverActivates: !root.clickForDetails
        closeOnOutsideClick: root.clickForDetails
        onRequestClose: active = false
    }
}
