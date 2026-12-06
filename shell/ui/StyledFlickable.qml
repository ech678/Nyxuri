import QtQuick
import QtQuick.Controls

Flickable {
    id: root

    clip: true
    maximumFlickVelocity: 3500
    boundsBehavior: Flickable.DragOverBounds

    property bool smoothWheelScrolling: true
    // Compatibility for existing callers; the shared policy is now enabled by default.
    property alias fasterTouchpadScroll: root.smoothWheelScrolling
    property bool showVerticalScrollBar: true
    // Fractional implicit heights routinely leave a sub-pixel overflow that is
    // invisible but still trips ScrollBar.AsNeeded; only real overflow qualifies.
    readonly property bool contentOverflows: contentHeight > height + 0.5

    ScrollBar.vertical: StyledScrollBar {
        policy: root.showVerticalScrollBar && root.contentOverflows ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
    }

    WheelScrollController {
        flickable: root
        enabled: root.smoothWheelScrolling && root.interactive
        orientation: root.flickableDirection === Flickable.HorizontalFlick || (root.flickableDirection
                                                                               !== Flickable.VerticalFlick
                                                                               && root.contentWidth
                                                                               > root.width
                                                                               && root.contentHeight
                                                                               <= root.height)
                     ? Qt.Horizontal : Qt.Vertical
    }
}
