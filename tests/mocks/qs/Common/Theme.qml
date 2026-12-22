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
    readonly property int fontSizeSmall: 12
    readonly property int fontSizeMedium: 14
    readonly property int fontSizeLarge: 16
    readonly property int spacingXS: 4
    readonly property int spacingS: 8
    readonly property int spacingM: 12
    readonly property int spacingL: 16
    readonly property int spacingXL: 24

    function withAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
}
