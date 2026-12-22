#!/usr/bin/env bash
set -euo pipefail

# EN: Lints every shell script the plugin ships with ShellCheck. Locally a
#     missing ShellCheck is a warning; in CI (CI=true) it is an error.
# PT-BR: Analisa com ShellCheck todo script shell distribuído pelo plugin.
#     Localmente, a falta do ShellCheck é um aviso; no CI (CI=true) é um erro.
if ! command -v shellcheck &>/dev/null; then
  echo "WARNING: shellcheck not found." >&2
  if [[ "${CI:-}" == "true" ]]; then
    echo "ERROR: shell lint is mandatory in CI." >&2
    exit 1
  fi
  echo "         Skipping shell lint."
  exit 0
fi

mapfile -t shell_files < <(
  {
    find scripts -type f -name "*.sh"
    echo scripts/adguardvpn-dms-control
  } | sort
)

shellcheck "${shell_files[@]}"
echo "Shell lint passed for ${#shell_files[@]} file(s) ($(shellcheck --version | sed -n 's/^version: //p'))."
