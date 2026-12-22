#!/usr/bin/env node
// EN: Checks the DankMaterialShell API surface this plugin depends on against
//     a real DMS source tree.  The QML tests run on test doubles of the DMS
//     types (tests/mocks); this script is what keeps those doubles honest:
//       1. every type the plugin imports from DMS exists in that DMS version;
//       2. every member a double declares exists on the real type;
//       3. every singleton member the plugin sources reference (Theme.x,
//          PluginService.x, ...) exists on the real singleton — a typo there
//          would otherwise just evaluate to `undefined` at runtime;
//       4. plugin.json is valid for the manifest schema that DMS version ships.
// PT-BR: Confere a superfície de API do DankMaterialShell da qual o plugin
//     depende contra uma árvore de fontes real do DMS. Os testes QML rodam
//     sobre dublês dos tipos do DMS (tests/mocks); este script é o que mantém
//     os dublês honestos: (1) todo tipo importado do DMS existe naquela versão;
//     (2) todo membro declarado num dublê existe no tipo real; (3) todo membro
//     de singleton referenciado pelos fontes (Theme.x, PluginService.x, ...)
//     existe no singleton real — um erro de digitação ali viraria só
//     `undefined` em tempo de execução.
// Usage: node scripts/check-dms-api.mjs [<dms quickshell dir>]
//        (default: $DMS_SHELL_DIR, then the running shell under $XDG_RUNTIME_DIR/dms-shell)

import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const mocksRoot = path.join(root, "tests", "mocks", "qs");

function findShellDir() {
    const explicit = process.argv[2] || process.env.DMS_SHELL_DIR;
    if (explicit) {
        return explicit;
    }
    const runtime = process.env.XDG_RUNTIME_DIR ? path.join(process.env.XDG_RUNTIME_DIR, "dms-shell") : "";
    if (runtime && existsSync(runtime)) {
        const candidates = readdirSync(runtime)
            .map(name => path.join(runtime, name))
            .filter(dir => existsSync(path.join(dir, "Common", "Theme.qml")))
            .sort((a, b) => statSync(b).mtimeMs - statSync(a).mtimeMs);
        if (candidates.length) {
            return candidates[0];
        }
    }
    return "";
}

const shellDir = findShellDir();
if (!shellDir || !existsSync(path.join(shellDir, "Common", "Theme.qml"))) {
    console.error("❌ DMS source tree not found.");
    console.error("   Pass the `quickshell/` directory of a DankMaterialShell checkout (cloned with submodules),");
    console.error("   or set DMS_SHELL_DIR, or run this on a machine with DMS running.");
    process.exit(2);
}

function walk(dir) {
    return readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
        const full = path.join(dir, entry.name);
        return entry.isDirectory() ? walk(full) : [full];
    });
}

