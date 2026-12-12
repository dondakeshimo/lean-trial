"""Lean と Python の出力を突き合わせる（差分テストの中核）。

ドメイン非依存なので、モデルの中身が決まる前から用意できる。
"""

from __future__ import annotations

import json
from collections.abc import Sequence
from dataclasses import dataclass

from lean_trial.json_equal import json_equal
from lean_trial.protocol import Err, Ok, Result


@dataclass(frozen=True, slots=True)
class Mismatch:
    """1 ケースの不一致。片側だけ結果が無い場合は `None` が入る。"""

    index: int
    reason: str
    lean: Result | None
    python: Result | None


def _render(result: Result | None) -> str:
    if result is None:
        return "<no result>"
    if isinstance(result, Ok):
        return f"ok {json.dumps(result.value, ensure_ascii=False, sort_keys=True)}"
    return f"error {result.error.code}: {result.error.message}"


def compare(lean: Sequence[Result], python: Sequence[Result]) -> list[Mismatch]:
    """同じ入力列に対する 2 つの結果列を比較する。

    正常系・異常系のどちらも値として比較する（Cedar 方式）。
    エラーの `message` 文言まで一致を要求する。
    """
    mismatches: list[Mismatch] = []
    for index in range(max(len(lean), len(python))):
        left = lean[index] if index < len(lean) else None
        right = python[index] if index < len(python) else None

        if left is None:
            mismatches.append(Mismatch(index, "missing lean result", left, right))
            continue
        if right is None:
            mismatches.append(Mismatch(index, "missing python result", left, right))
            continue
        if isinstance(left, Ok) and isinstance(right, Ok):
            if not json_equal(left.value, right.value):
                mismatches.append(Mismatch(index, "value differs", left, right))
            continue
        if isinstance(left, Err) and isinstance(right, Err):
            if not json_equal(left.error.code, right.error.code):
                mismatches.append(Mismatch(index, "error code differs", left, right))
            elif not json_equal(left.error.message, right.error.message):
                mismatches.append(Mismatch(index, "error message differs", left, right))
            continue
        mismatches.append(Mismatch(index, "result kind differs", left, right))
    return mismatches


def format_report(mismatches: Sequence[Mismatch], *, limit: int = 20) -> str:
    """人が読む形のレポート。"""
    if not mismatches:
        return "no mismatches"
    shown = mismatches[:limit]
    lines = [f"{len(mismatches)} mismatch(es), showing {len(shown)}:"]
    for mismatch in shown:
        lines.append(f"  case {mismatch.index}: {mismatch.reason}")
        lines.append(f"    lean  : {_render(mismatch.lean)}")
        lines.append(f"    python: {_render(mismatch.python)}")
    return "\n".join(lines)
