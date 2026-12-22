#!/usr/bin/env bash
# EN: Prints the path of a Qt 6 command-line tool (qmlformat, qmltestrunner, ...).
#     Distros that still ship Qt 5 put the Qt 5 binaries first in PATH under
#     the unversioned name, and those fail silently on Qt 6 QML — so the
#     unversioned name is only the last resort, and only when it is Qt 6.
# PT-BR: Imprime o caminho de uma ferramenta de linha de comando do Qt 6.
#     Distros que ainda trazem o Qt 5 colocam os binários do Qt 5 primeiro no
#     PATH com o nome sem versão, e eles falham em silêncio com QML do Qt 6 —
#     por isso o nome sem versão é o último recurso, e só quando for Qt 6.
# Usage: scripts/lib/qt6-tool.sh <tool>   (exit 1 when not found)
set -euo pipefail

tool="${1:?usage: qt6-tool.sh <tool>}"
candidates=()

if [[ -n "${QT6_BIN_DIR:-}" ]]; then
  candidates+=("$QT6_BIN_DIR/$tool")
fi

for query_tool in qmake6 qtpaths6; do
  if command -v "$query_tool" &>/dev/null; then
    for key in QT_INSTALL_BINS QT_HOST_BINS QT_INSTALL_LIBEXECS; do
      dir="$("$query_tool" -query "$key" 2>/dev/null || true)"
      [[ -n "$dir" ]] && candidates+=("$dir/$tool")
    done
  fi
done

candidates+=(
  "/usr/lib/qt6/bin/$tool"
  "/usr/lib/qt6/libexec/$tool"
  "/usr/lib64/qt6/bin/$tool"
  "/usr/lib64/qt6/libexec/$tool"
)

for candidate in "${candidates[@]}"; do
  if [[ -x "$candidate" ]]; then
    echo "$candidate"
    exit 0
  fi
done

for name in "${tool}6" "${tool}-qt6"; do
  if command -v "$name" &>/dev/null; then
    command -v "$name"
    exit 0
  fi
done

# Unversioned name: accept it only when the default Qt is Qt 6.
if command -v "$tool" &>/dev/null && command -v qmake &>/dev/null \
  && [[ "$(qmake -query QT_VERSION 2>/dev/null)" == 6.* ]]; then
  command -v "$tool"
  exit 0
fi

exit 1
