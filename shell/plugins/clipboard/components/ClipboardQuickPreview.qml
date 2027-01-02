pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.services
import qs.services.input
import qs.ui

// 4. Space-triggered Quick Preview Modal Sheet (for Masonry Notes mode)
Rectangle {
    id: root

    property bool open: false
    property string entryId: ""
    property int currentIndex: -1
    property bool canRestore: true
    property bool canPaste: true
    property bool actionRunning: false
    property string actionError: ""

    signal closeRequested
    signal activateRequested(int idx, bool keepOpen, bool plainText, bool autoPaste)
    signal pinRequested(int idx)
    signal copyTextRequested(string value)
    signal routedKey(var event)

    anchors.fill: parent
    visible: root.open && root.entryId !== ""
    color: Qt.alpha(M3Tokens.color.m3scrim, 0.42)
    radius: 0
    z: 20

    MouseArea {
        anchors.fill: parent
        onClicked: root.closeRequested()
    }

    Loader {
        anchors.centerIn: parent
        width: Math.min(parent.width - M3Tokens.padding.extraLarge, 640)
        height: Math.min(parent.height - M3Tokens.padding.large, 440)
        active: root.open && root.entryId !== ""

        sourceComponent: ClipboardPreviewPane {
            entryId: root.entryId
            modalSheet: true
            canRestore: root.canRestore
            canPaste: root.canPaste
            actionRunning: root.actionRunning
            actionError: root.actionError || (ClipboardService.lastActionError ? ClipboardService.lastActionError.message : "")
            onPasteRequested: plainText => root.activateRequested(root.currentIndex, false, plainText, true)
            onRestoreRequested: plainText => root.activateRequested(root.currentIndex, false, plainText, false)
            onPinRequested: root.pinRequested(root.currentIndex)
            onCopyTextRequested: value => root.copyTextRequested(value)
            onCloseRequested: root.closeRequested()
            onRoutedKey: event => root.routedKey(event)
        }
    }
}
