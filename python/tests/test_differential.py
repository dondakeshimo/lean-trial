"""差分テスト用の比較器のテスト（ドメイン非依存）。"""

from __future__ import annotations

import pytest

from lean_trial.differential import Mismatch, compare, format_report
from lean_trial.json_equal import json_equal
from lean_trial.protocol import Err, ErrorValue, Ok


def test_compare_ignores_key_order() -> None:
    assert compare([Ok({"a": 1, "b": 2})], [Ok({"b": 2, "a": 1})]) == []


def test_compare_reports_value_difference() -> None:
    mismatches = compare([Ok(1)], [Ok(2)])
    assert len(mismatches) == 1
    assert mismatches[0].reason == "value differs"


def test_compare_reports_error_code_difference() -> None:
    lean = [Err(ErrorValue(code="invalidInput", message="x"))]
    python = [Err(ErrorValue(code="internal", message="x"))]
    mismatches = compare(lean, python)
    assert [m.reason for m in mismatches] == ["error code differs"]


def test_compare_reports_error_message_difference() -> None:
    lean = [Err(ErrorValue(code="internal", message="a"))]
    python = [Err(ErrorValue(code="internal", message="b"))]
    mismatches = compare(lean, python)
    assert [m.reason for m in mismatches] == ["error message differs"]


def test_compare_reports_kind_difference() -> None:
    mismatches = compare([Ok(1)], [Err(ErrorValue(code="internal", message="boom"))])
    assert [m.reason for m in mismatches] == ["result kind differs"]


def test_compare_reports_length_differences() -> None:
    mismatches = compare([Ok(1)], [])
    assert [m.reason for m in mismatches] == ["missing python result"]

    mismatches = compare([], [Ok(1)])
    assert [m.reason for m in mismatches] == ["missing lean result"]


@pytest.mark.parametrize(
    ("a", "b", "expected"),
    [
        (True, 1, False),
        (1, 1.0, True),
        (1, 2, False),
        (None, None, True),
        (None, 0, False),
        ([1, 2], [1, 2], True),
        ([1, 2], [2, 1], False),
        ([1], [1, 2], False),
        ({"a": [1, {"b": None}]}, {"a": [1, {"b": None}]}, True),
        ({"a": 1}, {"a": 1, "b": 2}, False),
        ("1", 1, False),
    ],
)
def test_json_equal(a: object, b: object, expected: bool) -> None:
    assert json_equal(a, b) is expected


def test_format_report_without_mismatches() -> None:
    assert format_report([]) == "no mismatches"


def test_format_report_is_readable() -> None:
    report = format_report([Mismatch(0, "value differs", Ok(1), Ok(2))])
    assert "case 0: value differs" in report
    assert "lean  : ok 1" in report
    assert "python: ok 2" in report
