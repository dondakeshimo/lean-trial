"""Lean 実行ファイルとの統合テスト（差分テスト）。

`mise run lean-build`（または `cd lean && lake build`）を先に実行しておく必要がある。
未ビルドの場合はスキップする。
"""

from __future__ import annotations

import shutil

import pytest

from lean_trial import lean_cli, model
from lean_trial.corpus import CORPUS_HEATER, load_corpus
from lean_trial.differential import compare, format_report

pytestmark = pytest.mark.integration


def _require_lean() -> None:
    if shutil.which("lake") is None:
        pytest.skip("lake not found in PATH")
    if not lean_cli.LEAN_EXE.exists():
        pytest.skip(f"{lean_cli.LEAN_EXE} not built; run `mise run lean-build`")


def test_lean_matches_python_on_corpus() -> None:
    """コーパス全件で Lean と Python の出力が一致する。"""
    _require_lean()
    inputs = load_corpus(CORPUS_HEATER)
    mismatches = compare(lean_cli.run(inputs), [model.evaluate(value) for value in inputs])
    assert not mismatches, format_report(mismatches)


def test_lean_batches() -> None:
    """1 プロセスで複数ケースを処理し、順序を保つ。"""
    _require_lean()
    inputs = load_corpus(CORPUS_HEATER)[:5]
    results = lean_cli.run(inputs)
    assert results == [model.evaluate(value) for value in inputs]


def test_lean_matches_python_on_schema_errors() -> None:
    """スキーマ違反の `message` 文言まで一致する。"""
    _require_lean()
    inputs: list[object] = [{}, {"spec": 1, "state": {}}, "x", 1, None]
    assert lean_cli.run(inputs) == [model.evaluate(value) for value in inputs]
