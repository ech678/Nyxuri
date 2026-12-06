import QtQuick
import qs.commons

// Always reserves its layout slot. Only the existing spinner changes visibility.
Item {
    id: root

    property bool busy: false
    property color spinnerColor: Appearance.colors.colPrimary

    implicitWidth: Metrics.iconM
    implicitHeight: Metrics.iconM
    Accessible.ignored: true

    Loader {
        anchors.centerIn: parent
        active: root.busy
        visible: root.busy
        sourceComponent: BrailleSpinner {
            running: root.busy && root.visible
            dotColor: root.spinnerColor
        }
    }

}
