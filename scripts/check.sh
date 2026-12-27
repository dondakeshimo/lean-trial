#!/usr/bin/env bash
# Lean と Python の全チェックを順に実行する（`mise run check` の中身）。
#
# - 途中で失敗したら止める（fail fast）
# - 並列にすると出力が混ざるので、意図的に順番に回す
# - 個々のコマンドは mise.toml のタスクが持つ。ここは順序と見出しだけ
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> toolchain: elan の初期化"
mise run elan-setup
echo "    lean $(tr -d '\n' < lean/lean-toolchain)"

echo "==> Lean: build"
mise run lean-build

echo "==> Lean: self test"
mise run lean-test

echo "==> Lean: no sorry / axiom / native_decide"
if grep -rnE --exclude-dir=.lake '\bsorry\b|\bnative_decide\b|^[[:space:]]*axiom ' lean --include='*.lean'; then
  echo "    forbidden proof hole found (sorry / axiom / native_decide)"
  exit 1
fi

echo "==> Python: ruff"
mise run py-lint

echo "==> Python: mypy"
mise run py-type

echo "==> Python: pytest"
mise run py-test

echo "OK"
