import { readFileSync, readdirSync } from "node:fs";
import { resolve } from "node:path";

const root = resolve(process.cwd());
const i18nDir = resolve(root, "i18n");
const baseLocaleFile = "en.js";
const requiredTranslatedKeys = new Set([
  "dns.leak_warning_title",
  "dns.leak_warning_body",
]);

function extractKeys(fileContent) {
  const keyRegex = /^\s*"([^"]+)"\s*:/gm;
  const keys = [];
  let match;
  while ((match = keyRegex.exec(fileContent)) !== null) {
    keys.push(match[1]);
  }
  return new Set(keys);
}

function diff(sourceSet, targetSet) {
  return [...sourceSet].filter((key) => !targetSet.has(key)).sort();
}

const allLocaleFiles = readdirSync(i18nDir)
  .filter((name) => name.endsWith(".js"))
  .sort();

if (!allLocaleFiles.includes(baseLocaleFile)) {
  console.error(`❌ Missing base locale: ${baseLocaleFile}`);
  process.exit(1);
}

const baseContent = readFileSync(resolve(i18nDir, baseLocaleFile), "utf8");
const baseKeys = extractKeys(baseContent);

const optionalLocaleWarnings = [];
let hasErrors = false;

for (const localeFile of allLocaleFiles) {
  if (localeFile === baseLocaleFile) {
    continue;
  }

  const localeContent = readFileSync(resolve(i18nDir, localeFile), "utf8");
  const localeKeys = extractKeys(localeContent);

  const missingInLocale = diff(baseKeys, localeKeys);
  const extraInLocale = diff(localeKeys, baseKeys);
  const missingRequired = diff(requiredTranslatedKeys, localeKeys);

  if (extraInLocale.length > 0) {
    hasErrors = true;
    console.error(`- Unknown keys in ${localeFile}:`);
    for (const key of extraInLocale) {
      console.error(`  - ${key}`);
    }
  }

  if (missingRequired.length > 0) {
    hasErrors = true;
    console.error(`- Missing required translated keys in ${localeFile}:`);
    for (const key of missingRequired) {
      console.error(`  - ${key}`);
    }
  }

  if (missingInLocale.length > 0) {
    hasErrors = true;
    console.error(`- Missing keys in ${localeFile}:`);
    for (const key of missingInLocale) {
      console.error(`  - ${key}`);
    }
  }
}

// EN: Cross-check the base locale against the QML sources: every key the code
//     asks for must exist, no key may be left unused, and the inline fallback
//     must be the same text as `en.js` (so the UI never shows two wordings).
// PT-BR: Cruza o locale base com os fontes QML: toda chave pedida pelo código
//     precisa existir, nenhuma chave pode sobrar sem uso, e o fallback inline
//     precisa ser o mesmo texto do `en.js` (a UI nunca mostra duas redações).
const sourceFiles = readdirSync(root).filter((name) => name.endsWith(".qml"));
const stringLiteral = String.raw`"((?:[^"\\]|\\.)*)"`;
const callWithFallback = new RegExp(String.raw`\b(?:t|tr)\(${stringLiteral},\s*${stringLiteral}`, "g");
const callWithoutFallback = new RegExp(String.raw`\b(?:t|tr)\(${stringLiteral}\s*\)`, "g");
const baseTexts = new Map();
for (const match of baseContent.matchAll(new RegExp(String.raw`^\s*${stringLiteral}\s*:\s*${stringLiteral}`, "gm"))) {
  baseTexts.set(match[1], JSON.parse(`"${match[2]}"`));
}

const usedKeys = new Set();
for (const sourceFile of sourceFiles) {
  const source = readFileSync(resolve(root, sourceFile), "utf8");
  for (const match of source.matchAll(callWithFallback)) {
    const [, key, fallback] = match;
    usedKeys.add(key);
    if (!baseTexts.has(key)) {
      hasErrors = true;
      console.error(`- ${sourceFile}: key "${key}" is not defined in ${baseLocaleFile}`);
    } else if (baseTexts.get(key) !== JSON.parse(`"${fallback}"`)) {
      hasErrors = true;
      console.error(`- ${sourceFile}: inline fallback for "${key}" differs from ${baseLocaleFile}`);
      console.error(`    code: ${JSON.parse(`"${fallback}"`)}`);
      console.error(`    ${baseLocaleFile}: ${baseTexts.get(key)}`);
    }
  }
  for (const match of source.matchAll(callWithoutFallback)) {
    usedKeys.add(match[1]);
    if (!baseTexts.has(match[1])) {
      hasErrors = true;
      console.error(`- ${sourceFile}: key "${match[1]}" is not defined in ${baseLocaleFile}`);
    }
  }
}

const unusedKeys = diff(baseKeys, usedKeys);
if (unusedKeys.length > 0) {
  hasErrors = true;
  console.error(`- Keys defined in ${baseLocaleFile} but never used by the QML sources:`);
  for (const key of unusedKeys) {
    console.error(`  - ${key}`);
  }
}

if (hasErrors) {
  console.error("❌ i18n checks failed");
  process.exit(1);
}

console.log(
  `✅ i18n checks OK (base: ${baseLocaleFile}, locales: ${allLocaleFiles.length}, keys: ${baseKeys.size}, used by ${sourceFiles.length} QML files: ${usedKeys.size})`,
);
if (optionalLocaleWarnings.length > 0) {
  console.log("ℹ️ Optional locale fallback summary:");
  for (const warning of optionalLocaleWarnings) {
    console.log(`  - ${warning}`);
  }
}
