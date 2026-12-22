import QtQuick

// Test double: carries the defaults of the real StyledText that change layout.
Text {
    textFormat: Text.PlainText
    wrapMode: Text.WordWrap
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
