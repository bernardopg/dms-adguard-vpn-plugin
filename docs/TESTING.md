# Testing

How the plugin is tested, what the coverage number means, and how to add a test.

> **Language / Idioma:** English is primary. Portuguese (Brazil) translation follows.

---

## Running

```bash
npm ci --ignore-scripts   # once: pinned lint tooling
npm run check             # everything CI runs
npm test                  # tests + coverage gate only
npm test -- --filter Widget::test_quick_actions   # one QML test (coverage gate skipped)
npm test -- --keep        # keep the instrumented build directory for inspection
npm run check:dms-api     # test doubles vs. the running DankMaterialShell
```

Requirements: Node.js >= 24.15, the Qt 6 declarative tools (`qmlformat`, `qmltestrunner`; Arch `qt6-declarative`, Debian/Ubuntu `qt6-declarative-dev-tools` plus `qml6-module-qttest`), and ShellCheck. `scripts/lib/qt6-tool.sh` finds the Qt 6 binaries even when Qt 5 owns the unversioned names in `PATH`.

## What Runs

| Layer | Runner | Files | What it proves |
| --- | --- | --- | --- |
| Parsers | Node (`vm`) | `scripts/test-parsers.mjs` | Every CLI output format the parsers accept, plus regressions |
| Service | Qt Quick Test | `tests/qml/tst_service.qml` | Settings, polling, every action, preflight failures, auto-connect, reconnect backoff, systemd mode, favorites, log and clipboard |
| I18n | Qt Quick Test | `tests/qml/tst_i18n.qml` | Locale resolution, fallbacks, parameters, and that all 22 bundles load in the QML engine with key and placeholder parity |
| Settings | Qt Quick Test | `tests/qml/tst_settings.qml` | Each row persists a key the Service reads, with the same default and bounds |
| Widget (end to end) | Qt Quick Test | `tests/qml/tst_widget.qml` | The real Widget + Service + I18n + parsers, driven by mouse, keyboard and accessibility actions |
| Shell | Node + `sh`/`dash`/`bash` | `scripts/test-shell.mjs` | The connect preflight, the tunnel-log opener and `adguardvpn-dms-control`, each exit path, in a sandbox |
| DMS API | Node | `scripts/check-dms-api.mjs` | The DMS types and members the plugin uses exist in the minimum and latest DMS releases |

