import QtQuick
import QtTest
import qs.Common
import qs.Services
import "../.."
import "FakeCli.js" as FakeCli

// EN: Tests for the declarative settings screen and its contract with the
//     Service: every row must persist a key the plugin actually reads, with
//     the same default and bounds the Service applies.
// PT-BR: Testes da tela de configurações e do seu contrato com o Service: cada
//     linha precisa persistir uma chave que o plugin realmente lê, com o mesmo
//     padrão e os mesmos limites que o Service aplica.
TestCase {
    id: testCase
    name: "Settings"
    width: 640
    height: 480
    when: windowShown

    readonly property string pluginId: "adguardVPplugin"
    property var cli: null
    property var settings: null
    property var service: null

    Component {
        id: settingsComponent
        AdGuardVpnSettings {
            width: 600
        }
    }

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
        PluginService.seed(pluginId, {
            languageOverride: "en_US"
        });
        PluginService.pluginDataChanged(pluginId);
        service = createTemporaryObject(serviceComponent, testCase);
        settings = createTemporaryObject(settingsComponent, testCase);
        verify(settings !== null, "settings screen created");
    }

    function cleanupTestCase() {
        PluginService.reset();
        PluginService.pluginDataChanged(pluginId);
    }

    function rows() {
        const found = [];
        const items = settings.column.children;
        for (let i = 0; i < items.length; i++) {
            if (items[i].settingKey !== undefined) {
                found.push(items[i]);
            }
        }
        return found;
    }

    function row(key) {
        const match = rows().filter(item => item.settingKey === key);
        compare(match.length, 1, `exactly one row for ${key}`);
        return match[0];
    }

    function test_screen_declares_every_setting_once() {
        compare(settings.pluginId, pluginId);
        const keys = rows().map(item => item.settingKey).sort();
        const expected = Object.keys(service.defaults).filter(key => key !== "favoriteLocationTargets").concat(["languageOverride", "showLocationInBar"]).sort();
        compare(keys, expected);
        for (const item of rows()) {
            verify(item.label.length > 0, `${item.settingKey} has a label`);
            verify(item.description.length > 0, `${item.settingKey} has a description`);
            verify(item.label.indexOf("settings.") !== 0, `${item.settingKey} label is translated`);
        }
    }

    function test_defaults_match_the_service() {
        for (const item of rows()) {
            if (service.defaults[item.settingKey] !== undefined) {
                compare(item.defaultValue, service.defaults[item.settingKey], `${item.settingKey} default`);
                compare(item.value, item.defaultValue, `${item.settingKey} starts at its default`);
            }
        }
        compare(row("languageOverride").defaultValue, "auto");
        compare(row("showLocationInBar").defaultValue, true);
    }

    function test_slider_bounds_match_the_service_clamps() {
        const refresh = row("refreshIntervalSec");
        compare([refresh.minimum, refresh.maximum], [5, 120]);
        // The Service applies the same bounds to whatever is stored.
        PluginService.savePluginData(pluginId, "refreshIntervalSec", refresh.minimum - 1);
        compare(service.refreshIntervalSec, refresh.minimum);
        PluginService.savePluginData(pluginId, "refreshIntervalSec", refresh.maximum + 1);
        compare(service.refreshIntervalSec, refresh.maximum);
        compare(refresh.startIcon, "timer");
        compare(refresh.unit, "sec");

        const count = row("locationsCount");
        compare([count.minimum, count.maximum], [5, 100]);
        compare(count.startIcon, "public");
        compare(count.unit, "items");
    }

    function test_selection_options_are_valid() {
        compare(row("connectStrategy").options.map(option => option.value), ["fastest", "location"]);
        compare(row("ipStack").options.map(option => option.value), ["auto", "ipv4", "ipv6"]);

        const languages = row("languageOverride").options;
        compare(languages.length, 23);
        compare(languages[0].value, "auto");
        compare(languages[1].value, "en_US");
        const seen = ({});
        for (let i = 1; i < languages.length; i++) {
            const value = languages[i].value;
            verify(!seen[value], `${value} listed once`);
            seen[value] = true;
            compare(AdGuardVpnI18n.normalizeLocale(value), value, `${value} is a locale the plugin ships`);
            verify(languages[i].label.length > 0);
        }
    }

    function test_stored_values_are_loaded() {
        PluginService.seed(pluginId, {
            languageOverride: "en_US",
            refreshIntervalSec: 42,
            adguardBinary: "/opt/adguardvpn-cli",
            autoReconnectOnDrop: true,
            ipStack: "ipv6"
        });
        const screen = createTemporaryObject(settingsComponent, testCase);
        const byKey = key => {
            const items = screen.column.children;
            for (let i = 0; i < items.length; i++) {
                if (items[i].settingKey === key) {
                    return items[i];
                }
            }
            return null;
        };
        compare(byKey("refreshIntervalSec").value, 42);
        compare(byKey("adguardBinary").value, "/opt/adguardvpn-cli");
        compare(byKey("autoReconnectOnDrop").value, true);
        compare(byKey("ipStack").value, "ipv6");
        compare(byKey("locationsCount").value, 20, "unset keys keep the default");
    }

    function test_changes_reach_the_service() {
        row("refreshIntervalSec").userSet(30);
        compare(service.refreshIntervalSec, 30);
        row("locationsCount").userSet(50);
        compare(service.locationsCount, 50);
        row("connectStrategy").userSet("location");
        compare(service.connectStrategy, "location");
        row("defaultLocation").userSet("Lisbon");
        compare(service.defaultLocation, "Lisbon");
        row("ipStack").userSet("ipv4");
        compare(service.ipStack, "ipv4");
        row("autoRefreshLocations").userSet(false);
        compare(service.autoRefreshLocations, false);
        row("autoConnectOnStartup").userSet(true);
        compare(service.autoConnectOnStartup, true);
        row("autoReconnectOnDrop").userSet(true);
        compare(service.autoReconnectOnDrop, true);
        row("useSystemdService").userSet(true);
        compare(service.useSystemdService, true);
        row("bypassMultiRouteCheck").userSet(true);
        compare(service.bypassMultiRouteCheck, true);

        cli.binary = "/opt/adguardvpn-cli";
        row("adguardBinary").userSet("/opt/adguardvpn-cli");
        compare(service.adguardBinary, "/opt/adguardvpn-cli");
        compare(service.cliAvailable, true);
    }

    function test_language_change_retranslates_the_screen() {
        const english = row("showLocationInBar").label;
        compare(english, "Show Text in Bar");
        row("languageOverride").userSet("pt_BR");
        compare(AdGuardVpnI18n.normalizedLocale, "pt_BR");
        verify(row("showLocationInBar").label !== english, "labels follow the language");
        compare(row("showLocationInBar").label, AdGuardVpnI18n.tr("settings.show_text_in_bar.label", ""));
        compare(settings.t("app.title", "x"), "AdGuard VPN");
    }
}
