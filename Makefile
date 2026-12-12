# 開発用の入口。`make help` で一覧。
#
# 注意: `lake` は elan が管理する（~/.elan/bin）。PATH に無い場合は
#       `source ~/.elan/env` するかログインシェルから実行する。
SHELL := /bin/bash

LEAN_DIR := $(CURDIR)/lean
PY_DIR := $(CURDIR)/python

.PHONY: help setup lean-build lean-test py-sync py-lint py-type py-test py-check check clean

help:
	@echo "setup      : Lean をビルドし、Python の依存を同期する"
	@echo "lean-build : cd lean && lake build"
	@echo "lean-test  : Lean 単体の自己テスト (lake exe lean-trial-test)"
	@echo "py-sync    : cd python && uv sync"
	@echo "py-lint    : ruff check + ruff format --check"
	@echo "py-type    : mypy (strict)"
	@echo "py-test    : pytest"
	@echo "py-check   : py-lint + py-type + py-test"
	@echo "check      : scripts/check.sh（Lean + Python の全チェック）"
	@echo "clean      : .lake と Python のキャッシュを削除"

setup: lean-build py-sync

lean-build:
	cd $(LEAN_DIR) && lake build

lean-test: lean-build
	cd $(LEAN_DIR) && lake exe lean-trial-test

py-sync:
	cd $(PY_DIR) && uv sync

py-lint:
	cd $(PY_DIR) && uv run ruff check . && uv run ruff format --check .

py-type:
	cd $(PY_DIR) && uv run mypy

py-test:
	cd $(PY_DIR) && uv run pytest

py-check: py-lint py-type py-test

check:
	./scripts/check.sh

clean:
	rm -rf $(LEAN_DIR)/.lake
	rm -rf $(PY_DIR)/.venv $(PY_DIR)/.pytest_cache $(PY_DIR)/.mypy_cache $(PY_DIR)/.ruff_cache
