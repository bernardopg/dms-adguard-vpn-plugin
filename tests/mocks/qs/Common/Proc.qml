pragma Singleton
import QtQuick

// Test double for the DMS `Proc` singleton.  Nothing is executed: every call
// is recorded and answered by `responder`, which plays the role of the
// operating system.  A responder that returns `undefined` leaves the call
// pending so a test can observe the in-flight state and `complete()` it later.
QtObject {
    id: root

    property var calls: [] // test-only
    property var responder: null // test-only

    function runCommand(id, command, callback, debounceMs, timeoutMs, owner) {
        const call = {
            id: id,
            command: command,
            callback: callback,
            debounceMs: debounceMs,
            timeoutMs: timeoutMs,
            done: false,
            stdout: "",
            exitCode: -1
        };
        calls.push(call);

        if (!responder) {
            return;
        }
        const answer = responder(command, call);
        if (answer === undefined || answer === null) {
            return;
        }
        complete(call, answer.stdout, answer.exitCode);
    }

    function complete(call, stdout, exitCode) { // test-only
        if (call.done) {
            return;
        }
        call.done = true;
        call.stdout = stdout === undefined ? "" : stdout;
        call.exitCode = exitCode === undefined ? 0 : exitCode;
        if (call.callback) {
            call.callback(call.stdout, call.exitCode);
        }
    }

    function pending() { // test-only
        return calls.filter(call => !call.done);
    }

    function reset() { // test-only
        calls = [];
        responder = null;
    }
}
