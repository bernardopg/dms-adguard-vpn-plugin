import QtQuick

// Test double for DTextField: same public surface the plugin relies on.
Rectangle {
    id: root

    property alias text: input.text
    property string placeholderText: ""
    property string leftIconName: ""
    property int leftIconSize: 16
    property bool showClearButton: false
    property color backgroundColor: "transparent"
    property color normalBorderColor: "transparent"
    property color focusedBorderColor: "transparent"

    // Test knob: overrides the real focus state, which an offscreen window
    // cannot grant reliably.
    property var focusOverride: undefined // test-only

    signal textEdited
    signal editingFinished
    signal accepted
    signal focusStateChanged(bool hasFocus)

    function getActiveFocus() {
        return focusOverride !== undefined ? !!focusOverride : input.activeFocus;
    }

    function simulateFocus(hasFocus) { // test-only
        focusOverride = hasFocus;
        focusStateChanged(hasFocus);
    }

    implicitHeight: 42
    color: backgroundColor

    TextInput {
        id: input
        anchors.fill: parent
        onAccepted: root.accepted()
        onTextEdited: root.textEdited()
    }
}
