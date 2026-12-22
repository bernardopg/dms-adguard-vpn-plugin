# Release Checklist

Step-by-step process for publishing a new plugin version. Ensures consistency across manifest, changelog, and release notes.

> **Language / Idioma:** English is primary. Portuguese (Brazil) translation follows the English checklist.

---

## 1. Bump Version

- [ ] Choose the new [semantic version](https://semver.org/) (e.g., `1.2.0`).
- [ ] Update `"version"` in `plugin.json`.
- [ ] Verify `"requires_dms"` still matches the features used.

## 2. Update Release Docs

- [ ] Move `[Unreleased]` entries in `CHANGELOG.md` into a new `## [x.y.z] — YYYY-MM-DD` section.
- [ ] Create `docs/releases/vX.Y.Z.md` with highlights and compatibility notes.
- [ ] Cross-check consistency:

  | Source | Field | Must match |
  | --- | --- | --- |
  | `plugin.json` | `version` | `x.y.z` |
  | `CHANGELOG.md` | section heading | `[x.y.z] — date` |
  | `docs/releases/` | filename | `vX.Y.Z.md` |

## 3. Run Quality Checks

```bash
npm run check           # i18n, Markdown, QML, shell lint, tests + coverage gate
npm run check:dms-api   # test doubles vs. the running DankMaterialShell
```

- [ ] Both pass with no errors.

## 4. Manual Validation

```bash
dms ipc plugins reload adguardVPplugin
dms ipc plugins status adguardVPplugin
```

Verify in the widget/popout:

- [ ] Connect / Disconnect works.
- [ ] Connect by location (fastest + specific) works.
- [ ] Status, config, and license refresh correctly.
- [ ] Favorites, search, auto-connect behave as expected.
- [ ] No critical errors in the main flow.

## 5. Commit & Tag

```bash
git add -A
git commit -m "release: vX.Y.Z"
git tag vX.Y.Z
git push origin main --tags
```

## 6. Publish

Pushing the tag starts the **Release** workflow: it checks that the tag matches `plugin.json`, the `CHANGELOG.md` section and `docs/releases/vX.Y.Z.md` (`node scripts/check-release.mjs vX.Y.Z`), runs the whole Quality pipeline on the tagged commit, and only then creates the GitHub release from the notes file (title = its first heading).

- [ ] The Release workflow is green and the GitHub release exists.
- [ ] If the manifest metadata changed (capabilities, description, `requires_dms`), update `plugins/bernardopg-adguard-vpn.json` in the registry.
- [ ] Open/update the registry submission PR at [duxlabs-dev/dux-plugin-registry](https://github.com/duxlabs-dev/dux-plugin-registry) with the new version.
- [ ] Confirm the registry CI validates the updated `plugin.json`.

---

## Português (Brasil)

Processo para publicar uma nova versão do plugin mantendo manifest, changelog e release notes consistentes.

### 1. Atualizar versão

- [ ] Escolha a nova versão semântica, como `1.2.0`.
- [ ] Atualize `"version"` em `plugin.json`.
- [ ] Verifique se `"requires_dms"` ainda corresponde aos recursos usados.

### 2. Atualizar documentação de release

- [ ] Mova entradas de `[Unreleased]` no `CHANGELOG.md` para uma nova seção `## [x.y.z] — YYYY-MM-DD`.
- [ ] Crie `docs/releases/vX.Y.Z.md` com destaques e notas de compatibilidade.
- [ ] Confirme que `plugin.json`, `CHANGELOG.md` e `docs/releases/` apontam para a mesma versão.

### 3. Rodar checks de qualidade

```bash
npm run check           # i18n, Markdown, QML, lint de shell, testes + gate de cobertura
npm run check:dms-api   # dublês de teste vs. o DankMaterialShell em execução
```

- [ ] Os dois passam sem erro.

### 4. Validação manual

```bash
dms ipc plugins reload adguardVPplugin
dms ipc plugins status adguardVPplugin
```

Verifique no widget/popout:

- [ ] Conectar / Desconectar funciona.
- [ ] Conectar pela localização mais rápida e por localização específica funciona.
- [ ] Status, configuração e licença atualizam corretamente.
- [ ] Favoritos, busca e automações funcionam como esperado.
- [ ] Não há erro crítico no fluxo principal.

### 5. Commit e tag

```bash
git add -A
git commit -m "release: vX.Y.Z"
git tag vX.Y.Z
git push origin main --tags
```

### 6. Publicação

O push da tag dispara o workflow **Release**: ele confere que a tag bate com `plugin.json`, com a seção do `CHANGELOG.md` e com `docs/releases/vX.Y.Z.md` (`node scripts/check-release.mjs vX.Y.Z`), roda o pipeline Quality inteiro no commit da tag e só então cria o release no GitHub a partir do arquivo de notas (título = primeiro heading).

- [ ] O workflow Release está verde e o release existe no GitHub.
- [ ] Se os metadados do manifesto mudaram (capabilities, descrição, `requires_dms`), atualize `plugins/bernardopg-adguard-vpn.json` no registro.
- [ ] Abra ou atualize o PR de submissão no registro [duxlabs-dev/dux-plugin-registry](https://github.com/duxlabs-dev/dux-plugin-registry).
- [ ] Confirme que o CI do registro valida o `plugin.json` atualizado.
