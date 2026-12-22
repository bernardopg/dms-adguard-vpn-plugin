#!/usr/bin/env node
// EN: Runs every automated test of the plugin against an instrumented copy of
//     the sources and enforces the coverage gate:
//       1. parser unit tests (Node, `vm`)
//       2. Service / I18n / Widget / Settings tests (Qt Quick Test, DMS mocked)
//       3. shell tests for the embedded scripts and the systemd helper
// PT-BR: Roda todos os testes automatizados do plugin sobre uma cópia
//     instrumentada dos fontes e aplica o gate de cobertura:
//       1. testes unitários dos parsers (Node, `vm`)
//       2. testes de Service / I18n / Widget / Settings (Qt Quick Test, DMS mockado)
//       3. testes de shell dos scripts embutidos e do helper systemd
// Run: node scripts/run-tests.mjs [--keep] [--filter <qml test function>]

import { spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { COVERAGE_MARKER, COVERAGE_STORE_SOURCE, KIND_LABELS, instrument } from "./lib/instrument.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const keepBuild = args.includes("--keep");
const filterIndex = args.indexOf("--filter");
const qmlFilter = filterIndex >= 0 ? args[filterIndex + 1] : "";

const SOURCES = [
    { file: "AdGuardVpnParsers.js", language: "js" },
    { file: "AdGuardVpnI18n.qml", language: "qml" },
    { file: "AdGuardVpnService.qml", language: "qml" },
    { file: "AdGuardVpnWidget.qml", language: "qml" },
    { file: "AdGuardVpnSettings.qml", language: "qml" }
];
const CAPTURE_MARKER = "@@CAPTURE ";

function findQmlTestRunner() {
    if (process.env.QMLTESTRUNNER) {
        return process.env.QMLTESTRUNNER;
    }
    const probe = spawnSync("bash", [path.join(root, "scripts", "lib", "qt6-tool.sh"), "qmltestrunner"], { encoding: "utf8" });
    return probe.status === 0 ? probe.stdout.trim() : "";
}

function run(label, command, commandArgs, env) {
    console.log(`\n▶ ${label}`);
    const result = spawnSync(command, commandArgs, {
        cwd: root,
        encoding: "utf8",
        env: { ...process.env, ...env },
        maxBuffer: 256 * 1024 * 1024
    });
    if (result.error) {
        throw result.error;
    }
    const combined = `${result.stdout || ""}\n${result.stderr || ""}`;
    const visible = combined.split("\n").filter(line => !line.includes(COVERAGE_MARKER) && !line.includes(CAPTURE_MARKER));
    console.log(visible.join("\n").trim());
    return { status: result.status, output: combined };
}

const buildDir = mkdtempSync(path.join(tmpdir(), "adguard-vpn-tests-"));
const probes = [];
const hits = new Set();
let failed = false;

try {
    cpSync(path.join(root, "i18n"), path.join(buildDir, "i18n"), { recursive: true });
    cpSync(path.join(root, "tests"), path.join(buildDir, "tests"), { recursive: true });
    writeFileSync(path.join(buildDir, "__cov.js"), COVERAGE_STORE_SOURCE);
    for (const { file, language } of SOURCES) {
        const result = instrument(readFileSync(path.join(root, file), "utf8"), file, { language });
        writeFileSync(path.join(buildDir, file), result.source);
        probes.push(...result.probes.map(probe => ({ ...probe, file })));
        if (file === "AdGuardVpnService.qml") {
            // EN: A singleton cannot be re-created, so the Service tests use a
            //     non-singleton twin (same lines, same probes) for isolation.
            // PT-BR: Um singleton não pode ser recriado; os testes do Service
            //     usam um gêmeo não-singleton (mesmas linhas e sondas).
            writeFileSync(path.join(buildDir, "AdGuardVpnServiceUnderTest.qml"), result.source.replace(/^pragma Singleton$/m, ""));
        }
    }
    writeFileSync(path.join(buildDir, "qmldir"), [
        readFileSync(path.join(root, "qmldir"), "utf8").trimEnd(),
        "AdGuardVpnServiceUnderTest 1.0 AdGuardVpnServiceUnderTest.qml",
        "AdGuardVpnWidget 1.0 AdGuardVpnWidget.qml",
        "AdGuardVpnSettings 1.0 AdGuardVpnSettings.qml",
        ""
    ].join("\n"));

    const collect = output => {
        for (const line of output.split("\n")) {
            const at = line.indexOf(COVERAGE_MARKER);
            if (at >= 0) {
                hits.add(line.slice(at + COVERAGE_MARKER.length).trim().split(/\s/)[0]);
            }
        }
    };

    // 1. Parsers ------------------------------------------------------------
    const parsers = run("Parser unit tests (node)", process.execPath, ["scripts/test-parsers.mjs"], {
        ADGUARD_PARSERS_SOURCE: path.join(buildDir, "AdGuardVpnParsers.js")
    });
    collect(parsers.output);
    failed = failed || parsers.status !== 0;

    // 2. QML ----------------------------------------------------------------
    const runner = findQmlTestRunner();
    if (!runner) {
        console.error("\n❌ Qt 6 qmltestrunner not found. Install the Qt 6 declarative tools");
        console.error("   (Arch: qt6-declarative · Debian/Ubuntu: qt6-declarative-dev-tools qml6-module-qttest).");
        failed = true;
    } else {
        const qmlArgs = ["-input", path.join(buildDir, "tests", "qml"), "-import", path.join(buildDir, "tests", "mocks")];
        if (qmlFilter) {
            qmlArgs.push(qmlFilter);
        }
        const qml = run(`QML tests (${runner})`, runner, qmlArgs, {
            QT_QPA_PLATFORM: "offscreen",
            QT_QUICK_BACKEND: "software",
            QML_DISABLE_DISK_CACHE: "1",
            LC_ALL: "C.UTF-8",
            LANG: "C.UTF-8"
        });
        collect(qml.output);
        failed = failed || qml.status !== 0;

        for (const line of qml.output.split("\n")) {
            const at = line.indexOf(CAPTURE_MARKER);
            if (at < 0) {
                continue;
            }
            const [name, payload] = line.slice(at + CAPTURE_MARKER.length).trim().split(/\s+/);
            writeFileSync(path.join(buildDir, `capture-${name}.sh`), decodeURIComponent(payload || ""));
        }
    }

    // 3. Shell --------------------------------------------------------------
    const shell = run("Shell tests (node)", process.execPath, ["scripts/test-shell.mjs"], {
        ADGUARD_CAPTURE_DIR: buildDir
    });
    failed = failed || shell.status !== 0;

    // Coverage --------------------------------------------------------------
    if (qmlFilter) {
        console.log("\nℹ️ Coverage gate skipped: --filter runs a subset of the QML tests.");
    } else {
        const exclusionsPath = path.join(root, "tests", "coverage-exclusions.json");
        // EN: Exclusions name a probe by file and source text, so they survive
        //     line shifts; each one must match exactly one probe.
        // PT-BR: As exclusões identificam a sonda por arquivo e texto do fonte,
        //     então sobrevivem a mudanças de linha; cada uma casa com uma sonda.
        const exclusions = existsSync(exclusionsPath) ? JSON.parse(readFileSync(exclusionsPath, "utf8")) : [];
        const excluded = new Map();
        for (const entry of exclusions) {
            const matches = probes.filter(probe => probe.file === entry.file && probe.text === entry.text);
            if (matches.length !== 1) {
                console.error(`❌ Coverage exclusion must match exactly one probe (matched ${matches.length}): ${entry.file}: ${entry.text}`);
                failed = true;
            } else if (!entry.reason) {
                console.error(`❌ Coverage exclusion without a reason: ${entry.file}: ${entry.text}`);
                failed = true;
            } else {
                excluded.set(matches[0].id, entry.reason);
            }
        }

        console.log("\n▶ Coverage (instrumented sources)");
        const kinds = Object.keys(KIND_LABELS);
        const header = ["file".padEnd(26), ...kinds.map(kind => KIND_LABELS[kind].padStart(11))].join(" ");
        console.log(header);
        const missing = [];
        let total = 0;
        let covered = 0;
        for (const { file } of SOURCES) {
            const cells = kinds.map(kind => {
                const subset = probes.filter(probe => probe.file === file && probe.kind === kind && !excluded.has(probe.id));
                const got = subset.filter(probe => hits.has(probe.id));
                total += subset.length;
                covered += got.length;
                missing.push(...subset.filter(probe => !hits.has(probe.id)));
                return (subset.length ? `${got.length}/${subset.length}` : "-").padStart(11);
            });
            console.log([file.padEnd(26), ...cells].join(" "));
        }
        const percent = total ? (100 * covered / total) : 100;
        console.log(`total: ${covered}/${total} probes (${percent.toFixed(2)}%), ${excluded.size} excluded`);

        for (const id of excluded.keys()) {
            if (hits.has(id)) {
                console.error(`❌ Coverage exclusion is now covered, remove it: ${id}`);
                failed = true;
            }
        }
        if (missing.length) {
            console.error(`❌ ${missing.length} uncovered probe(s):`);
            for (const probe of missing) {
                console.error(`  - ${probe.id}  ${probe.text}`);
            }
            failed = true;
        }
    }
} finally {
    if (keepBuild) {
        console.log(`\nBuild kept at ${buildDir}`);
    } else {
        rmSync(buildDir, { recursive: true, force: true });
    }
}

if (failed) {
    console.error("\n❌ Tests failed");
    process.exit(1);
}
console.log("\n✅ All tests passed with full coverage of the instrumented sources");
