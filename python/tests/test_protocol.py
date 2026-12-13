"""`docs/spec/protocol.md` のワイヤー表現のテスト。"""

from __future__ import annotations

import pytest

from lean_trial.protocol import (
    Err,
    ErrorValue,
    Ok,
    ProtocolError,
    decode_request,
    decode_result,
    encode_request,
    encode_result,
)


def test_request_roundtrip() -> None:
    wire = encode_request({"a": 1})
    assert wire == {"input": {"a": 1}}
    assert decode_request(wire) == {"a": 1}


@pytest.mark.parametrize("payload", [[], "x", 1, None])
def test_decode_request_rejects_non_object(payload: object) -> None:
    with pytest.raises(ProtocolError):
        decode_request(payload)


def test_decode_request_requires_input() -> None:
    with pytest.raises(ProtocolError):
        decode_request({"other": 1})


def test_ok_roundtrip() -> None:
    result = Ok({"a": [1, 2]})
    wire = encode_result(result)
    assert wire == {"kind": "ok", "value": {"a": [1, 2]}}
    assert decode_result(wire) == result


def test_err_roundtrip() -> None:
    result = Err(ErrorValue(code="invalidInput", message="missing required field: input"))
    wire = encode_result(result)
    assert wire == {
        "kind": "error",
        "code": "invalidInput",
        "message": "missing required field: input",
    }
    assert decode_result(wire) == result


@pytest.mark.parametrize(
    "payload",
    [
        {"kind": "ok"},
        {"kind": "nope", "value": 1},
        {"kind": "error", "message": "x"},
        {"kind": "error", "code": "nope", "message": "x"},
        {"kind": "error", "code": "invalidInput"},
        "not an object",
    ],
)
def test_decode_result_rejects_malformed(payload: object) -> None:
    with pytest.raises(ProtocolError):
        decode_result(payload)
