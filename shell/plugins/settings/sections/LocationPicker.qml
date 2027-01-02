pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../../commons/WeatherVisuals.js" as WeatherVisuals
import qs.ui.m3 as M3
import "../components"

// Flattened LocationPicker (zero card-in-card nesting inside ConnectedRect),
// scaled typography (M3Tokens.scaledSize), and click ripple on suggestions.
ColumnLayout {
    id: root

    property string weatherLeaseId: ""
    Component.onCompleted: {
        weatherLeaseId = WeatherService.allocateLeaseId("location-picker");
        WeatherService.acquire(weatherLeaseId);
        root.syncFieldFromService(true);
    }
    Component.onDestruction: {
        searchDebounceTimer.stop();
        if (weatherLeaseId !== "")
            WeatherService.release(weatherLeaseId);
    }

    property var parentModal: null
    property bool active: visible
    property string locationError: ""
    property var suggestions: []
    property bool noResults: false
    property bool resolving: false
    property bool userDirty: false
    property bool suppressSearchOnce: false
    readonly property bool expanded: root.suggestions.length > 0 || root.noResults

    readonly property bool hasCoords: isFinite(Number(WeatherService.latitude)) && isFinite(Number(WeatherService.longitude)) && !(Number(WeatherService.latitude) === 0 && Number(WeatherService.longitude) === 0)
    readonly property string activeCoordsText: root.hasCoords ? (Number(WeatherService.latitude).toFixed(4) + ", " + Number(WeatherService.longitude).toFixed(4)) : "--"
    readonly property string activeTitleText: {
        if (WeatherService.locationName && WeatherService.locationName.length > 0)
            return WeatherService.locationName;
        if (root.hasCoords)
            return root.activeCoordsText;
        return WeatherService.loading ? I18n.tr("Detecting location…") : I18n.tr("Location unavailable");
    }
    readonly property string sourceBadgeText: {
        if (WeatherService.hasManualLocation || WeatherService.locationSource === "manual")
            return I18n.tr("Manual");
        if (WeatherService.locationSource === "cache")
            return I18n.tr("Cached");
        return I18n.tr("Automatic");
    }

    function setFieldQuietly(text) {
        root.suppressSearchOnce = true;
        locationField.text = String(text || "");
        root.suppressSearchOnce = false;
    }

    function syncFieldFromService(force) {
        if (!force && (root.userDirty || locationField.fieldItem.activeFocus))
            return;
        if (WeatherService.locationName && WeatherService.locationName.length > 0)
            root.setFieldQuietly(WeatherService.locationName);
        else if (root.hasCoords)
            root.setFieldQuietly(root.activeCoordsText);
        else
            root.setFieldQuietly("");
    }

    function clearSuggestions() {
        root.suggestions = [];
        root.noResults = false;
    }

    function applySuggestion(entry) {
        if (!entry)
            return;
        searchDebounceTimer.stop();
        root.clearSuggestions();
        root.locationError = "";
        root.userDirty = false;
        root.setFieldQuietly(entry.displayName);
        WeatherService.setManualLocation(entry.latitude, entry.longitude, entry.displayName);
    }

    function runSearch() {
        const query = locationField.text.trim();
        if (query.length < 2 || WeatherVisuals.isCoordinatePair(query)) {
            root.clearSuggestions();
            return;
        }
        WeatherService.searchLocations(query, function (res) {
            if (!root || locationField.text.trim() !== query)
                return;
            if (!res || !res.ok) {
                root.suggestions = [];
                root.noResults = false;
                root.locationError = (res && res.error) ? res.error : I18n.tr("Search failed");
                return;
            }
            root.locationError = "";
            root.suggestions = res.results || [];
            root.noResults = root.suggestions.length === 0;
        });
    }

    function saveLocation() {
        const query = locationField.text.trim();
        if (query === "") {
            root.locationError = I18n.tr("Enter a city name or coordinates");
            return;
        }
        searchDebounceTimer.stop();
        root.locationError = "";
        root.resolving = true;
        WeatherService.resolveAndSetLocation(query, function (res) {
            if (!root)
                return;
            root.resolving = false;
            if (!res || !res.ok) {
                root.locationError = (res && res.error) ? res.error : I18n.tr("Location not found");
                return;
            }
            root.clearSuggestions();
            root.userDirty = false;
            if (res.location && res.location.displayName)
                root.setFieldQuietly(res.location.displayName);
        });
    }

    function useAutomaticLocation() {
        searchDebounceTimer.stop();
        root.clearSuggestions();
        root.locationError = "";
        root.userDirty = false;
        WeatherService.clearManualLocation();
    }

    function closeChildWindows() {
        searchDebounceTimer.stop();
        root.clearSuggestions();
    }

    spacing: M3Tokens.spacing.medium

    Timer {
        id: searchDebounceTimer
        interval: 300
        repeat: false
        onTriggered: root.runSearch()
    }

    Connections {
        target: WeatherService
        function onDataChanged() {
            root.syncFieldFromService(false);
        }
        function onLocationNameChanged() {
            root.syncFieldFromService(false);
        }
    }

    // Active resolved location header (flat row, zero nested card box)
    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            text: WeatherService.hasManualLocation ? "location_on" : "my_location"
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: M3Tokens.color.m3primary
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: root.activeTitleText
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                    elide: Text.ElideRight
                }

                M3.Surface {
                    implicitWidth: sourceLabel.implicitWidth + M3Tokens.padding.small * 2
                    implicitHeight: sourceLabel.implicitHeight + M3Tokens.dp(4)
                    radius: M3Tokens.shape.full
                    surfaceColor: WeatherService.hasManualLocation
                        ? M3Tokens.color.m3secondaryContainer
                        : M3Tokens.material.frostedCardColor(M3Tokens.color.m3surfaceContainerHighest, "high")

                    StyledText {
                        id: sourceLabel
                        anchors.centerIn: parent
                        text: root.sourceBadgeText
                        color: WeatherService.hasManualLocation ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurfaceVariant
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                        font.weight: M3Tokens.type.baseline.labelMedium.weight
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.hasCoords
                text: root.activeCoordsText
                color: M3Tokens.color.m3onSurfaceVariant
                font.family: M3Tokens.font.mono
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                elide: Text.ElideRight
            }
        }

        M3.Button {
            size: "s"
            variant: "tonal"
            text: I18n.tr("Use automatic location")
            icon: "my_location"
            enabled: !WeatherService.loading && !root.resolving
            onClicked: root.useAutomaticLocation()
        }
    }

    // Search input + Save button on one compact row
    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        OutlinedTextField {
            id: locationField

            Layout.fillWidth: true
            labelText: I18n.tr("City or coordinates")
            placeholderText: I18n.tr("Search city (e.g. Chongqing) or enter lat, lon")
            errorText: root.locationError
            onTextChanged: {
                if (root.suppressSearchOnce)
                    return;
                root.locationError = "";
                root.userDirty = true;
                const q = locationField.text.trim();
                if (q.length < 2 || WeatherVisuals.isCoordinatePair(q)) {
                    searchDebounceTimer.stop();
                    root.clearSuggestions();
                } else {
                    searchDebounceTimer.restart();
                }
            }
            onAccepted: root.saveLocation()
        }

        M3.LoadingIndicator {
            size: M3Tokens.size.iconS
            contained: false
            running: WeatherService.loading || WeatherService.geocodingLoading || root.resolving
            visible: running
        }

        M3.Button {
            size: "s"
            variant: "filled"
            text: I18n.tr("Save location")
            icon: "save"
            enabled: !root.resolving && locationField.text.trim().length > 0
            onClicked: root.saveLocation()
        }
    }

    // Inline suggestion divider + list (subtle outline, not double-filled box)
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.expanded
        spacing: M3Tokens.dp(2)

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: M3Tokens.padding.extraSmall
            visible: root.noResults
            text: I18n.tr("No matching cities")
            color: M3Tokens.color.m3onSurfaceVariant
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            horizontalAlignment: Text.AlignHCenter
        }

        Repeater {
            model: root.suggestions

            delegate: Item {
                id: suggestionItem
                required property var modelData

                Layout.fillWidth: true
                implicitHeight: suggestionRow.implicitHeight + M3Tokens.padding.small * 2

                M3.StateLayer {
                    id: suggestionState
                    anchors.fill: parent
                    radius: M3Tokens.shape.medium
                    hovered: suggestionMouse.containsMouse
                    pressed: suggestionMouse.pressed
                    color: M3Tokens.color.m3onSurface
                }

                MouseArea {
                    id: suggestionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => suggestionState.startRipple(mouse.x, mouse.y)
                    onReleased: suggestionState.finishRipple()
                    onCanceled: suggestionState.clearRipple()
                    onClicked: root.applySuggestion(suggestionItem.modelData)
                }

                RowLayout {
                    id: suggestionRow
                    anchors.fill: parent
                    anchors.leftMargin: M3Tokens.padding.medium
                    anchors.rightMargin: M3Tokens.padding.medium
                    spacing: M3Tokens.spacing.small

                    MaterialSymbol {
                        text: "location_city"
                        iconSize: M3Tokens.size.iconS
                        color: M3Tokens.color.m3onSurfaceVariant
                        Layout.alignment: Qt.AlignVCenter
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: suggestionItem.modelData.name
                            color: M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                            font.weight: M3Tokens.type.baseline.bodyMedium.weight
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: String(suggestionItem.modelData.subtitle || "").length > 0
                            text: suggestionItem.modelData.subtitle
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                            elide: Text.ElideRight
                        }
                    }

                    StyledText {
                        text: Number(suggestionItem.modelData.latitude).toFixed(2) + ", " + Number(suggestionItem.modelData.longitude).toFixed(2)
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.family: M3Tokens.font.mono
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
            }
        }
    }
}
