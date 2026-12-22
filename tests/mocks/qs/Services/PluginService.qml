pragma Singleton
import QtQuick

// Test double for the DMS `PluginService` singleton (plugin data store).
QtObject {
    id: root

    property var store: ({}) // test-only

    signal pluginDataChanged(string pluginId)

    function savePluginData(pluginId, key, value) {
        if (!store[pluginId]) {
            store[pluginId] = ({});
        }
        store[pluginId][key] = value;
        pluginDataChanged(pluginId);
        return true;
    }

    function loadPluginData(pluginId, key, defaultValue) {
        const data = store[pluginId];
        if (!data || data[key] === undefined) {
            return defaultValue;
        }
        return data[key];
    }

    // Mirrors SettingsData.getPluginSettingsForPlugin(): a snapshot object.
    function dataFor(pluginId) { // test-only
        return Object.assign({}, store[pluginId] || {});
    }

    // Test helper: replace the whole store for a plugin without notifying.
    function seed(pluginId, data) { // test-only
        store[pluginId] = Object.assign({}, data || {});
    }

    function reset() { // test-only
        store = ({});
    }
}
