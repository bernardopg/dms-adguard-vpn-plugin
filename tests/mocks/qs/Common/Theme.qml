pragma Singleton
import QtQuick

// Test double for the DMS `Theme` singleton: only the tokens the plugin reads.
QtObject {
    readonly property color primary: "#3b82f6"
    readonly property color primaryContainer: "#1e3a8a"
    readonly property color surfaceText: "#e5e7eb"
    readonly property color surfaceVariantText: "#9ca3af"
    readonly property color surfaceContainer: "#1f2937"
    readonly property color surfaceContainerHigh: "#273244"
    readonly property color surfaceContainerHighest: "#334155"
    readonly property color outlineVariant: "#475569"
    readonly property color widgetIconColor: "#cbd5e1"
    readonly property color widgetTextColor: "#f1f5f9"
    readonly property color warning: "#f59e0b"
    readonly property color error: "#ef4444"
    readonly property color success: "#22c55e"

    readonly property int cornerRadius: 12
    readonly property int cornerRadiusL: 16
    readonly property real buttonHeightM: 56
    readonly property real buttonHeightS: 40
    readonly property real buttonHeightXS: 32
    readonly property real buttonHeightXXS: 28
    readonly property real iconButtonSize: 40
    readonly property real iconSize: 24
    readonly property real iconSizeMedium: 20
    readonly property real iconSizeSmall: 16
    readonly property int fontSizeXLarge: 20
    readonly property int spacingXXS: 2
    readonly property string monoFontFamily: "monospace"
    readonly property int fontSizeSmall: 12
    readonly property int fontSizeMedium: 14
    readonly property int fontSizeLarge: 16
    readonly property int spacingXS: 4
    readonly property int spacingS: 8
    readonly property int spacingM: 12
    readonly property int spacingL: 16
    readonly property int spacingXL: 24

    function fullRadius(width, height) {
        return Math.min(width, height) / 2;
    }

    function withAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
}
