import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property string weatherLeaseId: ""
    Component.onCompleted: {
        weatherLeaseId = WeatherService.allocateLeaseId("location-picker");
        WeatherService.acquire(weatherLeaseId);
    }
    Component.onDestruction: {
        if (weatherLeaseId !== "")
            WeatherService.release(weatherLeaseId);
    }

    property var parentModal: null
    property bool active: visible
    property real candidateLatitude: Number(WeatherService.latitude)
    property real candidateLongitude: Number(WeatherService.longitude)
    property string coordinateError: ""
    readonly property bool expanded: false

    function coordinateText(latitudeValue, longitudeValue) {
        return Number(latitudeValue).toFixed(6) + ", " + Number(longitudeValue).toFixed(6);
    }

    function setCandidate(latitudeValue, longitudeValue) {
        root.candidateLatitude = latitudeValue;
        root.candidateLongitude = longitudeValue;
        coordinateField.text = root.coordinateText(latitudeValue, longitudeValue);
        root.coordinateError = "";
    }

    function commitCoordinate() {
        const values = coordinateField.text.trim().split(/[\s,]+/);
        if (values.length !== 2 || values[0] === "" || values[1] === "") {
            root.coordinateError = I18n.tr("Enter latitude and longitude");
            return;
        }
        const latitudeValue = Number(values[0]);
        const longitudeValue = Number(values[1]);
        if (!isFinite(latitudeValue) || latitudeValue < -90 || latitudeValue > 90) {
            root.coordinateError = I18n.tr("Latitude must be between -90 and 90");
            return;
        }
        if (!isFinite(longitudeValue) || longitudeValue < -180 || longitudeValue > 180) {
            root.coordinateError = I18n.tr("Longitude must be between -180 and 180");
            return;
        }
        root.setCandidate(latitudeValue, longitudeValue);
    }

    function returnToSavedLocation() {
        const latitudeValue = Number(WeatherService.latitude);
        const longitudeValue = Number(WeatherService.longitude);
        root.setCandidate(latitudeValue, longitudeValue);
    }

    function saveCoordinate() {
        root.commitCoordinate();
        if (root.coordinateError !== "")
            return;

        WeatherService.setManualLocation(root.candidateLatitude, root.candidateLongitude, root.coordinateText(root.candidateLatitude, root.candidateLongitude));
    }

    function useAutomaticLocation() {
        WeatherService.clearManualLocation();
    }

    function openWindow() {
    }
    function closeChildWindows() {
    }

    spacing: NexusStyle.spacing.medium

    OutlinedTextField {
        id: coordinateField

        Layout.fillWidth: true
        labelText: I18n.tr("Coordinates")
        errorText: root.coordinateError
        text: root.coordinateText(root.candidateLatitude, root.candidateLongitude)
        onTextChanged: root.coordinateError = ""
        onAccepted: root.commitCoordinate()
        onEditingFinished: root.commitCoordinate()
    }

    RowLayout {
        Layout.fillWidth: true

        Item {
            Layout.fillWidth: true
        }

        InlineBusyIndicator {
            busy: WeatherService.loading
        }

        ActionButton {
            id: saveLocationButton

            text: I18n.tr("Save location")
            iconName: "save"
            onClicked: root.saveCoordinate()
        }

        ActionButton {
            text: I18n.tr("Use automatic location")
            iconName: "my_location"
            enabled: !WeatherService.loading
            onClicked: root.useAutomaticLocation()
        }
    }

    Connections {
        target: WeatherService
        function onDataChanged() {
            if (WeatherService.hasManualLocation || WeatherService.locationName === "")
                return;

            root.candidateLatitude = Number(WeatherService.latitude);
            root.candidateLongitude = Number(WeatherService.longitude);
            root.setCandidate(root.candidateLatitude, root.candidateLongitude);
        }
    }
}
