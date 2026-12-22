import QtQuick
import QtTest
import qs.Services
import "../.."
import "../../i18n/en.js" as En

// EN: Tests for the AdGuardVpnI18n singleton, loaded by the real QML engine —
//     this is also what proves every locale file is valid QML-flavoured JS.
// PT-BR: Testes do singleton AdGuardVpnI18n, carregado pela engine QML real —
//     é também o que prova que cada arquivo de locale é JS válido para o QML.
TestCase {
    id: testCase
    name: "I18n"

    readonly property string pluginId: "adguardVPplugin"
    readonly property var locales: ["pt_BR", "es_ES", "zh_CN", "hi_IN", "ar", "bn_BD", "fr_FR", "de_DE", "ja_JP", "ru_RU", "ko_KR", "id_ID", "tr_TR", "vi_VN", "it_IT", "pl_PL", "nl_NL", "fa_IR", "th_TH", "ur_PK", "ms_MY"]

    function init() {
        PluginService.reset();
        PluginService.pluginDataChanged(pluginId);
    }

    function cleanupTestCase() {
        PluginService.reset();
        PluginService.pluginDataChanged(pluginId);
    }

    function test_locale_defaults_to_the_system_locale() {
        compare(AdGuardVpnI18n.languageOverride, "auto");
        compare(AdGuardVpnI18n.localeName, Qt.locale().name);
        compare(AdGuardVpnI18n.normalizedLocale, AdGuardVpnI18n.normalizeLocale(Qt.locale().name));
    }

    function test_normalize_locale_data() {
        const rows = [
            {
                tag: "empty",
                input: "",
                expected: "en_US"
            },
            {
                tag: "blank",
                input: "   ",
                expected: "en_US"
            },
            {
                tag: "null",
                input: null,
                expected: "en_US"
            },
            {
                tag: "english",
                input: "en_GB",
                expected: "en_US"
            },
            {
                tag: "unknown",
                input: "xx_YY",
                expected: "en_US"
            },
            {
                tag: "posix",
                input: "C",
                expected: "en_US"
            },
            {
                tag: "portugal",
                input: "pt-PT",
                expected: "pt_BR"
            },
            {
                tag: "legacy_indonesian",
                input: "in_ID",
                expected: "id_ID"
            },
            {
                tag: "uppercase",
                input: "FR",
                expected: "fr_FR"
            }
        ];
        for (let i = 0; i < locales.length; i++) {
            rows.push({
                tag: locales[i],
                input: locales[i],
                expected: locales[i]
            });
            rows.push({
                tag: locales[i] + "_language_only",
                input: locales[i].split("_")[0],
                expected: locales[i]
            });
        }
        return rows;
    }

    function test_normalize_locale(data) {
        compare(AdGuardVpnI18n.normalizeLocale(data.input), data.expected);
    }

    function test_every_bundle_loads_with_full_key_parity() {
        const baseKeys = Object.keys(En.translations).sort();
        verify(baseKeys.length > 150, "base bundle loaded");
        compare(AdGuardVpnI18n.getBundle("en_US"), En.translations);
        compare(AdGuardVpnI18n.getBundle("xx_YY"), En.translations, "unknown locales fall back to English");

        for (let i = 0; i < locales.length; i++) {
            const bundle = AdGuardVpnI18n.getBundle(locales[i]);
            verify(bundle !== En.translations, `${locales[i]} has its own bundle`);
            compare(Object.keys(bundle).sort(), baseKeys, `${locales[i]} key parity`);
            for (let k = 0; k < baseKeys.length; k++) {
                const text = bundle[baseKeys[k]];
                verify(typeof text === "string" && text.length > 0, `${locales[i]}:${baseKeys[k]} is a non-empty string`);
                compare((text.match(/\{\w+\}/g) || []).sort(), (En.translations[baseKeys[k]].match(/\{\w+\}/g) || []).sort(), `${locales[i]}:${baseKeys[k]} keeps its placeholders`);
            }
        }
    }

    function test_tr_resolution_order() {
        PluginService.savePluginData(pluginId, "languageOverride", "pt_BR");
        compare(AdGuardVpnI18n.normalizedLocale, "pt_BR");
        compare(AdGuardVpnI18n.tr("status.disconnected", "Disconnected"), AdGuardVpnI18n.getBundle("pt_BR")["status.disconnected"]);
        verify(AdGuardVpnI18n.tr("status.disconnected", "Disconnected") !== "Disconnected");

        compare(AdGuardVpnI18n.tr("missing.key", "Fallback text"), "Fallback text");
        compare(AdGuardVpnI18n.tr("missing.key"), "missing.key");
    }

    function test_tr_substitutes_parameters() {
        PluginService.savePluginData(pluginId, "languageOverride", "en_US");
        compare(AdGuardVpnI18n.tr("status.connected", "", {
            location: "MIAMI"
        }), "Connected (MIAMI)");
        compare(AdGuardVpnI18n.tr("missing.key", "{a}-{b}-{a}-{c}", {
            a: 1,
            b: null,
            c: undefined
        }), "1--1-");
        compare(AdGuardVpnI18n.tr("app.title", "x", {}), "AdGuard VPN");
    }

    function test_active_bundle_falls_back_to_english_per_key() {
        // A locale bundle missing a key must fall back to English, not to the
        // inline fallback: simulate it by asking for a key through a locale
        // whose value is empty.
        PluginService.savePluginData(pluginId, "languageOverride", "de_DE");
        const bundle = AdGuardVpnI18n.activeTranslations;
        const saved = bundle["app.title"];
        bundle["app.title"] = "";
        compare(AdGuardVpnI18n.tr("app.title", "inline fallback"), En.translations["app.title"]);
        bundle["app.title"] = saved;
    }

    function test_language_override_follows_plugin_data() {
        PluginService.savePluginData(pluginId, "languageOverride", "ja_JP");
        compare(AdGuardVpnI18n.languageOverride, "ja_JP");
        compare(AdGuardVpnI18n.normalizedLocale, "ja_JP");
        compare(AdGuardVpnI18n.activeTranslations, AdGuardVpnI18n.getBundle("ja_JP"));

        PluginService.savePluginData("anotherPlugin", "languageOverride", "de_DE");
        compare(AdGuardVpnI18n.languageOverride, "ja_JP", "other plugins are ignored");

        PluginService.savePluginData(pluginId, "languageOverride", "");
        compare(AdGuardVpnI18n.languageOverride, "auto");
    }
}
