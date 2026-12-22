import QtQuick
import QtTest
import qs.Common
import qs.Services
import "../.."
import "FakeCli.js" as FakeCli

// EN: End-to-end tests for the bar widget.  The real Widget, the real Service
//     singleton, the real I18n and the real parsers run together; only the DMS
//     host types and the CLI process are replaced.  Every interaction goes
//     through the UI (mouse, keyboard, accessibility action) and is checked on
//     both sides: the command the CLI received and what the UI shows after.
// PT-BR: Testes de ponta a ponta do widget da barra. O Widget real, o singleton
//     real do Service, o I18n real e os parsers reais rodam juntos; só os tipos
//     do host DMS e o processo do CLI são substituídos. Toda interação passa
//     pela UI (mouse, teclado, ação de acessibilidade) e é verificada dos dois
//     lados: o comando que o CLI recebeu e o que a UI mostra depois.
// TestCase itself is an invisible item, so the widget lives in a visible host.
Item {
    id: host
    width: 640
    height: 900

    TestCase {
        id: testCase
        name: "Widget"
        when: windowShown

        readonly property string pluginId: "adguardVPplugin"
        property var cli: null
        property var widget: null

        Component {
            id: widgetComponent
            AdGuardVpnWidget {
                showHorizontalPill: true
                showVerticalPill: true
                showPopout: true
            }
        }

        // ------------------------------------------------------------------
        // Harness
        // ------------------------------------------------------------------

        function initTestCase() {
            Proc.reset();
            PluginService.reset();
            cli = FakeCli.create();
            Proc.responder = cli.respond;
            // First access creates the Service singleton; stop its real-time
            // polling so only the tests decide when the CLI is called.
            for (let i = 0; i < 3; i++) {
                AdGuardVpnService.resources[i].stop();
            }
        }

        function cleanupTestCase() {
            PluginService.reset();
            PluginService.pluginDataChanged(pluginId);
        }

        function init() {
            Proc.reset();
            ToastService.reset();
            PluginService.reset();
            cli = FakeCli.create();
            Proc.responder = cli.respond;
            widget = null;
        }

        // Brings the shared Service singleton back to a known state and opens the
        // widget, like a fresh shell session would.
        function open(settings, prepareCli) {
            if (prepareCli) {
                prepareCli(cli);
            }
            PluginService.seed(pluginId, Object.assign({
                languageOverride: "en_US"
            }, settings || {}));
            PluginService.pluginDataChanged(pluginId);

            const service = AdGuardVpnService;
            service.commandRunning = false;
            service.runningCommand = "";
            service.tunnelLogOpening = false;
            service.licenseRefreshInFlight = false;
            service.suppressReconnectOnce = false;
            service.reconnectPending = false;
            service.lastErrorDebug = "";
            service.lastCommandText = "";
            service.lastCommandOutput = "";
            service.lastCommandExitCode = -1;
            service.accountEmail = "";
            service.accountTier = "";
            service.maxDevices = 0;
            service.subscriptionRenewDate = "";
            service.loginRequired = false;
            service.locations = [];
            service.locationsFailureStreak = 0;
            service.checkCliAvailability();
            compare(service.liveSurfaceCount, 0, "surfaces of the previous test were released");

            widget = createTemporaryObject(widgetComponent, host);
            verify(widget !== null, "widget created");
            verify(widget.popoutItem !== null, "popout instantiated");
            cli.clearLog();
            ToastService.reset();
            return widget;
        }

        function collect(item, predicate, found) {
            if (!item) {
                return found;
            }
            if (predicate(item)) {
                found.push(item);
            }
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                collect(kids[i], predicate, found);
            }
            return found;
        }

        function all(predicate, scope) {
            return collect(scope || widget, predicate, []);
        }

        function flick() {
            return all(item => item.contentY !== undefined && item.flick !== undefined)[0];
        }

        function buttons(icon) {
            return all(item => item.iconName === icon && item.actionEnabled !== undefined && item.visible);
        }

        function button(icon) {
            const found = buttons(icon);
            compare(found.length, 1, `one visible "${icon}" button`);
            return found[0];
        }

        function buttonByLabel(label) {
            const found = all(item => item.label === label && item.actionEnabled !== undefined && item.visible);
            compare(found.length, 1, `one visible "${label}" button`);
            return found[0];
        }

        function field(leftIcon) {
            const found = all(item => item.placeholderText !== undefined && item.leftIconName === leftIcon);
            compare(found.length, 1, `one "${leftIcon}" field`);
            return found[0];
        }

        function cards() {
            return all(item => item.connectionTarget !== undefined);
        }

        function star(card) {
            return collect(card, item => item.name === "star" || item.name === "star_border", [])[0].parent;
        }

        function chips() {
            return all(item => item.toneColor !== undefined && item.visible).map(item => item.text);
        }

        function tile(label) {
            const found = all(item => item.accentColor !== undefined && item.label === label);
            compare(found.length, 1, `one "${label}" tile`);
            return found[0].value;
        }

        function visibleTexts() {
            return all(item => item.text !== undefined && item.wrapMode !== undefined && item.visible).map(item => item.text);
        }

        function shows(text) {
            return visibleTexts().indexOf(text) >= 0;
        }

        // Positioners and layouts place their children on polish, so geometry
        // is only meaningful once the pending polish has run.
        function settleLayout() {
            const view = host.Window.window;
            if (isPolishScheduled(view)) {
                verify(waitForPolish(view, 2000), "layout settled");
            }
        }

        function scrollTo(item) {
            settleLayout();
            const view = flick();
            const y = item.mapToItem(view.contentItem, 0, 0).y;
            const maxY = Math.max(0, view.contentHeight - view.height);
            view.contentY = Math.max(0, Math.min(maxY, y - 16));
            settleLayout();
        }

        function click(item) {
            scrollTo(item);
            mouseClick(item, item.width / 2, item.height / 2);
        }

        function giveFocus(item) {
            scrollTo(item);
            item.forceActiveFocus();
            tryCompare(item, "activeFocus", true);
        }

        function pressKeys(item) {
            giveFocus(item);
            keyClick(Qt.Key_Return);
            keyClick(Qt.Key_Enter);
            keyClick(Qt.Key_Space);
        }

        function settle() {
            tryCompare(AdGuardVpnService, "commandRunning", false);
            wait(0);
        }

        // ------------------------------------------------------------------
        // Bar pill
        // ------------------------------------------------------------------

        function test_bar_pill_follows_the_connection_state() {
            open();
            const icon = widget.horizontalPillItem.children[0];
            const label = widget.horizontalPillItem.children[1];
            const verticalIcon = widget.verticalPillItem.children[0];

            compare(icon.name, "shield");
            compare(icon.color, Theme.widgetIconColor, "idle icon uses the bar's widget colour");
            compare(icon.size, widget.iconSize);
            compare(label.text, "Off");
            compare(label.visible, true);
            compare(label.color, Theme.widgetTextColor);
            compare(label.font.pixelSize, widget.textSize, "text follows the bar's font scale");
            compare(label.lineCount, 1);
            compare(verticalIcon.name, "shield");

            cli.connected = true;
            cli.location = "SAO PAULO";
            AdGuardVpnService.refreshStatus();
            compare(icon.name, "shield_lock");
            compare(icon.color, Theme.primary);
            compare(label.text, "Sao Paulo");
            compare(verticalIcon.name, "shield_lock");
            compare(widget.popoutItem.detailsText, "Connected (Sao Paulo)", "same location format as the rest of the UI");
            compare(widget.heroSupportingText, "Traffic is protected. Switch regions or tune the transport at any time.");
            compare(widget.heroAccent, Theme.primary);

            cli.overrides.status = () => ({
                        stdout: "VPN active, but status unavailable",
                        exitCode: 10
                    });
            AdGuardVpnService.refreshStatus();
            compare(label.text, "Connected");
            compare(widget.heroTitle, "Connected to Location Unknown");
            compare(widget.popoutItem.detailsText, "Connected (status details unavailable)");

            PluginService.savePluginData(pluginId, "showLocationInBar", false);
            compare(widget.showLocationInBar, false);
            compare(label.visible, false);
        }

        function test_bar_pill_shows_missing_cli_and_running_command() {
            open({}, fake => fake.installed = false);
            const icon = widget.horizontalPillItem.children[0];
            const label = widget.horizontalPillItem.children[1];
            compare(icon.name, "warning");
            compare(icon.color, Theme.warning);
            compare(label.text, "CLI");
            compare(widget.heroAccent, Theme.warning);
            compare(widget.heroTitle, "adguardvpn-cli unavailable");
            compare(widget.heroSupportingText, "sh: adguardvpn-cli: command not found");
            compare(widget.popoutItem.detailsText, "adguardvpn-cli not available");
            compare(chips().filter(text => /^(Plan|Mode|Protocol|Update channel)/.test(text)), [], "no default config values shown as if they were real");
            AdGuardVpnService.lastError = "";
            compare(widget.heroSupportingText, "Check the CLI path and session state in settings.");

            cli.installed = true;
            AdGuardVpnService.checkCliAvailability();
            compare(icon.name, "shield");
            compare(widget.heroAccent, Theme.surfaceText);
            compare(widget.heroTitle, "Disconnected");
            compare(widget.heroSupportingText, "Ready to secure traffic, switch regions, and tune transport behavior.");
            compare(widget.popoutItem.headerText, "AdGuard VPN");
            compare(widget.popoutItem.detailsText, "Disconnected");

            cli.hold.prepare = true;
            click(button("speed"));
            compare(icon.name, "sync");
            compare(label.text, "...");
            compare(widget.heroSupportingText, "Running: Fastest");
            compare(widget.commandsAvailable, false);
            delete cli.hold.prepare;
            Proc.complete(Proc.pending()[0], "clean", 0);
            settle();
            compare(icon.name, "shield_lock");
        }

        // ------------------------------------------------------------------
        // Hero card
        // ------------------------------------------------------------------

        function test_hero_summarizes_account_config_and_session() {
            open();
            compare(chips().filter(text => text.indexOf("Plan:") === 0), ["Plan: PREMIUM  •  Devices: 10"]);
            verify(chips().indexOf("Renewal: 2027-08-17") >= 0);
            verify(chips().indexOf("Mode: TUN") >= 0);
            verify(chips().indexOf("Protocol: Default (auto)") >= 0);
            verify(chips().indexOf("Update channel: release") >= 0);
            compare(chips().filter(text => text.indexOf("Interface:") === 0), [], "no interface chip while disconnected");
            compare(chips().filter(text => text.indexOf("SOCKS:") === 0), []);

            compare(tile("Account"), "user@example.com");
            verify(tile("Last sync") !== "never");
            compare(tile("Last command"), "None");
            compare(tile("Default location"), "Not set");
            verify(!shows("Command output"));

            click(buttonByLabel("SOCKS"));
            settle();
            compare(tile("Last command"), "adguardvpn-cli config set-mode socks (0)");
            verify(shows("Command output"));
            verify(shows("Successfully set mode to SOCKS"));
            verify(chips().indexOf("Mode: SOCKS") >= 0);
            verify(chips().indexOf("SOCKS: 127.0.0.1:1080") >= 0);

            click(button("link"));
            settle();
            verify(chips().indexOf("Interface: tun0") >= 0);
        }

        function test_hero_without_account_data() {
            open({}, fake => {
                fake.overrides.license = () => ({
                            stdout: "",
                            exitCode: 1
                        });
            });
            compare(chips().filter(text => text.indexOf("Plan:") === 0), ["Plan: unknown  •  Devices: -"]);
            compare(chips().filter(text => text.indexOf("Renewal:") === 0), []);
            compare(tile("Account"), "not logged");
        }

        function test_login_banner_offers_the_login_command() {
            open({
                adguardBinary: "adguardvpn-cli"
            }, fake => fake.loggedIn = false);
            compare(AdGuardVpnService.loginRequired, true);
            verify(shows("Not logged in"));
            verify(shows("adguardvpn-cli login"));

            click(button("content_copy"));
            compare(cli.clipboard, "adguardvpn-cli login");
            compare(ToastService.last().details, "Copied: adguardvpn-cli login");

            cli.loggedIn = true;
            click(buttonByLabel("Refresh"));
            compare(AdGuardVpnService.loginRequired, false);
            verify(!shows("Not logged in"));
        }

        function test_long_login_command_stays_on_one_line_inside_its_box() {
            const longPath = "/opt/some/very/long/installation/prefix/for/adguard/vpn/releases/current/bin/adguardvpn-cli";
            open({
                adguardBinary: longPath
            }, fake => {
                fake.binary = longPath;
                fake.loggedIn = false;
            });
            settleLayout();
            const command = all(item => item.text === `${longPath} login`)[0];
            compare(command.lineCount, 1);
            compare(command.truncated, true);
            compare(command.elide, Text.ElideMiddle);
            compare(command.width, command.parent.width - 2 * Theme.spacingM, "bounded by its box");
            compare(command.height <= command.parent.height, true);

            click(button("content_copy"));
            compare(cli.clipboard, `${longPath} login`, "the full command is copied");
        }

        function test_dns_leak_warning_is_shown_only_when_flagged() {
            open();
            verify(!shows("DNS may bypass the tunnel"));
            cli.connected = true;
            cli.location = "MIAMI";
            cli.dnsWarning = true;
            AdGuardVpnService.refreshStatus();
            verify(shows("DNS may bypass the tunnel"));
            verify(shows("System DNS could not be configured. Queries may leak outside the VPN tunnel."));
            cli.dnsWarning = false;
            AdGuardVpnService.refreshStatus();
            verify(!shows("DNS may bypass the tunnel"));
        }

        function test_connect_and_disconnect_from_the_main_button() {
            open();
            const main = button("link");
            compare(main.label, "Connect");
            compare(main.active, false);
            verify(main.implicitHeight >= Theme.buttonHeightM, "room for the label and its description");

            click(main);
            settle();
            compare(cli.lastCommand("connect"), ["adguardvpn-cli", "connect", "-f", "-y", "--no-progress"]);
            compare(AdGuardVpnService.isConnected, true);
            compare(main.iconName, "link_off");
            compare(main.label, "Disconnect");
            compare(main.active, true);
            tryCompare(main, "color", Theme.primaryContainer);
            compare(widget.heroTitle, "Connected to Sao Paulo");

            click(main);
            settle();
            compare(cli.count("disconnect"), 1);
            compare(AdGuardVpnService.isConnected, false);
            compare(main.label, "Connect");
        }

        function test_quick_actions() {
            open();
            click(button("speed"));
            settle();
            compare(cli.count("connect"), 1);
            compare(AdGuardVpnService.connectedLocation, "SAO PAULO");

            cli.clearLog();
            click(buttonByLabel("Refresh"));
            compare(cli.log, ["status", "config", "license", "locations"]);

            click(button("article"));
            compare(cli.count("tunnelLog"), 1);
            compare(ToastService.toasts.map(toast => toast.details).slice(-2), ["Opening tunnel log...", "Tunnel log opened"]);
        }

        function test_action_error_is_surfaced_in_the_hero() {
            open();
            cli.overrides.connect = () => ({
                        stdout: "Failed to connect: handshake error",
                        exitCode: 1
                    });
            click(button("speed"));
            settle();
            compare(ToastService.last().level, "error");
            compare(AdGuardVpnService.lastError, "", "the follow-up status poll succeeded");
            compare(widget.heroSupportingText, "Failed to connect: handshake error", "the action error outlives that poll");
            const supporting = all(item => item.text === widget.heroSupportingText && item.wrapMode !== undefined)[0];
            compare(supporting.color, Theme.warning);
            const output = all(item => item.text === "Failed to connect: handshake error" && item.maximumLineCount === 4)[0];
            compare(output.color, Theme.warning, "failed command output is highlighted");

            // The next action replaces it: while running, then on success.
            delete cli.overrides.connect;
            cli.hold.connect = true;
            click(button("speed"));
            compare(widget.heroSupportingText, "Running: Fastest");
            delete cli.hold.connect;
            Proc.complete(Proc.pending()[0], cli.connectTo(cli.fastestLocation()).stdout, 0);
            settle();
            compare(widget.heroError, "");
            compare(all(item => item.text === "Successfully connected to SAO PAULO" && item.maximumLineCount === 4)[0].color, Theme.surfaceText);
        }

        function test_pill_icon_spins_only_while_visible_and_stops_upright() {
            open();
            const icon = widget.horizontalPillItem.children[0];
            compare(icon.spinning, false);

            cli.hold.prepare = true;
            click(button("speed"));
            compare(icon.spinning, true);
            widget.surfaceLive = false;
            compare(icon.spinning, false, "no animation work for a hidden surface");
            widget.surfaceLive = true;
            compare(icon.spinning, true);

            icon.rotation = 137;
            delete cli.hold.prepare;
            Proc.complete(Proc.pending()[0], "clean", 0);
            settle();
            compare(icon.spinning, false);
            compare(icon.rotation, 0, "the icon is not left tilted");
        }

        function test_widget_reports_its_surfaces_to_the_service() {
            open();
            compare(AdGuardVpnService.liveSurfaceCount, 2, "the pill and the open popout");

            // The host reports the pill as not live; the popout is still open.
            widget.surfaceLive = false;
            compare(AdGuardVpnService.liveSurfaceCount, 1, "pill hidden, popout still open");
            widget.showPopout = false;
            tryCompare(AdGuardVpnService, "liveSurfaceCount", 0);

            cli.clearLog();
            AdGuardVpnService.lastRefreshMs = Date.now() - 60000;
            widget.surfaceLive = true;
            compare(AdGuardVpnService.liveSurfaceCount, 1);
            compare(cli.log, ["status", "config", "license"], "back on screen after a while: one catch-up read");
        }

        function test_sizes_come_from_theme_tokens() {
            open();
            settleLayout();
            const command = all(item => item.text === "adguardvpn-cli login")[0];
            compare(command.font.family, Theme.monoFontFamily);
            const chip = all(item => item.toneColor !== undefined && item.visible)[0];
            compare(chip.height, Theme.buttonHeightXXS);
            compare(chip.radius, Theme.fullRadius(chip.width, chip.height));
            const card = cards()[0];
            const favoriteButton = star(card);
            compare(favoriteButton.width, Theme.buttonHeightXS);
            compare(favoriteButton.radius, Theme.fullRadius(favoriteButton.width, favoriteButton.height));
            compare(button("check").width, widget.sideButtonWidth);
        }

        function test_right_click_and_control_center_tile_toggle_the_connection() {
            open();
            compare(widget.ccWidgetPrimaryText, "AdGuard VPN");
            compare(widget.ccWidgetSecondaryText, "Disconnected");
            compare(widget.ccWidgetIcon, "shield");
            compare(widget.ccWidgetIsActive, false);

            widget.pillRightClickAction();
            settle();
            compare(cli.count("connect"), 1);
            compare(widget.ccWidgetIsActive, true);
            compare(widget.ccWidgetIcon, "shield_lock");
            compare(widget.ccWidgetSecondaryText, "Connected (Sao Paulo)");

            widget.ccWidgetToggled();
            settle();
            compare(cli.count("disconnect"), 1);
            compare(widget.ccWidgetIsActive, false);

            widget.ccWidgetToggled();
            settle();
            widget.pillRightClickAction();
            settle();
            compare(cli.count("connect"), 2);
            compare(cli.count("disconnect"), 2);
        }

        function test_running_command_has_a_readable_label() {
            open();
            compare(widget.commandLabel("connectFastest.prepare"), "Fastest");
            compare(widget.commandLabel("connectLocation"), "Connect");
            compare(widget.commandLabel("disconnect"), "Disconnect");
            compare(widget.commandLabel("setMode"), "Mode");
            compare(widget.commandLabel("setProtocol"), "Protocol");
            compare(widget.commandLabel("setUpdateChannel"), "Update channel");
            compare(widget.commandLabel("setDns"), "DNS upstream");
            compare(widget.commandLabel("somethingNew"), "somethingNew");
            compare(widget.commandLabel(null), "");
        }

        function test_configuration_buttons_have_room_for_their_labels() {
            open();
            settleLayout();
            for (const label of ["TUN", "SOCKS", "Auto", "HTTP2", "QUIC", "Release", "Beta", "Nightly"]) {
                const item = buttonByLabel(label);
                verify(item.width >= 104, `${label} is wide enough (${item.width})`);
                compare(item.showLeadingIcon, true, `${label} shows its icon`);
            }
        }

        // ------------------------------------------------------------------
        // Locations
        // ------------------------------------------------------------------

        function test_locations_list_pages_and_filters() {
            open();
            compare(cards().length, 8);
            verify(chips().indexOf("11/11") >= 0);
            verify(visibleTexts().filter(text => text.indexOf("Showing 8/11 • Last update: ") === 0).length === 1);
            compare(cards()[0].locationItem.city, "Sao Paulo");

            const more = button("expand_more");
            compare(more.label, "Show more (3 hidden)");
            click(more);
            compare(cards().length, 11);
            compare(buttons("expand_more").length, 0);

            const search = field("search");
            search.text = "bra";
            compare(widget.locationsSearchText, "bra");
            compare(cards().length, 1);
            compare(cards()[0].locationItem.iso, "BR");
            verify(chips().indexOf("1/11") >= 0);

            search.text = "JP";
            compare(cards().map(card => card.locationItem.city), ["Tokyo"]);
            search.text = "united states";
            compare(cards().length, 2);
            search.text = "lisbon, portugal (pt)";
            compare(cards().map(card => card.locationItem.city), ["Lisbon"]);

            search.text = "zzz";
            compare(cards().length, 0);
            verify(shows("No locations match this search"));
            verify(chips().indexOf("0/11") >= 0);

            search.text = "";
            compare(cards().length, 8, "clearing the search also resets the page size");
            verify(!shows("No locations match this search"));
        }

        function test_location_card_shows_ping_tone() {
            open();
            click(button("expand_more"));
            const pingLabels = cards().map(card => collect(card, item => item.text !== undefined && /ms$|^-$/.test(item.text), [])[0]);
            compare(pingLabels.map(label => label.text), ["20ms", "62ms", "74ms", "118ms", "132ms", "149ms", "171ms", "188ms", "203ms", "301ms", "-"]);
            compare(pingLabels[0].color, Theme.success);
            compare(pingLabels[3].color, Theme.warning);
            compare(pingLabels[6].color, Theme.error);
            compare(pingLabels[10].color, Theme.surfaceVariantText);
        }

        function test_location_card_connects_by_mouse_keyboard_and_accessibility() {
            open();
            const santiago = cards()[2];
            compare(santiago.connectionTarget, "Santiago, Chile");

            click(santiago);
            settle();
            compare(cli.lastCommand("connect").slice(1, 4), ["connect", "-l", "Santiago"]);
            compare(AdGuardVpnService.connectedLocation, "SANTIAGO");

            const miami = cards()[3];
            giveFocus(miami);
            tryCompare(miami.border, "color", Theme.primary);
            keyClick(Qt.Key_Return);
            settle();
            compare(AdGuardVpnService.connectedLocation, "MIAMI");
            keyClick(Qt.Key_Enter);
            settle();
            keyClick(Qt.Key_Space);
            settle();
            compare(cli.count("connect"), 4);

            cards()[1].Accessible.pressAction();
            settle();
            compare(AdGuardVpnService.connectedLocation, "BUENOS AIRES");
            compare(cards()[1].Accessible.name, "Buenos Aires, Argentina (AR)");
        }

        function test_favorites_sort_first_and_persist() {
            open();
            field("search").text = "tokyo";
            const tokyo = cards()[0];
            compare(tokyo.favorite, false);
            compare(star(tokyo).Accessible.name, "Favorite");

            click(star(tokyo));
            compare(cli.count("connect"), 0, "the star does not connect");
            compare(AdGuardVpnService.favoriteLocationTargets, ["Tokyo, Japan"]);
            compare(PluginService.loadPluginData(pluginId, "favoriteLocationTargets"), ["Tokyo, Japan"]);

            field("search").text = "";
            const first = cards()[0];
            compare(first.locationItem.city, "Tokyo", "favorites are listed first");
            compare(first.favorite, true);
            compare(star(first).Accessible.name, "Unfavorite");
            compare(collect(first, item => item.name === "star", []).length, 1);

            // Keyboard and accessibility toggle the same favorite.
            const favoriteButton = star(first);
            giveFocus(favoriteButton);
            tryCompare(favoriteButton.border, "color", Theme.primary);
            keyClick(Qt.Key_Return);
            compare(AdGuardVpnService.favoriteLocationTargets, []);
            giveFocus(star(cards()[0]));
            keyClick(Qt.Key_Enter);
            compare(AdGuardVpnService.favoriteLocationTargets, ["Sao Paulo, Brazil"]);
            giveFocus(star(cards()[0]));
            keyClick(Qt.Key_Space);
            compare(AdGuardVpnService.favoriteLocationTargets, []);
            star(cards()[0]).Accessible.pressAction();
            compare(AdGuardVpnService.favoriteLocationTargets, ["Sao Paulo, Brazil"]);
            compare(cli.count("connect"), 0);
        }

        function test_stored_favorites_are_applied_on_open() {
            open({
                favoriteLocationTargets: ["Frankfurt, Germany", "JP"]
            });
            compare(cards().slice(0, 2).map(card => card.locationItem.city), ["Frankfurt", "Tokyo"]);
            compare(cards()[2].locationItem.city, "Sao Paulo");
        }

        function test_empty_locations_state_offers_a_refresh() {
            open({}, fake => fake.locations = []);
            compare(AdGuardVpnService.locations.length, 0);
            compare(cards().length, 0);
            const empty = all(item => item.actionLabel !== undefined)[0];
            compare(empty.visible, true);
            verify(shows("No ranked locations yet"));
            verify(chips().indexOf("0/0") >= 0);

            cli.locations = FakeCli.defaultLocations();
            const refresh = collect(empty, item => item.iconName === "refresh", [])[0];
            click(refresh);
            compare(AdGuardVpnService.locations.length, 11);
            compare(empty.visible, false);
            compare(cards().length, 8);
        }

        function test_direct_destination_connects_and_saves_a_default() {
            open();
            const destination = field("near_me");
            const connect = button("near_me");
            const save = button("save");
            compare(destination.text, "");
            compare(connect.actionEnabled, false);
            compare(save.actionEnabled, false);
            tryCompare(connect, "color", Theme.surfaceContainer);

            click(connect);
            destination.accepted();
            compare(cli.count("connect"), 0, "nothing to connect to yet");

            destination.text = "  Tokyo ";
            compare(connect.actionEnabled, true);
            click(connect);
            settle();
            compare(cli.lastCommand("connect").slice(1, 4), ["connect", "-l", "Tokyo"]);

            destination.text = "PT";
            destination.accepted();
            settle();
            compare(cli.lastCommand("connect").slice(1, 4), ["connect", "-l", "PT"]);
            compare(AdGuardVpnService.connectedLocation, "LISBON");

            destination.text = " Madrid ";
            click(save);
            compare(PluginService.loadPluginData(pluginId, "defaultLocation"), "Madrid");
            compare(ToastService.last().details, "Default location saved: Madrid");
            compare(widget.savedDefaultLocation, "Madrid");
            compare(tile("Default location"), "Madrid");
            verify(shows("Saved default: Madrid"));
            compare(destination.text, "Madrid", "field re-synced with the saved value");
        }

        function test_direct_destination_follows_the_saved_default_unless_focused() {
            open({
                defaultLocation: "Paris"
            });
            const destination = field("near_me");
            compare(destination.text, "Paris");

            destination.focusOverride = false;
            PluginService.savePluginData(pluginId, "defaultLocation", "Berlin");
            compare(destination.text, "Berlin");

            destination.focusOverride = true;
            destination.text = "typing…";
            PluginService.savePluginData(pluginId, "defaultLocation", "Rome");
            compare(destination.text, "typing…", "never overwrite what the user is typing");
        }

        // ------------------------------------------------------------------
        // Configuration
        // ------------------------------------------------------------------

        function test_mode_protocol_and_channel_buttons() {
            open();
            compare(buttonByLabel("TUN").active, true);
            compare(buttonByLabel("SOCKS").active, false);
            click(buttonByLabel("SOCKS"));
            settle();
            compare(cli.lastCommand("set-mode")[3], "socks");
            compare(buttonByLabel("SOCKS").active, true);
            compare(buttonByLabel("TUN").active, false);
            click(buttonByLabel("TUN"));
            settle();
            compare(buttonByLabel("TUN").active, true);

            compare(buttonByLabel("Auto").active, true);
            click(buttonByLabel("HTTP2"));
            settle();
            compare(cli.lastCommand("set-protocol")[3], "http2");
            compare(buttonByLabel("HTTP2").active, true);
            click(buttonByLabel("QUIC"));
            settle();
            compare(buttonByLabel("QUIC").active, true);
            click(buttonByLabel("Auto"));
            settle();
            compare(cli.lastCommand("set-protocol")[3], "auto");
            compare(buttonByLabel("Auto").active, true);

            compare(buttonByLabel("Release").active, true);
            click(buttonByLabel("Beta"));
            settle();
            compare(cli.lastCommand("set-update-channel")[3], "beta");
            compare(buttonByLabel("Beta").active, true);
            click(buttonByLabel("Nightly"));
            settle();
            compare(buttonByLabel("Nightly").active, true);
            click(buttonByLabel("Release"));
            settle();
            compare(buttonByLabel("Release").active, true);
            compare(cli.count("set-update-channel"), 3);
        }

        function test_dns_field_applies_and_tracks_the_cli_value() {
            open();
            const dns = field("");
            const apply = button("check");
            compare(dns.text, "1.1.1.1");
            compare(apply.actionEnabled, true);

            dns.text = "   ";
            compare(apply.actionEnabled, false);
            dns.accepted();
            compare(cli.count("set-dns"), 0);

            dns.text = " 9.9.9.9 ";
            click(apply);
            settle();
            compare(cli.lastCommand("set-dns")[3], "9.9.9.9");
            compare(AdGuardVpnService.dnsUpstream, "9.9.9.9");

            dns.text = "tls://dns.adguard-dns.com";
            dns.accepted();
            settle();
            compare(cli.lastCommand("set-dns")[3], "tls://dns.adguard-dns.com");

            // Unfocused: the field mirrors the value reported by the CLI.
            dns.simulateFocus(false);
            cli.dns = "8.8.8.8";
            AdGuardVpnService.refreshConfig();
            compare(widget.dnsInputText, "8.8.8.8");
            compare(dns.text, "8.8.8.8");

            // Focused: a background refresh must not clobber the user's edit.
            dns.simulateFocus(true);
            compare(widget.dnsInputFocused, true);
            dns.text = "editing";
            cli.dns = "4.4.4.4";
            AdGuardVpnService.refreshConfig();
            compare(dns.text, "editing");
            widget.dnsInputText = "pushed while focused";
            compare(dns.text, "editing");
        }

        // ------------------------------------------------------------------
        // Disabled state, keyboard and accessibility
        // ------------------------------------------------------------------

        function test_buttons_are_inert_without_a_cli() {
            open({}, fake => fake.installed = false);
            const main = button("link");
            compare(main.actionEnabled, false);
            compare(main.opacity, 0.52);
            compare(main.activeFocusOnTab, true, "stays reachable; it is inert, not hidden from the keyboard");

            click(main);
            main.forceActiveFocus();
            keyClick(Qt.Key_Return);
            keyClick(Qt.Key_Enter);
            keyClick(Qt.Key_Space);
            main.Accessible.pressAction();
            field("near_me").text = "Tokyo";
            field("near_me").accepted();
            field("").text = "9.9.9.9";
            field("").accepted();
            compare(cli.log.filter(op => op !== "status"), [], "no command reaches the CLI");
            compare(ToastService.toasts.length, 0);
        }

        function test_buttons_work_from_keyboard_and_accessibility() {
            open();
            const fastest = button("speed");
            compare(fastest.Accessible.name, "Fastest");
            compare(fastest.implicitHeight, Theme.buttonHeightS);
            giveFocus(fastest);
            tryCompare(fastest.border, "color", Theme.primary);

            keyClick(Qt.Key_Return);
            settle();
            keyClick(Qt.Key_Enter);
            settle();
            keyClick(Qt.Key_Space);
            settle();
            fastest.Accessible.pressAction();
            settle();
            compare(cli.count("connect"), 4);
        }

        // ------------------------------------------------------------------
        // Widget helpers and geometry
        // ------------------------------------------------------------------

        function test_helpers() {
            open();
            compare(widget.formatTimestamp(0), "never");
            compare(widget.formatTimestamp(-5), "never");
            verify(widget.formatTimestamp(Date.now()).length > 0);
            compare(widget.safeText(null, "x"), "x");
            compare(widget.safeText(undefined, "x"), "x");
            compare(widget.safeText("", "x"), "x");
            compare(widget.safeText("value", "x"), "value");
            compare(widget.pingToneColor(-1), Theme.surfaceVariantText);
            compare(widget.pingToneColor(79), Theme.success);
            compare(widget.pingToneColor(80), Theme.warning);
            compare(widget.pingToneColor(150), Theme.error);
            compare(widget.formatLocationName("NEW YORK"), "New York");
            compare(widget.formatLocationName("rio-de-janeiro"), "Rio-De-Janeiro");
            compare(widget.formatLocationName(""), "");
            compare(widget.formatLocationName(null), "");
            compare(widget.t("app.title", "x"), "AdGuard VPN");
            compare(widget.loginCommand, "adguardvpn-cli");
        }

        function test_popout_height_fits_the_screen() {
            open();
            compare(widget.popoutWidth, 520);
            widget.parentScreen = {
                height: 500
            };
            compare(widget.popoutHeight, 500 - widget.barThickness - 96);
            widget.parentScreen = {
                height: 4000
            };
            compare(widget.popoutHeight, 760);
            widget.parentScreen = {
                height: 100
            };
            compare(widget.popoutHeight, 1);
            widget.parentScreen = {};
            compare(widget.popoutHeight, 760 - widget.barThickness - 96);
            widget.parentScreen = null;
            verify(widget.popoutHeight > 1);
        }

        function test_opening_refreshes_only_a_stale_service() {
            open();
            cli.clearLog();
            createTemporaryObject(widgetComponent, host);
            compare(cli.log, [], "fresh data: nothing to do");

            AdGuardVpnService.lastRefreshMs = 0;
            createTemporaryObject(widgetComponent, host);
            compare(cli.log, ["status", "config", "license", "locations"]);
        }

        function test_widget_follows_the_plugin_language() {
            open();
            compare(button("link").label, "Connect");
            PluginService.savePluginData(pluginId, "languageOverride", "pt_BR");
            compare(button("link").label, AdGuardVpnI18n.tr("action.connect", "Connect"));
            verify(button("link").label !== "Connect");
            compare(widget.horizontalPillItem.children[1].text, AdGuardVpnI18n.tr("bar.off", "Off"));
        }
    }
}
