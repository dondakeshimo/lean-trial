"""Python 側のモデル実装。

Lean 側 `LeanTrial.evaluate`（`lean/LeanTrial/Model/Basic.lean`）と同じ意味論を持つ。
差分テストはこの 2 つの出力を突き合わせる。
"""

from __future__ import annotations

from lean_trial.protocol import JsonValue, Ok, Result


def evaluate(value: JsonValue) -> Result:
    """入力を評価する。

    ドメイン未決定のため現時点では恒等関数（Lean 側と同じ仮実装）。
    ドメインが決まったらこの関数だけを差し替える。
    """
    # TODO(domain): ドメイン決定後、実際の意味論に置き換える。
    return Ok(value)
