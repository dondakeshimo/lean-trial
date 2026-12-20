"""検証器の意味論の単体テスト（`docs/spec/protocol.md`）。

`evaluate` の出力を**固定値で**検査する。Lean との一致は `test_lean_cli.py` が見る。
"""

from __future__ import annotations

from collections.abc import Callable, Sequence
from typing import Any

import pytest

from lean_trial.model import evaluate
from lean_trial.protocol import Err, ErrorValue, Ok

NODES: list[dict[str, object]] = [
    {"id": "tap", "kind": "source"},
    {"id": "heater", "kind": "heater"},
    {"id": "tank", "kind": "tank"},
    {"id": "faucet", "kind": "sink"},
]

EDGES: list[dict[str, object]] = [
    {"id": "e1", "from": "tap", "to": "faucet", "capacity": 400},
    {"id": "e2", "from": "tap", "to": "heater", "capacity": 300},
    {"id": "e3", "from": "tap", "to": "tank", "capacity": 200},
    {"id": "e4", "from": "heater", "to": "faucet", "capacity": 300},
    {"id": "e5", "from": "heater", "to": "tank", "capacity": 200},
    {"id": "e6", "from": "tank", "to": "faucet", "capacity": 200},
]


def make_input(
    edge_states: Sequence[tuple[int, int]],
    *,
    heater_power: int = 0,
    cold: int = 15,
    boiling: int = 100,
    required: int = 60,
    demand: int = 200,
    heater_max: int = 20000,
) -> dict[str, object]:
    """辺の (flow, heat) 列から 1 リクエストを組み立てる。"""
    return {
        "spec": {
            "coldTemperature": cold,
            "boilingTemperature": boiling,
            "requiredTemperature": required,
            "demand": demand,
            "heaterMax": heater_max,
            "nodes": NODES,
            "edges": EDGES,
        },
        "state": {
            "edges": [{"flow": flow, "heat": heat} for flow, heat in edge_states],
            "heaterPower": heater_power,
        },
    }


def ok(value: dict[str, Any]) -> dict[str, Any]:
    """正常系の期待値を組み立てる。"""
    return {"kind": "ok", "value": value}


ZERO: tuple[int, int] = (0, 0)


def test_feasible_without_tank() -> None:
    """ヒーター直行の運転。蛇口の水温は 75 °C。"""
    payload = make_input(
        [(0, 0), (200, 3000), ZERO, (200, 15000), ZERO, ZERO],
        heater_power=12000,
    )
    assert evaluate(payload) == Ok(
        {
            "feasible": True,
            "violations": [],
            "derived": {"outletTemperature": {"num": 75, "den": 1}},
        }
    )


def test_feasible_through_tank() -> None:
    """保温タンクを経由する運転。熱収支がタンクを通っても成立する。"""
    payload = make_input(
        [ZERO, (200, 3000), ZERO, (50, 5000), (150, 10000), (150, 10000)],
        heater_power=12000,
    )
    assert evaluate(payload) == Ok(
        {
            "feasible": True,
            "violations": [],
            "derived": {"outletTemperature": {"num": 75, "den": 1}},
        }
    )


def test_outlet_temperature_too_low() -> None:
    """蛇口の水温が 30 °C で要求に届かない。"""
    payload = make_input(
        [(0, 0), (200, 3000), ZERO, (200, 6000), ZERO, ZERO],
        heater_power=3000,
    )
    assert evaluate(payload) == Ok(
        {
            "feasible": False,
            "violations": [
                {"code": "outletTemperatureTooLow", "target": "faucet", "detail": 60},
            ],
            "derived": {"outletTemperature": {"num": 30, "den": 1}},
        }
    )


def test_demand_zero_leaves_temperature_undefined() -> None:
    """需要が 0 なら水は出ない。水温は未定義（`null`）で、違反にもならない。"""
    payload = make_input([ZERO] * 6, demand=0)
    assert evaluate(payload) == Ok(
        {
            "feasible": True,
            "violations": [],
            "derived": {"outletTemperature": None},
        }
    )