// Members declared by a QML file. Lines tagged `// test-only` are harness
// helpers; lines tagged `// inherited` come from the real type's base class.
function declaredMembers(source, { honourTags }) {
    const members = [];
    for (const line of source.split("\n")) {
        if (honourTags && /\/\/ (?:test-only|inherited)\b/.test(line)) {
            continue;
        }
        const match = line.match(/^\s*(?:(?:readonly|required|default)\s+)*property\s+(?:alias|[\w.<>]+)\s+(\w+)/)
            || line.match(/^\s*function\s+(\w+)\s*\(/)
            || line.match(/^\s*signal\s+(\w+)/);
        if (match) {
            members.push(match[1]);
        }
    }
    return members;
}

const errors = [];
let checkedTypes = 0;
let checkedMembers = 0;

// 1 + 2: doubles against the real types ---------------------------------
const realMembers = new Map();
for (const mockFile of walk(mocksRoot).filter(file => file.endsWith(".qml"))) {
    const relative = path.relative(mocksRoot, mockFile);
    const realFile = path.join(shellDir, relative);
    checkedTypes += 1;
    if (!existsSync(realFile)) {
        errors.push(`type missing in DMS: qs/${relative}`);
        continue;
    }
    const real = new Set(declaredMembers(readFileSync(realFile, "utf8"), { honourTags: false }));
    realMembers.set(path.basename(relative, ".qml"), real);
    for (const member of declaredMembers(readFileSync(mockFile, "utf8"), { honourTags: true })) {
        checkedMembers += 1;
        if (!real.has(member)) {
            errors.push(`qs/${relative}: member "${member}" is declared by the test double but not by DMS`);
        }
    }
}

// 3: singleton members referenced by the plugin sources -------------------
const singletons = ["Theme", "Proc", "PluginService", "ToastService"];
const pluginSources = readdirSync(root).filter(name => name.endsWith(".qml"));
for (const singleton of singletons) {
    const real = realMembers.get(singleton);
    const mock = new Set(declaredMembers(readFileSync(walk(mocksRoot).find(file => path.basename(file) === `${singleton}.qml`), "utf8"), { honourTags: false }));
    const used = new Set();
    for (const sourceFile of pluginSources) {
        const source = readFileSync(path.join(root, sourceFile), "utf8");
        for (const match of source.matchAll(new RegExp(String.raw`\b${singleton}\.(\w+)`, "g"))) {
            used.add(match[1]);
        }
        // Connections { target: X; function onFooChanged() } uses signal `foo`.
        const block = source.match(new RegExp(String.raw`target: ${singleton}\n\s*(?://.*\n\s*)*function on(\w+)\(`));
        if (block) {
            used.add(block[1][0].toLowerCase() + block[1].slice(1));
        }
    }
    for (const member of used) {
        checkedMembers += 1;
        if (real && !real.has(member)) {
            errors.push(`${singleton}.${member} is used by the plugin but not declared by DMS`);
        }
        if (!mock.has(member)) {
            errors.push(`${singleton}.${member} is used by the plugin but missing from the test double`);
        }
    }
}

// 4: plugin.json against the manifest schema shipped by that DMS version ----
const schemaFile = path.join(shellDir, "PLUGINS", "plugin-schema.json");
if (existsSync(schemaFile)) {
    const schema = JSON.parse(readFileSync(schemaFile, "utf8"));
    const manifest = JSON.parse(readFileSync(path.join(root, "plugin.json"), "utf8"));
    const typeOf = value => (Array.isArray(value) ? "array" : typeof value);
    for (const field of schema.required || []) {
        if (manifest[field] === undefined) {
            errors.push(`plugin.json: required field "${field}" is missing`);
        }
    }
    for (const [field, value] of Object.entries(manifest)) {
        const rule = (schema.properties || {})[field];
        if (!rule) {
            continue;
        }
        checkedMembers += 1;
        if (rule.type && typeOf(value) !== rule.type) {
            errors.push(`plugin.json: "${field}" must be ${rule.type}, got ${typeOf(value)}`);
            continue;
        }
        if (rule.enum && !rule.enum.includes(value)) {
            errors.push(`plugin.json: "${field}" must be one of ${rule.enum.join(", ")}, got ${value}`);
        }
        if (rule.pattern && typeof value === "string" && !new RegExp(rule.pattern).test(value)) {
            errors.push(`plugin.json: "${field}" does not match ${rule.pattern}`);
        }
        if (rule.type === "array") {
            if (rule.minItems && value.length < rule.minItems) {
                errors.push(`plugin.json: "${field}" needs at least ${rule.minItems} item(s)`);
            }
            for (const item of value) {
                if (rule.items?.enum && !rule.items.enum.includes(item)) {
                    errors.push(`plugin.json: "${field}" has an unknown value "${item}" (allowed: ${rule.items.enum.join(", ")})`);
                }
            }
        }
    }
    for (const file of [manifest.component, manifest.settings]) {
        if (file && !existsSync(path.join(root, file))) {
            errors.push(`plugin.json: file ${file} does not exist`);
        }
    }
} else {
    errors.push(`manifest schema not found in the DMS tree: ${schemaFile}`);
}

const versionFile = path.join(shellDir, "VERSION");
const version = existsSync(versionFile) ? readFileSync(versionFile, "utf8").trim() : "unknown";
if (errors.length) {
    console.error(`❌ DMS API check failed against ${shellDir} (DMS ${version}):`);
    for (const error of errors) {
        console.error(`  - ${error}`);
    }
    process.exit(1);
}
console.log(`✅ DMS API check OK against DMS ${version} (${checkedTypes} types, ${checkedMembers} members)`);
