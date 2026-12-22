import QtQuick

Column {
    id: root

    property string headerText: ""
    property string detailsText: ""
    property bool showCloseButton: false
    property var closePopout: null
    property var parentPopout: null

    readonly property int headerHeight: popoutHeader.visible ? popoutHeader.height : 0
    readonly property int detailsHeight: popoutDetails.visible ? popoutDetails.implicitHeight : 0
    readonly property alias headerLabel: headerLabel // test-only
    readonly property alias detailsLabel: popoutDetails // test-only

    spacing: 0

    Item {
        id: popoutHeader
        width: parent.width
        height: 40
        visible: root.headerText.length > 0

        Text {
            id: headerLabel
            text: root.headerText
        }
    }

    Text {
        id: popoutDetails
        width: parent.width
        text: root.detailsText
        visible: root.detailsText.length > 0
        wrapMode: Text.WordWrap
    }
}
