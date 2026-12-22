<!-- markdownlint-disable MD033 MD041 -->
<p align="center">
  <img src="./docs/cover.png" alt="AdGuard VPN — DankMaterialShell Plugin" width="1000" />
</p>

# 🛡️ AdGuard VPN — DankMaterialShell Plugin

<p align="center">
  <a href="https://github.com/bernardopg/dms-adguard-vpn-plugin/actions/workflows/quality.yml"><img src="https://github.com/bernardopg/dms-adguard-vpn-plugin/actions/workflows/quality.yml/badge.svg" alt="Quality CI" /></a>
  <img src="https://img.shields.io/badge/version-2.0.0-e8924a" alt="Version 2.0.0" />
  <img src="https://img.shields.io/badge/DankMaterialShell-%E2%89%A5%202.0.0-5a6a8a" alt="DMS >= 2.0.0" />
  <img src="https://img.shields.io/badge/i18n-22%20locales-3b82f6" alt="22 locales" />
  <img src="https://img.shields.io/badge/tests-parsers%20%C2%B7%20QML%20%C2%B7%20shell-2ea44f" alt="Parser, QML and shell tests" />
  <img src="https://img.shields.io/badge/coverage-100%25%20of%20probes-2ea44f" alt="100% of coverage probes" />
  <img src="https://img.shields.io/badge/license-MIT-2ea44f" alt="MIT License" />
</p>

> Control, monitor, and configure **AdGuard VPN** from the bar and the Control Center of DankMaterialShell (Dux Modular Shell) — no terminal needed. **Language / Idioma:** English is the primary documentation language. A Portuguese (Brazil) version is provided below for the same user-facing guidance.

<p align="center">
  <img src="./docs/screenshot.png" alt="AdGuard VPN plugin popout: connected status with account and quick actions, ranked locations with search and favorites, and runtime configuration" width="1000" />
</p>

<details>
<summary><strong>More screenshots</strong></summary>

| Bar pill: off, running, connected |
| --- |
| <img src="./docs/screenshots/bar-pill.png" alt="Bar pill in three states: off, command running, connected to Sao Paulo" width="900" /> |

| Control Center tile |
| --- |
| <img src="./docs/screenshots/control-center.png" alt="Control Center with the AdGuard VPN tile active" width="520" /> |

| Popout: disconnected, connecting, connected |
| --- |
| <img src="./docs/screenshots/popout-states.png" alt="Popout in three states: disconnected, running the Fastest action, connected" width="900" /> |

| Settings |
| --- |
| <img src="./docs/screenshots/settings.png" alt="Plugin settings: interface, runtime, connection behavior, automation and advanced groups" width="900" /> |

</details>

---

## ✨ Features

| Category              | What you get                                                                              |
| --------------------- | ----------------------------------------------------------------------------------------- |
| **Live monitoring**   | Real-time status, account info, tunnel interface, SOCKS endpoint, and ranked locations    |
| **One-click actions** | Connect / Disconnect / Fastest / Location quick-connect — Enter in the field connects too |
| **Shell integration** | Bar pill (right click toggles the VPN) and Control Center tile, following your bar theme  |
| **Runtime config**    | Mode (TUN / SOCKS), Protocol (Auto / HTTP2 / QUIC), Update channel, DNS upstream          |
| **Location tools**    | Search & filter, city/country quick-connect, favorites pinned on top, "show more" paging  |
| **Resilience**        | Auto-connect on startup, auto-reconnect with 3-step backoff, connect preflight checks     |
| **Diagnostics**       | Last command log, tunnel log viewer, login-required banner with copyable command          |
| **Accessibility**     | Full keyboard navigation (Tab + Enter/Space) with visible focus and Accessible roles      |
| **Multilingual**      | 22 fully translated languages (EN, PT-BR + 20 additional locales)                         |
| **Tested end to end** | Parsers, Service, Widget, Settings, i18n and shell scripts tested in CI, coverage-gated   |

---

## 📋 Requirements

