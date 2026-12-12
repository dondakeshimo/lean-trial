"""Lean 実行ファイルとの統合テスト。

`make lean-build`（または `cd lean && lake build`）を先に実行しておく必要がある。
未ビルドの場合はスキップする。
"""

from __future__ import annotations

import shutil

import pytest

from lean_trial import lean_cli, model
from lean_trial.differential import compare, format_report

pytestmark = pytest.mark.integration


def _require_lean() -> None:
    if shutil.which("lake") is None:
        pytest.skip("lake not found in PATH")
    if not lean_cli.LEAN_EXE.exists():
        pytest.skip(f"{lean_cli.LEAN_EXE} not built; run `make lean-build`")


def test_lean_returns_ok_for_input() -> None:
    _require_lean()
    assert lean_cli.run_one({"a": 1}) == model.evaluate({"a": 1})


def test_lean_batches() -> None:
    _require_lean()
    inputs = [1, "x", [1, 2], {"a": None}, True]
    assert lean_cli.run(inputs) == [model.evaluate(value) for value in inputs]


def test_lean_matches_python_on_corpus() -> None:
    _require_lean()
    inputs = [1, "x", {"a": 1}, [1, 2], None]
    mismatches = compare(lean_cli.run(inputs), [model.evaluate(value) for value in inputs])
    assert not mismatches, format_report(mismatches)
