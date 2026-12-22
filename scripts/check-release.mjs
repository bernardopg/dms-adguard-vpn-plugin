#!/usr/bin/env node
// EN: Checks that every place that carries the plugin version agrees:
//     plugin.json, the README badge, the CHANGELOG section and the release
//     notes file.  With a tag argument (release workflow) the tag must match
//     too, and the CHANGELOG section must be dated.
// PT-BR: Confere que todos os lugares que carregam a versão do plugin
//     concordam: plugin.json, badge do README, seção do CHANGELOG e arquivo de
//     notas da versão. Com uma tag como argumento (workflow de release) a tag
//     também precisa bater, e a seção do CHANGELOG precisa ter data.
// Usage: node scripts/check-release.mjs [vX.Y.Z]

import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const read = file => readFileSync(path.join(root, file), "utf8");
const tag = process.argv[2] || "";
const errors = [];

const manifest = JSON.parse(read("plugin.json"));
const version = manifest.version;
if (!/^\d+\.\d+\.\d+$/.test(version || "")) {
    errors.push(`plugin.json: "version" is not a plain semantic version: ${version}`);
}
if (!/^>=\d+\.\d+\.\d+$/.test(manifest.requires_dms || "")) {
    errors.push(`plugin.json: "requires_dms" must look like ">=X.Y.Z": ${manifest.requires_dms}`);
}

const readme = read("README.md");
const badge = readme.match(/badge\/version-([0-9.]+)-/);
if (!badge || badge[1] !== version) {
    errors.push(`README.md: version badge is ${badge ? badge[1] : "missing"}, plugin.json says ${version}`);
}
const dmsBadge = readme.match(/DankMaterialShell-%E2%89%A5%20([0-9.]+)-/);
const minimumDms = (manifest.requires_dms || "").replace(">=", "");
if (!dmsBadge || dmsBadge[1] !== minimumDms) {
    errors.push(`README.md: DMS badge is ${dmsBadge ? dmsBadge[1] : "missing"}, plugin.json requires ${minimumDms}`);
}

const changelog = read("CHANGELOG.md");
const section = changelog.match(new RegExp(String.raw`^## \[${version.replaceAll(".", "\\.")}\](?: - (\d{4}-\d{2}-\d{2}))?`, "m"));
if (!section) {
    errors.push(`CHANGELOG.md: no "## [${version}]" section`);
} else if (!section[1]) {
    errors.push(`CHANGELOG.md: section [${version}] has no release date`);
}
const firstRelease = changelog.match(/^## \[(\d+\.\d+\.\d+)\]/m);
if (firstRelease && firstRelease[1] !== version) {
    errors.push(`CHANGELOG.md: newest released section is [${firstRelease[1]}], plugin.json says ${version}`);
}

const notes = path.join("docs", "releases", `v${version}.md`);
if (!existsSync(path.join(root, notes))) {
    errors.push(`${notes}: release notes file is missing`);
}

if (tag && tag !== `v${version}`) {
    errors.push(`tag ${tag} does not match plugin.json version v${version}`);
}

if (errors.length) {
    console.error("❌ Release metadata is inconsistent:");
    for (const error of errors) {
        console.error(`  - ${error}`);
    }
    process.exit(1);
}
console.log(`✅ Release metadata OK (v${version}, DMS ${manifest.requires_dms}${tag ? `, tag ${tag}` : ""})`);
