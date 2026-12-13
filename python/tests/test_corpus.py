"""共有コーパス（`corpus/`）の読み込みと、Python 側だけで閉じる検査。

Lean との突き合わせは `test_lean_cli.py`（`integration` マーカー）が行う。
"""

from __future__ import annotations

from pathlib import Path

import pytest

from lean_trial.corpus import CORPUS_HEATER, load_corpus
from lean_trial.model import evaluate
from lean_trial.protocol import Err, Ok


def test_corpus_exists() -> None:
    assert CORPUS_HEATER.exists()


def test_corpus_covers_both_kinds() -> None:
    """正常系と異常系の両方がコーパスに入っていること。"""
    results = [evaluate(value) for value in load_corpus(CORPUS_HEATER)]
    assert any(isinstance(result, Ok) and result.value["feasible"] for result in results)
    assert any(isinstance(result, Ok) and not result.value["feasible"] for result in results)
    assert any(isinstance(result, Err) for result in results)


@pytest.mark.parametrize("corpus", [CORPUS_HEATER], ids=["heater"])
def test_corpus_evaluates_without_exception(corpus: Path) -> None:
    """どのケースも例外を投げず、`Ok` か `Err` を返す。"""
    for value in load_corpus(corpus):
        result = evaluate(value)
        assert isinstance(result, Ok | Err)
