pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import "BarDefaults.js" as BarDefaults
import "../../commons/lib/BarScreenLayout.js" as BarScreenLayout
import "../../commons/lib/BarGeometry.js" as BarGeometry

// Per-screen bar topology projection (single source for cross-surface avoidance
// insets and corner-tuck margins). Resolves per-monitor overrides per screen.
Singleton {
    id: root

    readonly property var layouts: Quickshell.screens.map(screen => root.resolve(screen))

    function resolve(screen) {
        const screens = Quickshell.screens;
        const screenNames = screens.map(candidate => candidate.name);
        const inputs = [];
        const configs = Array.isArray(PersonalizationConfig.barConfigs) ? PersonalizationConfig.barConfigs : [];
        configs.forEach(rawConfig => {
            if (!rawConfig)
                return;
            const config = PersonalizationConfig.resolvedBarConfigForScreen(rawConfig, screen);
            if (!config || config.enabled === false)
                return;
            const axes = config.axes;
            if (!axes)
                return;
            if (!BarScreenLayout.coversScreen(axes, screen.name, screenNames))
                return;
            const zone = BarGeometry.screenReservation(axes.thickness, axes.marginEdge, axes.marginOppositeEdge);
            inputs.push({
                id: config.id,
                edge: axes.position,
                reservation: (axes.autoHide === true || axes.reserveSpace === false) ? 0 : zone
            });
        });
        return BarScreenLayout.resolveScreen(inputs, screen.name);
    }

    function forScreen(screen) {
        const name = typeof screen === "string" ? screen : screen ? screen.name : "";
        return root.layouts.find(layout => layout.screenName === name) ?? null;
    }

    function reservation(screen, edge) {
        return BarScreenLayout.reservation(root.forScreen(screen), edge);
    }

    function tuckMargins(screen, barId) {
        return BarScreenLayout.tuckMargins(root.forScreen(screen), barId);
    }
}