Only two things are replaced in the QML tests: the DankMaterialShell host modules (`tests/mocks`) and the CLI process (`tests/qml/FakeCli.js`, which prints output in the real CLI's format and keeps tunnel state). Nothing connects a real VPN.

The shell tests do not use a copy of the scripts the Service embeds: the QML run captures the exact text the Service passes to `sh`, and that text is what gets executed.

## Coverage

QML has no coverage tooling, so `scripts/run-tests.mjs` runs the tests on an instrumented copy of the five source files (`scripts/lib/instrument.mjs`). A probe is added, without moving any line, to:

- **functions**: every named function;
- **handlers**: every signal handler (`onTriggered`, `Keys.onReturnPressed`, ...);
- **bindings**: every binding written as a block;
- **blocks**: every `if` / `else` / `for` / `try` / `catch` body and every callback body.

The gate requires every probe to be hit. It is block coverage: it does not measure each side of a ternary or of `a || b`. The few unreachable defensive branches are listed, with the reason, in `tests/coverage-exclusions.json`; an exclusion that stops matching, or that becomes covered, fails the run.

The shell scripts are not instrumented; their tests enumerate each exit code instead.

## Not Covered

- Rendering inside the real DankMaterialShell (pixels, theme, popout placement).
- A real `adguardvpn-cli`, real networking and real `systemctl`.

These remain manual: see section 4 of [RELEASE_CHECKLIST.md](./RELEASE_CHECKLIST.md).

## Adding a Test

- New Service behaviour: add a `test_*` function to `tst_service.qml`; `start({...settings})` returns a fresh Service wired to `cli` (the fake CLI).
- New UI: add to `tst_widget.qml`; find controls with `button(icon)`, `buttonByLabel(label)`, `field(leftIcon)`, and act with `click()`, `pressKeys()`.
- New DMS type or member: add it to the matching file under `tests/mocks`, then run `npm run check:dms-api`. Mark harness-only members with `// test-only`.
- New CLI output shape: extend `FakeCli.js` and add a parser test.

---

## Português (Brasil)

### Como rodar

```bash
npm ci --ignore-scripts   # uma vez: ferramentas de lint fixadas
npm run check             # tudo que o CI roda
npm test                  # só testes + gate de cobertura
npm test -- --filter Widget::test_quick_actions   # um teste QML (gate de cobertura desligado)
npm test -- --keep        # mantém o diretório de build instrumentado
npm run check:dms-api     # dublês de teste vs. o DankMaterialShell em execução
```

Requisitos: Node.js >= 24.15, ferramentas declarativas do Qt 6 (`qmlformat`, `qmltestrunner`; Arch `qt6-declarative`, Debian/Ubuntu `qt6-declarative-dev-tools` e `qml6-module-qttest`) e ShellCheck. O `scripts/lib/qt6-tool.sh` encontra os binários do Qt 6 mesmo quando o Qt 5 ocupa os nomes sem versão no `PATH`.

### O que roda

| Camada | Runner | Arquivos | O que prova |
| --- | --- | --- | --- |
| Parsers | Node (`vm`) | `scripts/test-parsers.mjs` | Todo formato de saída do CLI aceito pelos parsers, mais regressões |
| Service | Qt Quick Test | `tests/qml/tst_service.qml` | Settings, polling, todas as ações, falhas de preflight, auto-connect, backoff de reconexão, modo systemd, favoritos, log e clipboard |
| I18n | Qt Quick Test | `tests/qml/tst_i18n.qml` | Resolução de locale, fallbacks, parâmetros, e que os 22 bundles carregam na engine QML com paridade de chaves e placeholders |
| Settings | Qt Quick Test | `tests/qml/tst_settings.qml` | Cada linha persiste uma chave que o Service lê, com o mesmo padrão e limites |
| Widget (ponta a ponta) | Qt Quick Test | `tests/qml/tst_widget.qml` | Widget + Service + I18n + parsers reais, dirigidos por mouse, teclado e ações de acessibilidade |
| Shell | Node + `sh`/`dash`/`bash` | `scripts/test-shell.mjs` | Preflight de conexão, abridor do log do túnel e `adguardvpn-dms-control`, cada caminho de saída, em sandbox |
| API do DMS | Node | `scripts/check-dms-api.mjs` | Os tipos e membros do DMS usados pelo plugin existem na versão mínima e na mais recente do DMS |

Só duas coisas são substituídas nos testes QML: os módulos do host DankMaterialShell (`tests/mocks`) e o processo do CLI (`tests/qml/FakeCli.js`, que imprime no formato do CLI real e mantém estado do túnel). Nada conecta uma VPN de verdade.

Os testes de shell não usam cópia dos scripts embutidos no Service: a execução QML captura o texto exato que o Service entrega ao `sh`, e é esse texto que roda.

### Cobertura

O QML não tem ferramenta de cobertura, então o `scripts/run-tests.mjs` roda os testes sobre uma cópia instrumentada dos cinco fontes (`scripts/lib/instrument.mjs`). Uma sonda é adicionada, sem mover nenhuma linha, em:

- **functions**: toda função nomeada;
- **handlers**: todo handler de sinal (`onTriggered`, `Keys.onReturnPressed`, ...);
- **bindings**: todo binding escrito como bloco;
- **blocks**: todo corpo de `if` / `else` / `for` / `try` / `catch` e todo corpo de callback.

O gate exige que toda sonda seja atingida. É cobertura de blocos: não mede cada lado de um ternário ou de `a || b`. Os poucos ramos defensivos inalcançáveis estão listados, com o motivo, em `tests/coverage-exclusions.json`; uma exclusão que deixa de casar, ou que passa a ser coberta, falha a execução.

Os scripts shell não são instrumentados; os testes deles enumeram cada código de saída.

### Fora da cobertura

- Renderização dentro do DankMaterialShell real (pixels, tema, posição do popout).
- `adguardvpn-cli` real, rede real e `systemctl` real.

Isso continua manual: veja a seção 4 do [RELEASE_CHECKLIST.md](./RELEASE_CHECKLIST.md).

### Como adicionar um teste

- Comportamento novo do Service: adicione uma função `test_*` em `tst_service.qml`; `start({...settings})` devolve um Service novo ligado ao `cli` (o CLI falso).
- UI nova: adicione em `tst_widget.qml`; encontre controles com `button(icon)`, `buttonByLabel(label)`, `field(leftIcon)` e aja com `click()`, `pressKeys()`.
- Tipo ou membro novo do DMS: adicione no arquivo correspondente em `tests/mocks` e rode `npm run check:dms-api`. Marque membros só do harness com `// test-only`.
- Formato novo de saída do CLI: estenda o `FakeCli.js` e adicione um teste de parser.