def test_capacity_exceeded_sorts_violations() -> None:
    """違反は `(code, target)` の昇順。複数出たときの並びを見る。"""
    payload = make_input(
        [ZERO, (200, 3000), ZERO, (400, 40000), ZERO, ZERO],
        heater_power=37000,
    )
    assert evaluate(payload) == Ok(
        {
            "feasible": False,
            "violations": [
                {"code": "capacityExceeded", "target": "e4", "detail": 300},
                {"code": "demandUnsatisfied", "target": "faucet", "detail": 200},
                {"code": "heaterPowerExceeded", "target": "heater", "detail": 20000},
                {"code": "massImbalance", "target": "heater", "detail": -200},
            ],
            "derived": {"outletTemperature": {"num": 100, "den": 1}},
        }
    )


def test_negative_flow() -> None:
    """負の流量は `negativeFlow`。同時に熱の範囲も破る。"""
    payload = make_input(
        [(-10, -150), (200, 3000), ZERO, (200, 15000), ZERO, ZERO],
        heater_power=12000,
    )
    assert evaluate(payload) == Ok(
        {
            "feasible": False,
            "violations": [
                {"code": "demandUnsatisfied", "target": "faucet", "detail": 200},
                {"code": "heatOutOfRange", "target": "e1", "detail": None},
                {"code": "negativeFlow", "target": "e1", "detail": -10},
            ],
            "derived": {"outletTemperature": {"num": 1485, "den": 19}},
        }
    )


def test_heat_out_of_range() -> None:
    """熱流量が沸点を超える。"""
    payload = make_input(
        [ZERO, (200, 3000), ZERO, (200, 25000), ZERO, ZERO],
        heater_power=22000,
    )
    result = evaluate(payload)
    assert isinstance(result, Ok)
    assert {"code": "heatOutOfRange", "target": "e4", "detail": None} in result.value["violations"]


def test_energy_imbalance_at_source() -> None:
    """水道水ノードの熱収支が合わない（給水温度と違う）。"""
    payload = make_input(
        [ZERO, (200, 4000), ZERO, (200, 16000), ZERO, ZERO],
        heater_power=12000,
    )
    result = evaluate(payload)
    assert isinstance(result, Ok)
    expected = {"code": "energyImbalance", "target": "tap", "detail": 1000}
    assert expected in result.value["violations"]


def test_heater_power_exceeded() -> None:
    """ヒーター出力が上限を超える。"""
    payload = make_input(
        [ZERO, (200, 3000), ZERO, (200, 15000), ZERO, ZERO],
        heater_power=30000,
    )
    result = evaluate(payload)
    assert isinstance(result, Ok)
    assert {"code": "heaterPowerExceeded", "target": "heater", "detail": 20000} in (
        result.value["violations"]
    )


@pytest.mark.parametrize(
    ("mutate", "message"),
    [
        (lambda p: {}, "missing field: spec"),
        (lambda p: {"spec": 1, "state": {}}, "wrong type: spec (expected object)"),
        (lambda p: {"spec": p["spec"]}, "missing field: state"),
        (lambda p: {"spec": p["spec"], "state": 1}, "wrong type: state (expected object)"),
    ],
)
def test_schema_errors(
    mutate: Callable[[dict[str, object]], object],
    message: str,
) -> None:
    base = make_input([ZERO] * 6)
    assert evaluate(mutate(base)) == Err(ErrorValue(code="invalidInput", message=message))


@pytest.mark.parametrize(
    ("overrides", "message"),
    [
        ({"demand": -1}, "spec.demand: must not be negative"),
        ({"required": 10}, "spec.requiredTemperature: must be >= coldTemperature"),
        ({"required": 150}, "spec.requiredTemperature: must be <= boilingTemperature"),
    ],
)
def test_sane_errors(overrides: dict[str, int], message: str) -> None:
    """温度・需要の整合は `invalidInput`（`docs/spec/protocol.md` #9〜#11）。"""
    assert set(overrides) <= {"demand", "required"}
    payload = make_input([ZERO] * 6, **overrides)
    assert evaluate(payload) == Err(ErrorValue(code="invalidInput", message=message))
