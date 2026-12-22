pragma Singleton
import QtQuick

// Test double for the DMS `ToastService` singleton: records every toast.
QtObject {
    property var toasts: [] // test-only

    function showInfo(message, details = "", command = "", category = "") {
        toasts.push({ level: "info", message: message, details: details });
    }

    function showWarning(message, details = "", command = "", category = "") {
        toasts.push({ level: "warning", message: message, details: details });
    }

    function showError(message, details = "", command = "", category = "") {
        toasts.push({ level: "error", message: message, details: details });
    }

    function last() { // test-only
        return toasts.length ? toasts[toasts.length - 1] : null;
    }

    function reset() { // test-only
        toasts = [];
    }
}
