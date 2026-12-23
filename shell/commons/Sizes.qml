pragma Singleton
import Quickshell

Singleton {
    // Global size scale. The bar/sidebar tokens below are logical pixels tuned
    // for 1.0; lower it to shrink the shell together with Metrics (type lives
    // in NexusStyle). lockHeightMult and lockRatio are ratios, not sizes.
    readonly property real scale: 0.85

    readonly property real cornerRadius: 10 * scale
    readonly property real barIconSize: 20 * scale
    readonly property real barHeight: 44 * scale
    readonly property real verticalBarWidth: 44 * scale
    readonly property real lockHeightMult: 0.7
    readonly property real lockRatio: 16 / 9
}