| Dependency        | Version                                                                             |
| ----------------- | ----------------------------------------------------------------------------------- |
| DankMaterialShell | `>= 2.0.0`                                                                          |
| `adguardvpn-cli`  | Any recent version — [install guide](https://github.com/AdguardTeam/AdGuardVPNCLI/) |
| AdGuard account   | Logged in (`adguardvpn-cli login`)                                                  |

---

## 🚀 Installation

### 1. Install the plugin

From the plugin registry (recommended):

```bash
dms plugins install adguardVPplugin
```

Or clone it manually:

```bash
git clone https://github.com/bernardopg/dms-adguard-vpn-plugin.git \
  ~/.config/dms/plugins/adguardVPplugin
```

### 2. Enable it

Open **Settings → Plugins** and switch **AdGuard VPN** on, or run:

```bash
dms ipc plugins enable adguardVPplugin
```

### 3. Add it to the shell

- **Bar:** open **Settings → Bar**, edit the widget layout and add **AdGuard VPN** to a section.
- **Control Center (optional):** open the Control Center, enter edit mode and add the **AdGuard VPN** tile.

### 4. Use it

| Where | Action | Result |
| --- | --- | --- |
| Bar pill | Left click | Opens the popout (status, locations, configuration) |
| Bar pill | Right click | Connects / disconnects with your default strategy |
| Control Center tile | Click the icon | Connects / disconnects |
| Popout | `Tab`, `Enter`, `Space` | Every button, location row and favorite star works from the keyboard |

### Optional systemd-managed tunnel

By default the plugin invokes `adguardvpn-cli` directly, so it works without
extra system services. Advanced setups can set `useSystemdService: true` in
the plugin settings and provide `/usr/local/sbin/adguardvpn-dms-control`; in
that mode connect and disconnect actions delegate the persistent tunnel to a
root systemd service rather than leaving it in the DMS cgroup. Keep this opt-in
unless the matching service and control wrapper have been installed.

A reference implementation ships in [`scripts/adguardvpn-dms-control`](./scripts/adguardvpn-dms-control):

```bash
sudo install -m 755 -o root -g root \
  scripts/adguardvpn-dms-control /usr/local/sbin/adguardvpn-dms-control
```

Then grant the desktop user a `NOPASSWD` sudoers rule for that exact path — the
plugin always calls it through `sudo -n`, so an interactive prompt makes the
action fail silently.

> **Write your own helper?** Make `connect-fastest` and `connect-location`
> **idempotent.** `systemctl restart` tears the tunnel down for a few seconds:
> NetworkManager flags the interface as unmanaged, systemd-resolved swaps DNS
> servers, and every in-flight connection dies with it — downloads, SSH, long
> HTTP sessions. A helper that restarts unconditionally turns a no-op click
> ("connect to the location I'm already on") into a real network outage. The
> reference implementation exits `0` without restarting when the unit is
> already active and `/var/lib/adguardvpn-dms/location` already matches the
> requested target; `--force` restores the unconditional behaviour for
> deliberately re-picking a server.

---

## ⚙️ Settings

All settings are configurable through the DMS plugin settings screen.

| Setting                 | Type   | Default          | Description                                                                                                                                                                                                            |
|-------------------------|--------|:----------------:|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `adguardBinary`         | string | `adguardvpn-cli` | CLI binary name or absolute path                                                                                                                                                                                       |
| `refreshIntervalSec`    | int    |       `8`        | Status polling interval (5–120 s)                                                                                                                                                                                      |
| `locationsCount`        | int    |       `20`       | How many locations to fetch (5–100)                                                                                                                                                                                    |
| `connectStrategy`       | enum   |    `fastest`     | Default connect behavior: `fastest` or `location`                                                                                                                                                                      |
| `defaultLocation`       | string |        —         | Preferred location (city, country, or ISO code)                                                                                                                                                                        |
| `ipStack`               | enum   |      `auto`      | Force `ipv4` or `ipv6` on connect                                                                                                                                                                                      |
| `autoRefreshLocations`  | bool   |      `true`      | Periodically refresh ranked server list                                                                                                                                                                                |
| `autoConnectOnStartup`  | bool   |     `false`      | Auto-connect when plugin / session starts                                                                                                                                                                              |
| `autoReconnectOnDrop`   | bool   |     `false`      | Auto-reconnect when the tunnel drops unexpectedly                                                                                                                                                                      |
| `showLocationInBar`     | bool   |      `true`      | Display connection text next to bar icon                                                                                                                                                                               |
| `bypassMultiRouteCheck` | bool   |     `false`      | Skip the pre-connect multi-default-route check (Settings → Advanced) if it false-positives on your setup                                                                                                               |
| `useSystemdService`     | bool   |     `false`      | Delegate connect/disconnect to the optional, separately installed `adguardvpn-dms-control` systemd helper                                                                                                              |
| `languageOverride`      | enum   |      `auto`      | UI language: `auto`, `en_US`, `pt_BR`, `es_ES`, `zh_CN`, `hi_IN`, `ar`, `bn_BD`, `fr_FR`, `de_DE`, `ja_JP`, `ru_RU`, `ko_KR`, `id_ID`, `tr_TR`, `vi_VN`, `it_IT`, `pl_PL`, `nl_NL`, `fa_IR`, `th_TH`, `ur_PK`, `ms_MY` |

---

## 🏗️ Project Structure

```text
adguardVPplugin/
├── plugin.json                 # Manifest & permissions
├── qmldir                      # QML singleton registration
├── AdGuardVpnWidget.qml        # Bar pill + popout UI
├── AdGuardVpnSettings.qml      # DMS settings screen
├── AdGuardVpnService.qml       # Singleton: polling, actions, state
├── AdGuardVpnParsers.js        # CLI output parsers (status, config, license, locations)
├── AdGuardVpnI18n.qml          # Localization singleton
├── i18n/
│   ├── en.js                   # English (fallback)
│   ├── pt_BR.js                # Português (Brasil)
│   ├── es_ES.js                # Espanol
│   ├── zh_CN.js                # Chinese (Simplified)
│   ├── hi_IN.js                # Hindi
│   ├── ar.js                   # Arabic
│   ├── bn_BD.js                # Bengali
│   ├── fr_FR.js                # French
│   ├── de_DE.js                # German
│   ├── ja_JP.js                # Japanese
│   ├── ru_RU.js                # Russian
│   ├── ko_KR.js                # Korean
│   ├── id_ID.js                # Indonesian
│   ├── tr_TR.js                # Turkish
│   ├── vi_VN.js                # Vietnamese
│   ├── it_IT.js                # Italian
│   ├── pl_PL.js                # Polish
│   ├── nl_NL.js                # Dutch
│   ├── fa_IR.js                # Persian
│   ├── th_TH.js                # Thai
│   ├── ur_PK.js                # Urdu
│   ├── ms_MY.js                # Malay
│   └── README.md               # Translation guide
├── scripts/
│   ├── run-tests.mjs           # All tests + coverage gate (npm test)
│   ├── test-parsers.mjs        # Parser unit tests (status/license/config/locations)
│   ├── test-shell.mjs          # Shell tests (preflight, log opener, systemd helper)
│   ├── check-i18n-keys.mjs     # i18n parity + keys used by the QML sources
│   ├── check-dms-api.mjs       # DMS API the plugin depends on vs. a real DMS tree
│   ├── lint-markdown.sh        # Markdown linter
│   ├── lint-shell.sh           # ShellCheck
│   ├── validate-qml.sh         # QML syntax validator (Qt 6 qmlformat)
│   └── adguardvpn-dms-control  # Optional systemd lifecycle helper
├── tests/
│   ├── qml/                    # Qt Quick Test suites (Service, Widget, Settings, I18n)
│   └── mocks/                  # Test doubles of the DMS QML modules
├── docs/
│   ├── ARCHITECTURE.md         # Component design & data flow
│   ├── COMMANDS.md             # CLI command mapping
│   ├── TESTING.md              # Test layers, coverage gate, how to add a test
│   ├── RELEASE_CHECKLIST.md    # Release process
│   └── releases/               # Per-version release notes
├── CHANGELOG.md
├── CONTRIBUTING.md
└── LICENSE                     # MIT
```

For detailed architecture and data flow, see [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md).
For the CLI command map, see [docs/COMMANDS.md](./docs/COMMANDS.md).

---

## 🔒 Security & Permissions

The plugin **only** executes local CLI commands through the DMS process API.
No credentials are stored — secrets live in `adguardvpn-cli`'s own config.
Network traffic is entirely managed by the CLI itself.

| Permission       | Purpose                           |
| ---------------- | --------------------------------- |
| `settings_read`  | Load plugin settings              |
| `settings_write` | Persist plugin settings           |
| `process`        | Execute `adguardvpn-cli` commands |

---

## 🔍 Troubleshooting

<details>
<summary><strong>adguardvpn-cli unavailable</strong></summary>

Verify the binary is accessible:

```bash
adguardvpn-cli --version
```

If using a custom path, update it in plugin settings (`adguardBinary`).

</details>

<details>
<summary><strong>Auth / session issues</strong></summary>

Authenticate interactively, then refresh in the widget:

```bash
adguardvpn-cli login
```

</details>

<details>
<summary><strong>Location connect errors (city / country / ISO not found)</strong></summary>

- Hit **Refresh** in the widget to update the location list.
- Prefer the visible **city, country** label from the list, or an ISO code when you want the CLI to choose within a country.
- If a saved preferred location is stale, update it in settings.

</details>

<details>
<summary><strong>"Multiple default routes are active" when connecting in TUN mode</strong></summary>

Two network interfaces hold a default route with the same metric (for example
Ethernet and Wi-Fi). Disconnect one of them, or, if the check is a false
positive on your setup, enable **Settings → Advanced → Bypass Multi-Route Check**.

</details>

<details>
<summary><strong>Connect does nothing with the systemd helper enabled</strong></summary>

The plugin calls the helper with `sudo -n`, so it fails instead of prompting.
Check that the sudoers rule covers the exact path and that the helper is the
current version:

```bash
sudo -n /usr/local/sbin/adguardvpn-dms-control status
```

</details>

<details>
<summary><strong>Plugin not loading</strong></summary>

```bash
dms ipc plugins status  adguardVPplugin
dms ipc plugins reload  adguardVPplugin
```

</details>

---

## 💻 Development

Follow the [DMS plugin development guide](https://duxlabs.dev/docs/dankmaterialshell/plugin-development).

Recommended loop:

```bash
# edit code…
dms ipc plugins reload adguardVPplugin
```

Quality checks before committing:

```bash
npm ci --ignore-scripts   # once: pinned lint tooling
npm run check             # everything CI runs: i18n, Markdown, QML, shell lint, tests + coverage
npm test                  # tests + coverage gate only
npm run check:dms-api     # test doubles vs. the running DankMaterialShell
```

Requires Node.js >= 24.15 and the Qt 6 declarative tools (`qmlformat`, `qmltestrunner`). See [docs/TESTING.md](./docs/TESTING.md).

---

## 🌐 Localization

This plugin is now officially **multilang** and ships with:

- **Full locales:** English, Português (Brasil)
- **Full locales (previously extended with English fallback):**
  Español, 中文 (简体), हिन्दी, العربية, বাংলা, Français, Deutsch, 日本語, Русский, 한국어,
  Indonesia, Türkçe, Tiếng Việt, Italiano, Polski, Nederlands, فارسی, ไทย, اردو, Bahasa Melayu

Every shipped locale is now fully translated (all 179 message keys). Untranslated
strings, if any are added later, fall back to English.

Adding or extending locales is straightforward — see [i18n/README.md](./i18n/README.md).

---

## 🤝 Contributing

See [CONTRIBUTING.md](./CONTRIBUTING.md) for workflow, quality checks, and release process.

---

## 📦 Publishing

Follow the [Release Checklist](./docs/RELEASE_CHECKLIST.md), then:

```bash
git tag vX.Y.Z
git push origin main --tags
```

The plugin is listed in the [DMS plugin registry](https://plugins.duxlabs.dev/); update its entry in [duxlabs-dev/dux-plugin-registry](https://github.com/duxlabs-dev/dux-plugin-registry) when the manifest metadata changes.

---

## 📄 License

[MIT](./LICENSE) — Bernardo Gomes

---

## Português (Brasil)

> Controle, monitore e configure o **AdGuard VPN** pela barra e pela Central de Controle do DankMaterialShell (Dux Modular Shell) — sem precisar abrir o terminal.

### Recursos

| Categoria | O que você recebe |
| --- | --- |
| **Monitoramento ao vivo** | Status, conta, interface do túnel, endpoint SOCKS e localizações ranqueadas em tempo real |
| **Integração com o shell** | Pill na barra (clique direito liga/desliga a VPN) e tile na Central de Controle, seguindo o tema da sua barra |
| **Ações em um clique** | Conectar / Desconectar / Mais rápida / Conectar por localização — Enter no campo também conecta |
| **Configuração em runtime** | Modo (TUN / SOCKS), Protocolo (Auto / HTTP2 / QUIC), canal de atualização e DNS upstream |
| **Ferramentas de localização** | Busca, filtro, favoritos fixados no topo e paginação "mostrar mais" |
| **Resiliência** | Auto-conectar ao iniciar, auto-reconectar com backoff em 3 etapas e preflight de conexão |
| **Diagnóstico** | Último comando, visualizador do log do túnel e banner de login com comando copiável |
| **Acessibilidade** | Navegação completa por teclado (Tab + Enter/Espaço) com foco visível e roles Accessible |
| **Multilíngue** | 22 idiomas totalmente traduzidos (EN, PT-BR + 20 locales adicionais) |
| **Testado de ponta a ponta** | Parsers, Service, Widget, Settings, i18n e scripts shell testados no CI com gate de cobertura |

### Requisitos

| Dependência | Versão |
| --- | --- |
| DankMaterialShell | `>= 2.0.0` |
| `adguardvpn-cli` | Qualquer versão recente; veja o guia oficial de instalação |
| Conta AdGuard | Sessão iniciada com `adguardvpn-cli login` |

### Instalação

Pelo registro de plugins (recomendado):

```bash
dms plugins install adguardVPplugin
```

Ou clone manualmente:

```bash
git clone https://github.com/bernardopg/dms-adguard-vpn-plugin.git \
  ~/.config/dms/plugins/adguardVPplugin
```

Ative em **Configurações → Plugins** (ou `dms ipc plugins enable adguardVPplugin`). Depois:

- **Barra:** em **Configurações → Barra**, edite o layout de widgets e adicione **AdGuard VPN** a uma seção.
- **Central de Controle (opcional):** abra a Central de Controle, entre no modo de edição e adicione o tile **AdGuard VPN**.

| Onde | Ação | Resultado |
| --- | --- | --- |
| Pill da barra | Clique esquerdo | Abre o popout (status, localizações, configuração) |
| Pill da barra | Clique direito | Conecta / desconecta com a estratégia padrão |
| Tile da Central de Controle | Clique no ícone | Conecta / desconecta |
| Popout | `Tab`, `Enter`, `Espaço` | Todo botão, linha de localização e estrela de favorito funciona pelo teclado |

#### Túnel gerenciado por systemd (opcional)

Por padrão o plugin chama o `adguardvpn-cli` direto e funciona sem nenhum
serviço extra. Configurações avançadas podem ativar `useSystemdService: true` e
fornecer `/usr/local/sbin/adguardvpn-dms-control`; nesse modo, conectar e
desconectar delegam o túnel persistente a um serviço systemd de root em vez de
deixá-lo no cgroup do DMS. Há uma implementação de referência em
[`scripts/adguardvpn-dms-control`](./scripts/adguardvpn-dms-control):

```bash
sudo install -m 755 -o root -g root \
  scripts/adguardvpn-dms-control /usr/local/sbin/adguardvpn-dms-control
```

Depois conceda ao usuário do desktop uma regra `NOPASSWD` no sudoers para esse
caminho exato — o plugin sempre chama por `sudo -n`, então um prompt
interativo faz a ação falhar em silêncio.

> **Vai escrever seu próprio helper?** Faça `connect-fastest` e
> `connect-location` serem **idempotentes**. O `systemctl restart` derruba o
> túnel por alguns segundos: o NetworkManager marca a interface como
> `unmanaged`, o systemd-resolved troca de servidor DNS e toda conexão em curso
> morre junto — downloads, SSH, sessões HTTP longas. Um helper que reinicia
> incondicionalmente transforma um clique que não muda nada ("conectar na
> localização em que já estou") numa queda de rede real. A implementação de
> referência sai com `0` sem reiniciar quando a unit já está ativa e
> `/var/lib/adguardvpn-dms/location` já corresponde ao destino pedido;
> `--force` restaura o comportamento incondicional para reescolher servidor de
> propósito.

### Configurações

Todas as configurações ficam na tela de settings do plugin no DMS.

| Configuração | Tipo | Padrão | Descrição |
| --- | --- | --- | --- |
| `adguardBinary` | string | `adguardvpn-cli` | Nome do binário ou caminho absoluto do CLI |
| `refreshIntervalSec` | int | `8` | Intervalo de polling de status (5–120 s) |
| `locationsCount` | int | `20` | Quantidade de localizações carregadas (5–100) |
| `connectStrategy` | enum | `fastest` | Estratégia padrão: `fastest` ou `location` |
| `defaultLocation` | string | — | Localização preferida: cidade, país ou ISO |
| `ipStack` | enum | `auto` | Forçar IPv4 ou IPv6 nas conexões |
| `autoRefreshLocations` | bool | `true` | Atualizar lista de localizações periodicamente |
| `autoConnectOnStartup` | bool | `false` | Conectar automaticamente ao iniciar plugin/sessão |
| `autoReconnectOnDrop` | bool | `false` | Reconectar se o túnel cair inesperadamente |
| `showLocationInBar` | bool | `true` | Mostrar texto/localização ao lado do ícone |
| `bypassMultiRouteCheck` | bool | `false` | Pular a checagem de múltiplas rotas padrão antes de conectar (Configurações → Avançado) em setups com falso positivo |
| `useSystemdService` | bool | `false` | Delegar conexão/desconexão ao helper systemd opcional `adguardvpn-dms-control`, instalado separadamente |
| `languageOverride` | enum | `auto` | Idioma da UI; `auto` segue o locale do sistema |

### Segurança e permissões

O plugin executa apenas comandos locais pelo processo do DMS. Credenciais não são armazenadas pelo plugin; elas ficam no próprio `adguardvpn-cli`.

| Permissão | Finalidade |
| --- | --- |
| `settings_read` | Ler configurações do plugin |
| `settings_write` | Persistir configurações do plugin |
| `process` | Executar comandos locais do `adguardvpn-cli` |

### Solução de problemas

Se o CLI aparecer como indisponível, verifique:

```bash
adguardvpn-cli --version
```

Se usa caminho customizado, atualize `adguardBinary` nas configurações. Para problemas de sessão, rode `adguardvpn-cli login`. Para erros de localização, atualize a lista no widget e prefira o rótulo visível `cidade, país`; use ISO quando quiser deixar o CLI escolher dentro do país.

Se aparecer "Múltiplas rotas padrão ativas" ao conectar em TUN, duas interfaces têm rota padrão com a mesma métrica (por exemplo Ethernet e Wi-Fi): desconecte uma delas ou, se for falso positivo, ative **Configurações → Avançado → Ignorar Verificação de Múltiplas Rotas**. Com o helper systemd ativo, se conectar não fizer nada, confira a regra do sudoers com `sudo -n /usr/local/sbin/adguardvpn-dms-control status`.

### Desenvolvimento

Loop recomendado:

```bash
dms ipc plugins reload adguardVPplugin
```

Checks antes de commitar:

```bash
npm ci --ignore-scripts   # uma vez: ferramentas de lint fixadas
npm run check             # tudo que o CI roda: i18n, Markdown, QML, lint de shell, testes + cobertura
npm test                  # só testes + gate de cobertura
npm run check:dms-api     # dublês de teste vs. o DankMaterialShell em execução
```

Requer Node.js >= 24.15 e as ferramentas declarativas do Qt 6 (`qmlformat`, `qmltestrunner`). Veja [docs/TESTING.md](./docs/TESTING.md).

### Licença

[MIT](./LICENSE) — Bernardo Gomes
