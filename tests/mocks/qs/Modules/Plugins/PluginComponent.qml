import QtQuick
import qs.Services

// Test double for the DMS bar-widget base type.  The three `show*` flags play
// the role of the bar and the popout window: they instantiate the components
// the plugin provides so tests can drive the real UI tree.
Item {
    id: root

    property string layerNamespacePlugin: "plugin"
    property string pluginId: ""
    property var pluginService: null
    property var parentScreen: null
    property real widgetThickness: 30
    property real barThickness: 48
    property var pluginData: ({})

    property Component horizontalBarPill: null
    property Component verticalBarPill: null
    property Component popoutContent: null
    property real popoutWidth: 400
    property real popoutHeight: 0
    readonly property bool hasPopout: popoutContent !== null
    readonly property int iconSize: 20

    property bool showHorizontalPill: false // test-only
    property bool showVerticalPill: false // test-only
    property bool showPopout: false // test-only
    readonly property alias horizontalPillItem: horizontalLoader.item // test-only
    readonly property alias verticalPillItem: verticalLoader.item // test-only
    readonly property alias popoutItem: popoutLoader.item // test-only

    function loadPluginData() {
        pluginData = pluginId ? PluginService.dataFor(pluginId) : ({});
    }

    onPluginIdChanged: loadPluginData()
    Component.onCompleted: loadPluginData()

    Connections {
        target: PluginService
        function onPluginDataChanged(changedPluginId) {
            if (changedPluginId === root.pluginId) {
                root.loadPluginData();
            }
        }
    }

    Loader {
        id: horizontalLoader
        active: root.showHorizontalPill
        sourceComponent: root.horizontalBarPill
    }

    Loader {
        id: verticalLoader
        active: root.showVerticalPill
        sourceComponent: root.verticalBarPill
    }

    Loader {
        id: popoutLoader
        y: 60
        width: root.popoutWidth
        active: root.showPopout
        sourceComponent: root.popoutContent
    }
}
