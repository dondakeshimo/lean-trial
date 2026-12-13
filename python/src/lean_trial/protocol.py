"""Lean と Python の唯一の結合点（JSON Lines プロトコル）。

仕様は `docs/spec/protocol.md`。Lean 側の対応実装は
`lean/LeanTrial/Model/Basic.lean`（意味論）と
`lean/LeanTrial/Bridge/JsonLines.lean`（境界面）。
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Final, Literal, cast

#: JSON として表現できる値。厳密に型付けすると実装が重くなるため `Any` とする。
type JsonValue = Any

#: モデルが返せるエラー種別。Lean 側 `LeanTrial.ErrorCode` と同じ値を保つ。
type ErrorCode = Literal["invalidInput", "unimplemented", "internal"]

ERROR_CODES: Final[frozenset[str]] = frozenset(("invalidInput", "unimplemented", "internal"))

#: プロトコル定数。
KIND_OK: Final = "ok"
KIND_ERROR: Final = "error"
FIELD_INPUT: Final = "input"
FIELD_KIND: Final = "kind"
FIELD_VALUE: Final = "value"
FIELD_CODE: Final = "code"
FIELD_MESSAGE: Final = "message"


class ProtocolError(ValueError):
    """ワイヤー表現が仕様から外れている。"""


@dataclass(frozen=True, slots=True)
class ErrorValue:
    """エラーは例外ではなく値として運ぶ（Cedar 方式）。"""

    code: ErrorCode
    message: str


@dataclass(frozen=True, slots=True)
class Ok:
    """モデル評価の成功。"""

    value: JsonValue


@dataclass(frozen=True, slots=True)
class Err:
    """モデル評価の失敗。"""

    error: ErrorValue


#: モデル評価の結果。
type Result = Ok | Err


def encode_request(value: JsonValue) -> dict[str, JsonValue]:
    """1 リクエストをワイヤー表現にする。"""
    return {FIELD_INPUT: value}


def decode_request(payload: object) -> JsonValue:
    """ワイヤー表現のリクエストから `input` を取り出す。"""
    if not isinstance(payload, dict):
        msg = f"request must be a JSON object, got {type(payload).__name__}"
        raise ProtocolError(msg)
    if FIELD_INPUT not in payload:
        msg = f"missing required field: {FIELD_INPUT}"
        raise ProtocolError(msg)
    return payload[FIELD_INPUT]


def encode_result(result: Result) -> dict[str, JsonValue]:
    """1 レスポンスをワイヤー表現にする。"""
    if isinstance(result, Ok):
        return {FIELD_KIND: KIND_OK, FIELD_VALUE: result.value}
    return {
        FIELD_KIND: KIND_ERROR,
        FIELD_CODE: result.error.code,
        FIELD_MESSAGE: result.error.message,
    }


def decode_result(payload: object) -> Result:
    """ワイヤー表現のレスポンスを `Result` に戻す。"""
    if not isinstance(payload, dict):
        msg = f"response must be a JSON object, got {type(payload).__name__}"
        raise ProtocolError(msg)

    kind = payload.get(FIELD_KIND)
    if kind == KIND_OK:
        if FIELD_VALUE not in payload:
            msg = f"ok response is missing field: {FIELD_VALUE}"
            raise ProtocolError(msg)
        return Ok(payload[FIELD_VALUE])
    if kind == KIND_ERROR:
        code = payload.get(FIELD_CODE)
        message = payload.get(FIELD_MESSAGE)
        if not isinstance(code, str) or code not in ERROR_CODES:
            msg = f"unknown or missing error code: {code!r}"
            raise ProtocolError(msg)
        if not isinstance(message, str):
            msg = "error response requires a string 'message'"
            raise ProtocolError(msg)
        return Err(ErrorValue(code=cast("ErrorCode", code), message=message))

    msg = f"unknown or missing response kind: {kind!r}"
    raise ProtocolError(msg)
