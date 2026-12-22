import QtQuick
import QtTest
import qs.Common
import qs.Services
import "../.."
import "FakeCli.js" as FakeCli

// EN: Behaviour tests for AdGuardVpnService.  Each test gets a fresh Service
//     instance (the runner generates a non-singleton copy) wired to the mocked
//     DMS singletons and to FakeCli, so whole flows run end to end.
// PT-BR: Testes de comportamento do AdGuardVpnService. Cada teste recebe uma
//     instância nova do Service (o runner gera uma cópia não-singleton) ligada
//     aos singletons mockados do DMS e ao FakeCli, rodando fluxos completos.
TestCase {
    id: testCase
    name: "Service"

    readonly property string pluginId: "adguardVPplugin"
    property var cli: null
    property var service: null

    Component {
        id: serviceComponent
        AdGuardVpnServiceUnderTest {}
    }

    function init() {
        Proc.reset();
        PluginService.reset();
        ToastService.reset();
        cli = FakeCli.create();
        Proc.responder = cli.respond;
        service = null;
    }

    // Tests assert on English strings: pin the language so the suite does not
    // depend on the locale of the machine running it.
    // By default the Service is started as if a pill were on screen, without
    // the catch-up refresh a real surface triggers; `idle` starts it unwatched.
    function start(settings, idle) {
        PluginService.seed(pluginId, Object.assign({
            languageOverride: "en_US"
        }, settings || {}));
        PluginService.pluginDataChanged(pluginId);
        service = createTemporaryObject(serviceComponent, testCase);
        verify(service !== null, "service created");
        if (!idle) {
            service.liveSurfaces = ({
                    pill: true
                });
            service.liveSurfaceCount = 1;
            service.applyPolling();
        }
        return service;
    }

    // Timers are declared in this order inside the Service.
    function statusTimer() {
        return service.resources[0];
    }
    function metadataTimer() {
        return service.resources[1];
    }
    function locationsTimer() {
        return service.resources[2];
    }
    function reconnectTimer() {
        return service.resources[3];
    }

    function fire(timer) {
        timer.stop();
        timer.triggered();
    }

    function toasts(level) {
        return ToastService.toasts.filter(toast => toast.level === level);
    }

    function capture(name, script) {
        console.log(`@@CAPTURE ${name} ${encodeURIComponent(script)}`);
    }

    // ------------------------------------------------------------------
    // Startup and settings
    // ------------------------------------------------------------------

    function test_startup_probes_cli_and_loads_everything() {
        start();
        compare(service.cliAvailable, true);
        compare(service.cliVersion, "AdGuard VPN CLI v1.8.4");
        compare(cli.log.slice(0, 5), ["version", "status", "config", "license", "locations"]);
        compare(cli.lastCommand("locations"), ["adguardvpn-cli", "list-locations", "20"]);

        compare(service.isConnected, false);
        compare(service.statusSummary, "Disconnected");
        compare(service.currentMode, "TUN");
        compare(service.currentProtocol, "auto");
        compare(service.currentProtocolRaw, "Default (auto)");
        compare(service.currentUpdateChannel, "release");
        compare(service.dnsUpstream, "1.1.1.1");
        compare(service.socksHost, "127.0.0.1");
        compare(service.socksPort, 1080);
        compare(service.routingMode, "global");
        compare(service.changeSystemDns, false);
        compare(service.accountEmail, "user@example.com");
        compare(service.accountTier, "PREMIUM");
        compare(service.maxDevices, 10);
        compare(service.subscriptionRenewDate, "2027-08-17");
        compare(service.loginRequired, false);
        compare(service.locations.length, 11);
        compare(service.locations[0].label, "Sao Paulo, Brazil (BR)");
        compare(service.locations[10].ping, -1);
        verify(service.lastRefreshMs > 0);
        verify(service.lastLocationsRefreshMs > 0);
        compare(service.lastError, "");

        verify(statusTimer().running);
        verify(metadataTimer().running);
        verify(locationsTimer().running);
        verify(!reconnectTimer().running);
        compare(statusTimer().interval, 8000);
        compare(metadataTimer().interval, 24000);
        compare(locationsTimer().interval, 900000);
    }

    function test_settings_are_sanitized() {
        start({
            adguardBinary: "  /opt/adguard/adguardvpn-cli  ",
            refreshIntervalSec: "1",
            locationsCount: 500,
            connectStrategy: "LOCATION",
            defaultLocation: "  Lisbon ",
            ipStack: "ipv9",
            autoRefreshLocations: "off",
            autoConnectOnStartup: 0,
            autoReconnectOnDrop: "yes",
            useSystemdService: 1,
            bypassMultiRouteCheck: "maybe",
            favoriteLocationTargets: ["br", " Lisbon,  Portugal ", "BR", "", "x".repeat(121)]
        });
        compare(service.adguardBinary, "/opt/adguard/adguardvpn-cli");
        compare(service.refreshIntervalSec, 5, "below the minimum: clamped");
        compare(service.locationsCount, 100);
        compare(service.connectStrategy, "location");
        compare(service.defaultLocation, "Lisbon");
        compare(service.ipStack, "auto");
        compare(service.autoRefreshLocations, false);
        compare(service.autoConnectOnStartup, false);
        compare(service.autoReconnectOnDrop, true);
        compare(service.useSystemdService, true);
        compare(service.bypassMultiRouteCheck, false);
        compare(service.favoriteLocationTargets, ["BR", "Lisbon, Portugal"]);
        verify(!locationsTimer().running, "locations timer off when auto refresh is disabled");
        compare(metadataTimer().interval, 15000);
        // The configured binary is not the fake CLI: the probe must fail.
        compare(service.cliAvailable, false);
    }

    function test_setting_helpers() {
        start();
        compare(service.asInt("abc", 8, 3, 120), 8);
        compare(service.asInt("7", 8), 7);
        compare(service.asInt(500, 8, 3, 120), 120);
        compare(service.asBool(undefined, true), true);
        compare(service.asBool(null, false), false);
        compare(service.asBool(true, false), true);
        compare(service.asBool(" ON ", false), true);
        compare(service.asBool("no", true), false);
        compare(service.asBool("maybe", true), true);
        compare(service.asBool(2, false), true);
        compare(service.asBool(0, true), false);
        compare(service.asBool({}, false), true);
        compare(service.normalizedChoice("QUIC", "auto", ["auto", "quic"]), "quic");
        compare(service.normalizedChoice("udp", "auto", ["auto", "quic"]), "auto");
        compare(service.normalizedChoice(null, "auto", ["auto"]), "auto");
        compare(service.cleanOutput("\x1b[32mConnected\x1b[0m\r\n\x1bM"), "Connected");
        compare(service.stripAnsi(null), "");
        compare(service.t("app.title", "fallback"), "AdGuard VPN");
        compare(service.normalizeFavoriteLocationTargets("BR"), []);
    }

    function test_refresh_interval_bounds_and_empty_binary() {
        start({
            adguardBinary: "",
            refreshIntervalSec: 500,
            locationsCount: 1
        });
        compare(service.adguardBinary, "adguardvpn-cli");
        compare(service.refreshIntervalSec, 120);
        compare(service.locationsCount, 5);
        compare(statusTimer().interval, 120000);
        compare(metadataTimer().interval, 360000);
        compare(locationsTimer().interval, 3600000);
    }

    function test_legacy_favorites_are_migrated() {
        start({
            favoriteLocationIsos: ["br", "us"]
        });
        compare(service.favoriteLocationTargets, ["BR", "US"]);
        compare(PluginService.loadPluginData(pluginId, "favoriteLocationTargets"), ["BR", "US"]);
    }

    function test_settings_change_reconfigures_the_service() {
        start();
        cli.clearLog();

        PluginService.savePluginData("anotherPlugin", "refreshIntervalSec", 60);
        compare(service.refreshIntervalSec, 8, "other plugins are ignored");

        PluginService.savePluginData(pluginId, "refreshIntervalSec", 30);
        compare(service.refreshIntervalSec, 30);
        compare(statusTimer().interval, 30000);
        compare(locationsTimer().interval, 1800000);
        compare(cli.count("version"), 0, "binary unchanged: no new probe");

        PluginService.savePluginData(pluginId, "autoRefreshLocations", false);
        verify(!locationsTimer().running);

        // Restart path with stopped polling timers.
        statusTimer().stop();
        metadataTimer().stop();
        PluginService.savePluginData(pluginId, "autoRefreshLocations", true);
        verify(statusTimer().running);
        verify(metadataTimer().running);
        verify(locationsTimer().running);

        cli.binary = "/usr/local/bin/adguardvpn-cli";
        PluginService.savePluginData(pluginId, "adguardBinary", "/usr/local/bin/adguardvpn-cli");
        compare(cli.count("version"), 1, "binary changed: probe again");
        compare(cli.lastCommand("version")[0], "/usr/local/bin/adguardvpn-cli");
        compare(service.cliAvailable, true);

        service.setMode("socks");
        compare(cli.lastCommand("set-mode")[0], "/usr/local/bin/adguardvpn-cli", "the full path is what runs");
        compare(service.lastCommandText, "adguardvpn-cli config set-mode socks", "the name is what is shown");
    }

    // ------------------------------------------------------------------
    // CLI availability
    // ------------------------------------------------------------------

    function test_missing_cli_degrades_and_recovers() {
        cli.installed = false;
        start();
        compare(service.cliAvailable, false);
        compare(service.isConnected, false);
        compare(service.statusSummary, "adguardvpn-cli unavailable");
        compare(service.lastError, "sh: adguardvpn-cli: command not found");
        compare(statusTimer().interval, 30000, "status poll backs off while the CLI is missing");
        compare(cli.log, ["version"], "nothing else runs without a CLI");

        service.refreshConfig();
        service.refreshLicense();
        service.refreshLocations();
        compare(cli.log, ["version"]);

        service.connectFastest();
        compare(toasts("error").length, 1);
        compare(ToastService.last().details, "adguardvpn-cli is unavailable");
        compare(service.commandRunning, false);

        // The status poll is the recovery probe.
        fire(statusTimer());
        compare(cli.count("status"), 1);
        compare(service.cliAvailable, false);
        compare(service.statusSummary, "sh: adguardvpn-cli: command not found");

        cli.installed = true;
        fire(statusTimer());
        compare(service.cliAvailable, true);
        compare(service.statusSummary, "Disconnected");
        compare(statusTimer().interval, 8000, "normal cadence restored");
    }

    function test_version_probe_without_output_uses_a_translated_error() {
        cli.overrides.version = () => ({
                    stdout: "",
                    exitCode: 126
                });
        start();
        compare(service.cliAvailable, false);
        compare(service.lastError, "Unable to run adguardvpn-cli");
    }

    function test_status_is_skipped_without_binary_and_cli() {
        cli.installed = false;
        start();
        cli.clearLog();
        service.adguardBinary = "";
        service.refreshStatus();
        compare(cli.log, []);
    }

    // ------------------------------------------------------------------
    // Status parsing
    // ------------------------------------------------------------------

    function test_status_connected_with_details() {
        start();
        cli.connected = true;
        cli.location = "SAO PAULO";
        cli.dnsWarning = true;
        service.refreshStatus();
        compare(service.isConnected, true);
        compare(service.connectedLocation, "SAO PAULO");
        compare(service.connectedMode, "TUN");
        compare(service.tunnelInterface, "tun0");
        compare(service.dnsWarning, true);
        compare(service.statusSummary, "Connected (SAO PAULO)");
        compare(service.lastStatusRaw.split("\n").length, 2);
    }

    function test_status_active_but_unavailable_is_connected() {
        start();
        cli.overrides.status = () => ({
                    stdout: "VPN active, but status unavailable\nYou can disconnect by running `adguardvpn-cli disconnect`",
                    exitCode: 10
                });
        service.refreshStatus();
        compare(service.isConnected, true);
        compare(service.connectedLocation, "");
        compare(service.statusSummary, "Connected (status details unavailable)");
        compare(service.lastError, "");
        compare(service.startupStatusKnown, true);
    }

    function test_status_failure_and_empty_output() {
        start();
        cli.overrides.status = () => ({
                    stdout: "Could not reach the daemon",
                    exitCode: 1
                });
        service.refreshStatus();
        compare(service.isConnected, false);
        compare(service.statusSummary, "Could not reach the daemon");
        compare(service.lastError, "Could not reach the daemon");

        cli.overrides.status = () => ({
                    stdout: "",
                    exitCode: 3
                });
        service.refreshStatus();
        compare(service.statusSummary, "Failed to read VPN status");

        cli.overrides.status = () => ({
                    stdout: "  \n",
                    exitCode: 0
                });
        service.refreshStatus();
        compare(service.statusSummary, "No status output");
        compare(service.lastError, "");
    }

    function test_status_unrecognized_output() {
        start();
        cli.overrides.status = () => ({
                    stdout: "Tunnel connected, details pending",
                    exitCode: 0
                });
        service.refreshStatus();
        compare(service.isConnected, true);
        compare(service.statusSummary, "Unrecognized status: Tunnel connected, details pending");

        cli.overrides.status = () => ({
                    stdout: "Daemon is warming up",
                    exitCode: 0
                });
        service.refreshStatus();
        compare(service.isConnected, false);
        compare(service.connectedLocation, "");
        compare(service.statusSummary, "Unrecognized status: Daemon is warming up");
    }

    function test_connected_status_fetches_missing_license() {
        cli.loggedIn = false;
        start();
        compare(service.accountEmail, "");
        compare(service.loginRequired, true);
        cli.clearLog();

        cli.loggedIn = true;
        cli.connected = true;
        cli.location = "MIAMI";
        service.refreshStatus();
        compare(cli.count("license"), 1, "license refreshed because the account is unknown");
        compare(service.accountEmail, "user@example.com");
        compare(service.loginRequired, false);

        cli.clearLog();
        service.refreshStatus();
        compare(cli.count("license"), 0, "account known: no extra license call");
    }

    // ------------------------------------------------------------------
    // License / config / locations
    // ------------------------------------------------------------------

    function test_license_edge_cases() {
        start();
        cli.overrides.license = () => ({
                    stdout: "",
                    exitCode: 1
                });
        service.refreshLicense();
        compare(service.accountEmail, "user@example.com", "silent failure keeps the last good data");

        cli.overrides.license = () => ({
                    stdout: "Login required",
                    exitCode: 0
                });
        service.refreshLicense();
        compare(service.accountEmail, "");
        compare(service.accountTier, "");
        compare(service.maxDevices, 0);
        compare(service.subscriptionRenewDate, "");
        compare(service.loginRequired, true);

        cli.overrides.license = () => ({
                    stdout: "Some unrelated banner",
                    exitCode: 0
                });
        service.refreshLicense();
        compare(service.accountEmail, "", "nothing recognizable: nothing changes");
        compare(service.loginRequired, true);
    }

    function test_license_refresh_is_single_flight_with_watchdog() {
        start();
        cli.clearLog();
        cli.hold.license = true;
        service.refreshLicense();
        service.refreshLicense();
        compare(cli.count("license"), 1, "second request is dropped while one is in flight");
        compare(service.licenseRefreshInFlight, true);
        compare(Proc.pending()[0].timeoutMs, 30000);

        // Watchdog: a request stuck for more than 45 s no longer blocks.
        service.licenseRefreshStartedAtMs = Date.now() - 46000;
        service.refreshLicense();
        compare(cli.count("license"), 2);

        Proc.complete(Proc.pending()[0], cli.licenseText(), 0);
        compare(service.licenseRefreshInFlight, false);
        compare(service.licenseRefreshStartedAtMs, 0);
    }

    function test_config_failure_keeps_state() {
        start();
        cli.overrides.config = () => ({
                    stdout: "config unavailable",
                    exitCode: 1
                });
        service.refreshConfig();
        compare(service.currentMode, "TUN");
        compare(service.lastConfigRaw, "config unavailable");
    }

    function test_locations_failures_back_off_and_keep_the_list() {
        start();
        compare(service.locations.length, 11);

        // Segfault: no output at all.
        cli.overrides.locations = () => ({
                    stdout: "",
                    exitCode: 139
                });
        service.refreshLocations();
        compare(service.locations.length, 11, "last good list survives");
        compare(service.locationsFailureStreak, 1);
        compare(locationsTimer().interval, 1800000);
        compare(service.lastError, "adguardvpn-cli failed to list locations (exit 139)");

        cli.overrides.locations = () => ({
                    stdout: "Network error",
                    exitCode: 1
                });
        service.refreshLocations();
        compare(service.locationsFailureStreak, 2);
        compare(locationsTimer().interval, 3600000);
        compare(service.lastError, "Network error");

        cli.overrides.locations = () => ({
                    stdout: "completely unrelated text",
                    exitCode: 0
                });
        service.refreshLocations();
        compare(service.locationsFailureStreak, 3);
        compare(locationsTimer().interval, 3600000, "capped at one hour");
        compare(service.lastError, "Could not parse locations list from CLI output");
        compare(service.locations.length, 11);

        delete cli.overrides.locations;
        cli.locations = cli.locations.slice(0, 3);
        service.refreshLocations();
        compare(service.locationsFailureStreak, 0);
        compare(locationsTimer().interval, 900000);
        compare(service.locations.length, 3);
    }

    function test_refresh_all_only_lists_locations_when_needed() {
        start({
            autoRefreshLocations: false
        });
        cli.clearLog();
        service.refreshAll(false);
        compare(cli.log, ["status", "config", "license"]);

        service.locations = [];
        cli.clearLog();
        service.refreshAll(false);
        compare(cli.count("locations"), 1, "empty list forces a refresh");

        cli.clearLog();
        service.refreshAll(true);
        compare(cli.count("locations"), 1);
    }

    function test_nothing_visible_pauses_metadata_and_slows_status() {
        start({}, true);
        compare(service.liveSurfaceCount, 0);
        verify(statusTimer().running, "status keeps running: it is the recovery and reconnect signal");
        compare(statusTimer().interval, 30000, "but slowly");
        verify(!metadataTimer().running, "nobody to show config or license to");
        verify(!locationsTimer().running);

        // First surface right after a read: normal cadence, nothing to catch up.
        cli.clearLog();
        service.setSurfaceLive("pill", true);
        compare(service.liveSurfaceCount, 1);
        compare(statusTimer().interval, 8000);
        verify(metadataTimer().running);
        verify(locationsTimer().running);
        compare(cli.log, [], "data is fresh: an auto-hiding bar must not spawn a read on every reveal");

        // First surface after a while: one catch-up read, without the location list.
        service.setSurfaceLive("pill", false);
        service.lastRefreshMs = Date.now() - 60000;
        service.setSurfaceLive("pill", true);
        compare(cli.log, ["status", "config", "license"]);

        // More surfaces, or the same one again, change nothing.
        cli.clearLog();
        service.setSurfaceLive("pill", true);
        service.setSurfaceLive("popout", true);
        compare(service.liveSurfaceCount, 2);
        compare(cli.log, []);

        service.setSurfaceLive("pill", false);
        service.setSurfaceLive("unknown", false);
        compare(service.liveSurfaceCount, 1);
        verify(metadataTimer().running, "still one surface on screen");

        service.setSurfaceLive("popout", false);
        compare(service.liveSurfaceCount, 0);
        verify(!metadataTimer().running);
        verify(!locationsTimer().running);
        compare(statusTimer().interval, 30000);
    }

    function test_auto_reconnect_keeps_the_status_cadence_while_idle() {
        start({
            autoReconnectOnDrop: true
        }, true);
        compare(statusTimer().interval, 8000, "a dropped tunnel must be noticed quickly");
        verify(!metadataTimer().running);

        PluginService.savePluginData(pluginId, "autoReconnectOnDrop", false);
        compare(statusTimer().interval, 30000);
    }

    function test_actions_resume_polling_according_to_visibility() {
        start({}, true);
        service.connectFastest();
        tryCompare(service, "isConnected", true);
        compare(service.pollingSuspended, false);
        verify(statusTimer().running);
        verify(!metadataTimer().running, "an action does not turn idle polling back on");

        // A surface appearing in the middle of an action waits for it.
        cli.hold.disconnect = true;
        service.disconnect();
        cli.clearLog();
        service.setSurfaceLive("pill", true);
        compare(cli.log, [], "no catch-up read while a command is running");
        verify(!metadataTimer().running, "still suspended");
        delete cli.hold.disconnect;
        Proc.complete(Proc.pending()[0], "VPN disconnected", 0);
        verify(metadataTimer().running);
        verify(locationsTimer().running);
    }

    function test_polling_timers_drive_refreshes() {
        start();
        cli.clearLog();
        fire(statusTimer());
        compare(cli.log, ["status"]);
        cli.clearLog();
        fire(metadataTimer());
        compare(cli.log, ["config", "license"]);
        cli.clearLog();
        fire(locationsTimer());
        compare(cli.log, ["locations"]);
    }

    // ------------------------------------------------------------------
    // Connect / disconnect
    // ------------------------------------------------------------------

    function test_connect_fastest_full_flow() {
        start();
        cli.clearLog();
        cli.hold.prepare = true;
        service.connectFastest();

        compare(service.commandRunning, true);
        compare(service.runningCommand, "connectFastest.prepare");
        verify(!statusTimer().running, "polling suspended during a write action");
        verify(!metadataTimer().running);
        verify(!locationsTimer().running);
        const prepare = Proc.pending()[0];
        compare(prepare.command.slice(0, 2), ["sh", "-lc"]);
        compare(prepare.command.slice(3), ["sh", "adguardvpn-cli"]);
        compare(prepare.debounceMs, 0);
        compare(prepare.timeoutMs, 15000);
        capture("prepare-tun", prepare.command[2]);

        service.disconnect();
        compare(ToastService.last().details, "Another operation is running");

        cli.hold.connect = true;
        Proc.complete(prepare, "clean", 0);
        compare(service.runningCommand, "connectFastest");
        const connect = Proc.pending()[0];
        compare(connect.command, ["adguardvpn-cli", "connect", "-f", "-y", "--no-progress"]);
        compare(connect.timeoutMs, 60000);

        delete cli.hold.connect;
        Proc.complete(connect, cli.connectTo(cli.fastestLocation()).stdout, 0);
        compare(service.commandRunning, false);
        compare(service.runningCommand, "");
        verify(statusTimer().running, "polling resumed");
        verify(metadataTimer().running);
        verify(locationsTimer().running);
        compare(service.lastCommandText, "adguardvpn-cli connect -f -y --no-progress");
        compare(service.lastCommandExitCode, 0);
        compare(service.lastCommandOutput, "Successfully connected to SAO PAULO");
        verify(service.lastCommandAtMs > 0);
        compare(ToastService.last().level, "info");
        compare(ToastService.last().details, "Fastest location selected");

        tryCompare(service, "isConnected", true);
        compare(service.connectedLocation, "SAO PAULO");
        compare(cli.count("status"), 1);
        compare(cli.count("config"), 1);
        compare(cli.count("license"), 1);
    }

    function test_connect_to_location_resolves_display_keys() {
        start({
            ipStack: "ipv6"
        });
        service.connectToLocation("  ");
        compare(ToastService.last().details, "Location is empty");
        compare(service.commandRunning, false);

        cli.clearLog();
        service.connectToLocation("Lisbon, Portugal");
        compare(cli.lastCommand("connect"), ["adguardvpn-cli", "connect", "-l", "Lisbon", "-y", "--no-progress", "-6"]);
        compare(ToastService.last().details, "Connecting to Lisbon, Portugal");
        tryCompare(service, "connectedLocation", "LISBON");
        compare(service.resolveLocationTarget("pt"), "PT");
    }

    function test_connect_flags_follow_ip_stack() {
        start({
            ipStack: "ipv4"
        });
        compare(service.buildArgs(["connect", "-f"], true), ["connect", "-f", "-y", "--no-progress", "-4"]);
        compare(service.buildArgs(["disconnect"], false), ["disconnect"]);
        compare(service.buildArgs(null, false), []);
    }

    function test_connect_failure_reports_error_and_hint() {
        start();
        service.connectToLocation("Atlantis");
        compare(service.commandRunning, false);
        compare(service.isConnected, false);
        verify(service.lastCommandExitCode === 1);
        const error = toasts("error")[0];
        verify(error.details.indexOf("no location with the specified city name") >= 0);
        verify(error.details.indexOf("Try refreshing locations and using the ISO code (e.g., BR).") >= 0, "hint appended");
        compare(service.lastError, "", "cleared by the status poll that follows");
        compare(service.actionError, error.details, "kept for the UI until the next action");
        service.connectFastest();
        compare(service.actionError, "");
        compare(service.buildLocationHelpHint("Location not found"), "Try refreshing locations and using the ISO code (e.g., BR).");
        compare(service.buildLocationHelpHint(null), "");
    }

    function test_action_timeout_and_silent_failure() {
        start();
        cli.overrides.connect = () => ({
                    stdout: "",
                    exitCode: 124
                });
        service.connectFastest();
        compare(toasts("error")[0].details, "connectFastest timed out. The CLI did not answer in time.");

        ToastService.reset();
        cli.overrides["set-mode"] = () => ({
                    stdout: "",
                    exitCode: 7
                });
        service.setMode("socks");
        compare(toasts("error")[0].details, "setMode failed (code 7)");
        compare(service.lastCommandOutput, "");
        compare(service.lastCommandExitCode, 7);
    }

    function test_preflight_failures_block_the_connect() {
        start();
        const cases = [
            {
                answer: {
                    stdout: "multi-default",
                    exitCode: 44
                },
                message: "Multiple default routes are active. Disconnect the redundant network interface before connecting in TUN mode."
            },
            {
                answer: {
                    stdout: "busy",
                    exitCode: 42
                },
                message: "AdGuard VPN runtime is still busy after cleanup. Try again in a few seconds."
            },
            {
                answer: {
                    stdout: "stale",
                    exitCode: 43
                },
                message: "Could not recover the AdGuard VPN runtime before connecting."
            },
            {
                answer: {
                    stdout: "",
                    exitCode: 124
                },
                message: "Could not recover the AdGuard VPN runtime before connecting."
            }
        ];
        for (let i = 0; i < cases.length; i++) {
            ToastService.reset();
            cli.clearLog();
            cli.prepare = cases[i].answer;
            // Hold the follow-up status read: a successful poll clears lastError.
            cli.hold.status = true;
            service.connectFastest();
            compare(cli.count("connect"), 0, "connect must not run");
            compare(service.commandRunning, false);
            compare(service.lastError, cases[i].message);
            compare(service.actionError, cases[i].message);
            compare(toasts("error")[0].details, cases[i].message);
            compare(service.lastCommandExitCode, cases[i].answer.exitCode);
            compare(service.lastCommandOutput, cases[i].answer.stdout || "prepare_failed");
            compare(cli.count("status"), 1, "status refreshed after the failure");
            verify(statusTimer().running, "polling resumed");
            delete cli.hold.status;
            Proc.complete(Proc.pending()[0], cli.statusText(), 0);
            compare(Proc.pending().length, 0);
        }
    }

    function test_preflight_script_variants() {
        start({
            bypassMultiRouteCheck: true
        });
        service.connectFastest();
        capture("prepare-bypass", cli.lastCommand("prepare")[2]);
        tryCompare(service, "isConnected", true);

        service.disconnect();
        tryCompare(service, "isConnected", false);
        service.setMode("socks");
        tryCompare(service, "currentMode", "SOCKS");
        PluginService.savePluginData(pluginId, "bypassMultiRouteCheck", false);
        service.connectFastest();
        capture("prepare-socks", cli.lastCommand("prepare")[2]);
        tryCompare(service, "connectedMode", "SOCKS");
    }

    function test_disconnect_and_toggle() {
        start();
        service.toggleConnection();
        compare(cli.count("connect"), 1);
        tryCompare(service, "isConnected", true);

        service.toggleConnection();
        compare(cli.lastCommand("disconnect"), ["adguardvpn-cli", "disconnect"]);
        compare(cli.count("prepare"), 1, "disconnect needs no preflight");
        compare(ToastService.last().details, "Disconnect requested");
        tryCompare(service, "isConnected", false);
        compare(service.statusSummary, "Disconnected");
    }

    function test_connect_strategy() {
        start({
            connectStrategy: "location",
            defaultLocation: "Madrid"
        });
        service.connectWithStrategy();
        compare(cli.lastCommand("connect").slice(1, 4), ["connect", "-l", "Madrid"]);
        tryCompare(service, "isConnected", true);

        service.disconnect();
        tryCompare(service, "isConnected", false);
        PluginService.savePluginData(pluginId, "defaultLocation", "");
        service.connectWithStrategy();
        compare(cli.lastCommand("connect").slice(1, 3), ["connect", "-f"], "no default location: fall back to fastest");
    }

    // ------------------------------------------------------------------
    // Configuration actions
    // ------------------------------------------------------------------

    function test_config_actions_normalize_and_apply() {
        start();
        service.setMode("SOCKS");
        compare(cli.lastCommand("set-mode"), ["adguardvpn-cli", "config", "set-mode", "socks"]);
        compare(ToastService.last().details, "Mode set to SOCKS");
        tryCompare(service, "currentMode", "SOCKS");

        service.setMode("bogus");
        compare(cli.lastCommand("set-mode")[3], "tun");
        tryCompare(service, "currentMode", "TUN");

        service.setProtocol("QUIC");
        compare(cli.lastCommand("set-protocol")[3], "quic");
        tryCompare(service, "currentProtocol", "quic");
        service.setProtocol("udp");
        compare(cli.lastCommand("set-protocol")[3], "auto");
        tryCompare(service, "currentProtocol", "auto");

        service.setUpdateChannel("Nightly");
        compare(cli.lastCommand("set-update-channel")[3], "nightly");
        tryCompare(service, "currentUpdateChannel", "nightly");
        service.setUpdateChannel("canary");
        compare(cli.lastCommand("set-update-channel")[3], "release");
        tryCompare(service, "currentUpdateChannel", "release");

        service.setDns("   ");
        compare(ToastService.last().details, "DNS upstream cannot be empty");
        service.setDns(" tls://dns.adguard-dns.com ");
        compare(cli.lastCommand("set-dns")[3], "tls://dns.adguard-dns.com");
        compare(ToastService.last().details, "DNS set to tls://dns.adguard-dns.com");
        tryCompare(service, "dnsUpstream", "tls://dns.adguard-dns.com");
    }

    // ------------------------------------------------------------------
    // Automation
    // ------------------------------------------------------------------

    function test_auto_connect_on_startup_runs_once() {
        start({
            autoConnectOnStartup: true
        });
        compare(service.startupAutoConnectAttempted, true);
        compare(cli.count("connect"), 1);
        tryCompare(service, "isConnected", true);

        service.disconnect();
        tryCompare(service, "isConnected", false);
        fire(statusTimer());
        fire(metadataTimer());
        compare(cli.count("connect"), 1, "only attempted once per session");
    }

    function test_auto_connect_is_skipped_when_not_applicable() {
        cli.connected = true;
        cli.location = "PARIS";
        start({
            autoConnectOnStartup: true
        });
        compare(cli.count("connect"), 0, "already connected");
        compare(service.startupAutoConnectAttempted, false);
    }

    function test_auto_connect_enabled_later_does_not_fire_mid_session() {
        start();
        PluginService.savePluginData(pluginId, "autoConnectOnStartup", true);
        fire(statusTimer());
        fire(metadataTimer());
        compare(cli.count("connect"), 0);
        compare(service.startupAutoConnectEnabled, false);
    }

    function test_auto_reconnect_backoff_and_give_up() {
        cli.connected = true;
        cli.location = "PARIS";
        start({
            autoReconnectOnDrop: true
        });
        compare(service.isConnected, true);

        // The tunnel drops and every reconnect attempt fails.
        cli.connected = false;
        cli.overrides.connect = () => ({
                    stdout: "Failed to connect",
                    exitCode: 1
                });
        fire(statusTimer());
        compare(service.reconnectPending, true);
        compare(ToastService.last().details, "Connection dropped. Reconnecting...");

        const delays = [5000, 15000, 45000];
        for (let attempt = 0; attempt < delays.length; attempt++) {
            verify(reconnectTimer().running, `attempt ${attempt + 1} scheduled`);
            compare(reconnectTimer().interval, delays[attempt]);
            fire(reconnectTimer());
            compare(service.reconnectAttempts, attempt + 1);
            compare(cli.count("connect"), attempt + 1);
        }

        verify(!reconnectTimer().running);
        compare(service.reconnectPending, false);
        compare(ToastService.last().level, "error");
        compare(ToastService.last().details, "Auto-reconnect gave up after 3 attempts");

        // No pending reconnect: a further poll must not schedule anything.
        fire(statusTimer());
        verify(!reconnectTimer().running);
    }

    function test_auto_reconnect_success_resets_state() {
        cli.connected = true;
        cli.location = "PARIS";
        start({
            autoReconnectOnDrop: true
        });
        cli.connected = false;
        fire(statusTimer());
        verify(reconnectTimer().running);

        fire(reconnectTimer());
        compare(service.reconnectAttempts, 1);
        tryCompare(service, "isConnected", true);
        compare(service.reconnectPending, false);
        compare(service.reconnectAttempts, 0);
        verify(!reconnectTimer().running);

        // Timer firing while already connected only clears the bookkeeping.
        service.reconnectPending = true;
        service.reconnectAttempts = 2;
        fire(reconnectTimer());
        compare(service.reconnectPending, false);
        compare(service.reconnectAttempts, 0);
        compare(cli.count("connect"), 1);
    }

    function test_manual_disconnect_never_triggers_reconnect() {
        cli.connected = true;
        cli.location = "PARIS";
        start({
            autoReconnectOnDrop: true
        });
        service.disconnect();
        tryCompare(service, "isConnected", false);
        verify(!reconnectTimer().running);
        compare(service.reconnectPending, false);
        compare(service.suppressReconnectOnce, false, "suppression is consumed");
        compare(toasts("info").filter(toast => toast.details === "Connection dropped. Reconnecting...").length, 0);
    }

    function test_reconnect_is_not_scheduled_when_disabled_or_busy() {
        cli.connected = true;
        cli.location = "PARIS";
        start();
        cli.connected = false;
        fire(statusTimer());
        verify(!reconnectTimer().running, "feature disabled");
        compare(service.reconnectPending, false);

        // Timer fired while a command is running does nothing.
        PluginService.savePluginData(pluginId, "autoReconnectOnDrop", true);
        service.commandRunning = true;
        fire(reconnectTimer());
        compare(cli.count("connect"), 0);
        service.commandRunning = false;
    }

    // ------------------------------------------------------------------
    // systemd lifecycle mode
    // ------------------------------------------------------------------

    function test_systemd_mode_routes_lifecycle_through_the_helper() {
        start({
            useSystemdService: true
        });
        const control = ["sudo", "-n", "/usr/local/sbin/adguardvpn-dms-control"];

        service.connectFastest();
        compare(cli.lastCommand("systemd.connect-fastest"), control.concat(["connect-fastest"]));
        compare(cli.count("prepare"), 0, "the helper owns the runtime: no preflight");
        tryCompare(service, "isConnected", true);

        service.disconnect();
        compare(cli.lastCommand("systemd.disconnect"), control.concat(["disconnect"]));
        tryCompare(service, "isConnected", false);

        service.connectToLocation("Tokyo, Japan");
        compare(cli.lastCommand("systemd.connect-location"), control.concat(["connect-location", "Tokyo"]));
        compare(service.lastCommandText, "adguardvpn-cli connect -l Tokyo -y --no-progress");
        tryCompare(service, "connectedLocation", "TOKYO");

        service.setProtocol("http2");
        compare(cli.lastCommand("set-protocol")[0], "adguardvpn-cli", "config still goes to the CLI");

        compare(service.serviceLifecycleCommand("setMode", []), null);
        compare(service.serviceLifecycleCommand("connectLocation", ["connect"]), control.concat(["connect-location", ""]));
        compare(service.isServiceLifecycleOperation("disconnect"), true);
        compare(service.isServiceLifecycleOperation("setDns"), false);
    }

    function test_lifecycle_command_is_null_without_systemd_mode() {
        start();
        compare(service.serviceLifecycleCommand("disconnect", []), null);
    }

    // ------------------------------------------------------------------
    // Favorites and location helpers
    // ------------------------------------------------------------------

    function test_favorites_toggle_and_persist() {
        start();
        const saoPaulo = service.locations[0];
        compare(service.locationTarget(saoPaulo), "Sao Paulo, Brazil");
        compare(service.locationTarget({
            country: "Brazil"
        }), "Brazil");
        compare(service.locationTarget({
            iso: "br"
        }), "BR");
        compare(service.locationTarget(null), "");
        compare(service.normalizeLocationTarget("  New   York "), "New York");

        compare(service.isFavoriteLocation(saoPaulo), false);
        compare(service.isFavoriteLocation({}), false);

        service.toggleFavoriteLocation(saoPaulo);
        compare(service.favoriteLocationTargets, ["Sao Paulo, Brazil"]);
        compare(PluginService.loadPluginData(pluginId, "favoriteLocationTargets"), ["Sao Paulo, Brazil"]);
        compare(service.isFavoriteLocation(saoPaulo), true);

        service.toggleFavoriteLocation(saoPaulo);
        compare(service.favoriteLocationTargets, []);

        service.toggleFavoriteLocation({});
        compare(service.favoriteLocationTargets, [], "nothing to favorite");
    }

    function test_legacy_iso_favorites_match_and_toggle_by_iso() {
        start({
            favoriteLocationTargets: ["PT"]
        });
        const lisbon = service.locations[5];
        compare(lisbon.iso, "PT");
        compare(service.isFavoriteLocation(lisbon), true);
        service.toggleFavoriteLocation(lisbon);
        compare(service.favoriteLocationTargets, [], "ISO favorite removed through the row");
    }

    // ------------------------------------------------------------------
    // Tunnel log and clipboard
    // ------------------------------------------------------------------

    function test_open_tunnel_log_outcomes() {
        start();
        cli.hold.tunnelLog = true;
        service.openTunnelLog();
        compare(service.tunnelLogOpening, true);
        const call = Proc.pending()[0];
        compare(call.command.slice(0, 2), ["sh", "-lc"]);
        compare(call.timeoutMs, 15000);
        capture("tunnel-log", call.command[2]);

        service.openTunnelLog();
        compare(cli.count("tunnelLog"), 1, "re-entrancy guard");
        compare(ToastService.last().details, "Opening tunnel log...");

        Proc.complete(call, "", 0);
        compare(service.tunnelLogOpening, false);
        compare(ToastService.last().details, "Tunnel log opened");
        delete cli.hold.tunnelLog;

        cli.tunnelLog = {
            stdout: "",
            exitCode: 44
        };
        service.openTunnelLog();
        compare(service.lastError, "Tunnel log file not found: $HOME/.local/share/adguardvpn-cli/tunnel.log");
        compare(ToastService.last().level, "error");

        cli.tunnelLog = {
            stdout: "/home/u/.local/share/adguardvpn-cli/tunnel.log\ntail -n 200 -f '/home/u/.local/share/adguardvpn-cli/tunnel.log'\nDBG:display= wayland=wayland-1 xdg=wayland",
            exitCode: 45
        };
        service.openTunnelLog();
        compare(service.lastError, "Could not open a terminal/editor automatically. Log: /home/u/.local/share/adguardvpn-cli/tunnel.log");
        compare(service.lastErrorDebug, "DBG:display= wayland=wayland-1 xdg=wayland");
        compare(ToastService.last().level, "info");
        compare(ToastService.last().details, "Run in terminal: tail -n 200 -f '/home/u/.local/share/adguardvpn-cli/tunnel.log'");

        // A terminal that failed to open leaves its own diagnostic line first.
        cli.tunnelLog = {
            stdout: "DBG:kitty_failed display= wayland= listen=\n/home/u/tunnel.log\ntail -n 200 -f '/home/u/tunnel.log'\nDBG:display= wayland= xdg=tty",
            exitCode: 45
        };
        service.openTunnelLog();
        compare(service.lastError, "Could not open a terminal/editor automatically. Log: /home/u/tunnel.log");
        compare(ToastService.last().details, "Run in terminal: tail -n 200 -f '/home/u/tunnel.log'");
        compare(service.lastErrorDebug, "DBG:kitty_failed display= wayland= listen= | DBG:display= wayland= xdg=tty");

        cli.tunnelLog = {
            stdout: "",
            exitCode: 45
        };
        service.openTunnelLog();
        compare(ToastService.last().details, "Run in terminal: tail -n 200 -f '$HOME/.local/share/adguardvpn-cli/tunnel.log'");
        compare(service.lastErrorDebug, "");

        cli.tunnelLog = {
            stdout: "",
            exitCode: 1
        };
        service.openTunnelLog();
        compare(service.lastError, "Failed to open tunnel log");
        compare(ToastService.last().level, "error");
    }

    function test_copy_to_clipboard() {
        start();
        service.copyToClipboard("");
        compare(cli.count("copy"), 0);

        service.copyToClipboard("adguardvpn-cli login");
        compare(cli.clipboard, "adguardvpn-cli login");
        compare(cli.lastCommand("copy"), ["dms", "cl", "copy", "adguardvpn-cli login"], "the shell's clipboard command, no wl-copy/xclip");
        compare(ToastService.last().details, "Copied: adguardvpn-cli login");

        cli.clipboardExitCode = 1;
        service.copyToClipboard("x");
        compare(ToastService.last().level, "error");
        compare(ToastService.last().details, "Could not copy to clipboard");
    }

    // ------------------------------------------------------------------
    // Language switch
    // ------------------------------------------------------------------

    function test_language_switch_refreshes_state_strings() {
        start();
        compare(service.statusSummary, "Disconnected");
        cli.clearLog();
        PluginService.savePluginData(pluginId, "languageOverride", "pt_BR");
        compare(AdGuardVpnI18n.normalizedLocale, "pt_BR");
        verify(cli.count("status") >= 1, "status re-read to re-render the summary");
        compare(service.statusSummary, AdGuardVpnI18n.tr("status.disconnected", "Disconnected"));
        verify(service.statusSummary !== "Disconnected");
    }

    function test_language_switch_without_cli_translates_in_place() {
        cli.installed = false;
        start();
        cli.clearLog();
        PluginService.savePluginData(pluginId, "languageOverride", "pt_BR");
        compare(cli.count("status"), 0);
        compare(service.statusSummary, AdGuardVpnI18n.tr("status.cli_unavailable", "adguardvpn-cli unavailable"));
        verify(service.statusSummary !== "adguardvpn-cli unavailable");
    }
}
