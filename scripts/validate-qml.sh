#!/usr/bin/env bash
set -euo pipefail

# EN: Syntax-checks every QML file with the Qt 6 `qmlformat`.
#     Locally a missing formatter is a warning; in CI (CI=true) it is an error,
#     so the check can never pass by silently doing nothing.
# PT-BR: Valida a sintaxe de todos os arquivos QML com o `qmlformat` do Qt 6.
#     Localmente, a falta do formatador é um aviso; no CI (CI=true) é um erro,
#     para que o check nunca passe sem ter feito nada.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! QML_FMT="$("$here/lib/qt6-tool.sh" qmlformat)"; then
  echo "WARNING: Qt 6 qmlformat not found." >&2
  echo "         Arch: qt6-declarative · Debian/Ubuntu: qt6-declarative-dev-tools" >&2
  if [[ "${CI:-}" == "true" ]]; then
    echo "ERROR: QML validation is mandatory in CI." >&2
    exit 1
  fi
  echo "         Skipping QML validation."
  exit 0
fi

mapfile -t qml_files < <(find . -type f -name "*.qml" -not -path "./node_modules/*" -not -path "./.git/*" | sort)

if [[ ${#qml_files[@]} -eq 0 ]]; then
  echo "No QML files found."
  exit 0
fi

for file in "${qml_files[@]}"; do
  "$QML_FMT" "$file" >/dev/null
done

echo "QML syntax validation passed for ${#qml_files[@]} file(s) (via $QML_FMT, $("$QML_FMT" --version))."
