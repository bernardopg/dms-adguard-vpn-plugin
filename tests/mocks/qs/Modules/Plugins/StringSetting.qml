import QtQuick

// Test double: holds the declarative contract of a DMS setting row and
// persists through the enclosing PluginSettings, like the real control.
Item {
    id: root

    required property string settingKey
    required property string label
    property string description: ""
    property string defaultValue
    property string value: defaultValue
    property string placeholder: ""
    width: parent ? parent.width : 0
    height: 1

    function findSettings() { // test-only
        let item = parent;
        while (item) {
            if (item.saveValue !== undefined && item.loadValue !== undefined) {
                return item;
            }
            item = item.parent;
        }
        return null;
    }

    function loadValue() {
        const settings = findSettings();
        if (settings) {
            value = settings.loadValue(settingKey, defaultValue);
        }
    }

    // What the real control does when the user changes it.
    function userSet(newValue) { // test-only
        value = newValue;
        const settings = findSettings();
        if (settings) {
            settings.saveValue(settingKey, newValue);
        }
    }

    Component.onCompleted: loadValue()
}
