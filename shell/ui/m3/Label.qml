pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

// Canonical Material 3 Expressive typography primitive.
// Maps all 30 official Baseline / Emphasized roles directly to M3Tokens.type
// and always binds M3Tokens.font family, renderType, and hintingPreference so
// controls never fall back to Qt's default system font.
Text {
    id: root

    property string role: "bodyMedium"
    property bool emphasized: false
    // "ui" | "mono" | "numeric" | "expressive"
    property string fontKind: "ui"
    // Opt-in fixed line height for multi-line body copy; false keeps single-line
    // labels optically centered inside compact buttons/pills.
    property bool applyLineHeight: false

    readonly property var _familyTable: root.emphasized ? M3Tokens.type.emphasized : M3Tokens.type.baseline
    readonly property var _style: {
        const s = root._familyTable[root.role];
        return s !== undefined ? s : M3Tokens.type.baseline.bodyMedium;
    }

    readonly property string _resolvedFamily: {
        switch (root.fontKind) {
        case "mono":
            return M3Tokens.font.mono;
        case "numeric":
            return M3Tokens.font.numeric;
        case "expressive":
            return M3Tokens.font.expressive;
        default:
            return M3Tokens.font.ui;
        }
    }

    color: M3Tokens.color.m3onSurface
    renderType: M3Tokens.font.renderType
    lineHeightMode: root.applyLineHeight ? Text.FixedHeight : Text.ProportionalHeight
    lineHeight: root.applyLineHeight ? M3Tokens.scaledSize(root._style.lineHeight) : 1.0

    font.family: root._resolvedFamily
    font.pixelSize: M3Tokens.scaledSize(root._style.size)
    font.weight: root._style.weight
    font.letterSpacing: root._style.tracking
    font.hintingPreference: M3Tokens.font.hintingPreference
}
