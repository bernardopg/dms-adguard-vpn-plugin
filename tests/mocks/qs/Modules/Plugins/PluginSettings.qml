import QtQuick
import qs.Services

Item {
    id: root

    required property string pluginId
    property var pluginService: null
    default property alias content: settingsColumn.data
    readonly property alias column: settingsColumn // test-only

    signal settingChanged

    implicitHeight: settingsColumn.implicitHeight

    function saveValue(key, value) {
        PluginService.savePluginData(pluginId, key, value);
        settingChanged();
    }

    function loadValue(key, defaultValue) {
        return PluginService.loadPluginData(pluginId, key, defaultValue);
    }

    Column {
        id: settingsColumn
        width: parent.width
    }
}
