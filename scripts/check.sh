#!/usr/bin/env bash
# Lean と Python の全チェックを順に実行する。
# `make check` はこのスクリプトを呼ぶだけ。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "==> Lean: build"
(cd "$ROOT/lean" && lake build)

echo "==> Lean: self test"
(cd "$ROOT/lean" && lake exe lean-trial-test)

echo "==> Python: ruff"
(cd "$ROOT/python" && uv run --quiet ruff check . && uv run --quiet ruff format --check .)

echo "==> Python: mypy"
(cd "$ROOT/python" && uv run --quiet mypy)

echo "==> Python: pytest (include differential tests)"
(cd "$ROOT/python" && uv run --quiet pytest)

echo "OK"
