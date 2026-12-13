"""共有コーパス（`corpus/`）の読み込み。

コーパスは Lean と Python の両方に与える入力の列。1 行 = 1 `input`（JSON）。
形式（`corpus/` の持ち方）はまだ流動的なので、読み込みだけをここに集約する。
"""

from __future__ import annotations

import json
from pathlib import Path

from lean_trial.lean_cli import REPO_ROOT

#: コーパスの置き場所。
CORPUS_DIR: Path = REPO_ROOT / "corpus"

#: v1（給湯システム）のコーパス。
CORPUS_V1: Path = CORPUS_DIR / "v1_heater.jsonl"


def load_corpus(path: Path) -> list[object]:
    """JSONL を読んで `input` の列にする。空行は無視する。"""
    lines = path.read_text(encoding="utf-8").splitlines()
    return [json.loads(line) for line in lines if line.strip()]


__all__ = ["CORPUS_DIR", "CORPUS_V1", "load_corpus"]
