pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "."

Item {
    id: root

    readonly property var realScreens: (Quickshell.screens || []).filter(screen => String(screen?.name ?? "").length > 0)

    // Recreate the layer surface when its anchoring topology changes.
    Variants {
        model: DockService.enabled && DockService.position === "bottom" ? root.realScreens : []
        DockSurface {
            required property var modelData
            screen: modelData
            edge: "bottom"
        }
    }
    Variants {
        model: DockService.enabled && DockService.position === "top" ? root.realScreens : []
        DockSurface {
            required property var modelData
            screen: modelData
            edge: "top"
        }
    }
    Variants {
        model: DockService.enabled && DockService.position === "left" ? root.realScreens : []
        DockSurface {
            required property var modelData
            screen: modelData
            edge: "left"
        }
    }
    Variants {
        model: DockService.enabled && DockService.position === "right" ? root.realScreens : []
        DockSurface {
            required property var modelData
            screen: modelData
            edge: "right"
        }
    }
}
