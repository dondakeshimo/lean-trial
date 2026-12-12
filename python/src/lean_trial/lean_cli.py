"""Lean 実行ファイルをバッチで駆動する。

1 ケースごとにプロセスを起動すると overhead が積むため、
JSON Lines をまとめて流し、まとめて受け取る。
"""

from __future__ import annotations

import json
import subprocess
from collections.abc import Iterable, Sequence
from pathlib import Path

from lean_trial.protocol import (
    JsonValue,
    ProtocolError,
    Result,
    decode_result,
    encode_request,
)

#: リポジトリのルート（`python/src/lean_trial/lean_cli.py` から 3 つ上）。
REPO_ROOT: Path = Path(__file__).resolve().parents[3]

#: Lean パッケージのディレクトリ。
LEAN_DIR: Path = REPO_ROOT / "lean"

#: Lake が吐く実行ファイル。
LEAN_EXE: Path = LEAN_DIR / ".lake" / "build" / "bin" / "lean-trial"

#: 既定の起動コマンド。
DEFAULT_COMMAND: tuple[str, ...] = ("lake", "exe", "lean-trial")


class LeanRunError(RuntimeError):
    """Lean 実行ファイルの起動・応答数がおかしい。"""


def run(
    requests: Iterable[JsonValue],
    *,
    command: Sequence[str] = DEFAULT_COMMAND,
    cwd: Path = LEAN_DIR,
    timeout: float = 600.0,
) -> list[Result]:
    """リクエスト群を 1 プロセスで評価し、結果を順番どおり返す。"""
    lines = [json.dumps(encode_request(value), ensure_ascii=False) for value in requests]
    stdin = "".join(f"{line}\n" for line in lines)

    completed = subprocess.run(
        list(command),
        cwd=cwd,
        input=stdin,
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False,
    )
    if completed.returncode != 0:
        msg = (
            f"lean-trial failed with exit code {completed.returncode}\n"
            f"--- stderr ---\n{completed.stderr}"
        )
        raise LeanRunError(msg)

    out_lines = [line for line in completed.stdout.splitlines() if line.strip()]
    if len(out_lines) != len(lines):
        msg = f"expected {len(lines)} responses, got {len(out_lines)}"
        raise LeanRunError(msg)

    return [decode_result(json.loads(line)) for line in out_lines]


def run_one(
    value: JsonValue,
    *,
    command: Sequence[str] = DEFAULT_COMMAND,
    cwd: Path = LEAN_DIR,
    timeout: float = 600.0,
) -> Result:
    """1 ケースだけ評価する（テスト用の便利関数）。"""
    return run([value], command=command, cwd=cwd, timeout=timeout)[0]


__all__ = [
    "DEFAULT_COMMAND",
    "LEAN_DIR",
    "LEAN_EXE",
    "REPO_ROOT",
    "LeanRunError",
    "ProtocolError",
    "run",
    "run_one",
]
