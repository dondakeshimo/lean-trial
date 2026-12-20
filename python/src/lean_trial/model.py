"""給湯システムの検証器（Python 側）。

Lean 側 `LeanTrial.Spec.verify`（`lean/LeanTrial/Model/Verify.lean`）と同じ意味論を持つ。
ワイヤー表現は `docs/spec/protocol.md`。

最適化はしない。**与えられた運転状態が仕様を満たすか**だけを判定する。
"""

from __future__ import annotations

import re
from dataclasses import dataclass, replace
from fractions import Fraction
from typing import Final, Literal, cast

from lean_trial.protocol import Err, ErrorValue, JsonValue, Ok, Result

type NodeKind = Literal["source", "heater", "tank", "sink"]

NODE_KINDS: Final[frozenset[str]] = frozenset(("source", "heater", "tank", "sink"))

#: 違反コード。`docs/spec/protocol.md` の表と同じ語彙。
type ViolationCode = Literal[
    "negativeFlow",
    "capacityExceeded",
    "heatOutOfRange",
    "massImbalance",
    "energyImbalance",
    "heaterPowerExceeded",
    "demandUnsatisfied",
    "outletTemperatureTooLow",
]

_ID_PATTERN: Final = re.compile(r"[A-Za-z0-9_-]+")


# --- ドメイン型 -------------------------------------------------------------


@dataclass(frozen=True, slots=True)
class Node:
    """給湯システムのノード（水の状態）。"""

    id: str
    kind: NodeKind


@dataclass(frozen=True, slots=True)
class Edge:
    """配管。`src` から `dst` へ水が流れる。"""

    id: str
    src: str
    dst: str
    capacity: int


@dataclass(frozen=True, slots=True)
class Spec:
    """機器仕様（グラフの形と諸元）。"""

    cold_temperature: int
    boiling_temperature: int
    required_temperature: int
    demand: int
    heater_max: int
    nodes: tuple[Node, ...]
    edges: tuple[Edge, ...]


@dataclass(frozen=True, slots=True)
class EdgeState:
    """1 本の辺の運転状態。"""

    flow: int
    heat: int


@dataclass(frozen=True, slots=True)
class State:
    """運転状態。`edges` は `Spec.edges` と同じ長さ・同じ順序。"""

    edges: tuple[EdgeState, ...]
    heater_power: int


@dataclass(frozen=True, slots=True)
class Violation:
    """1 件の違反。`target` は辺 id またはノード id。"""

    code: ViolationCode
    target: str
    detail: int | None


@dataclass(frozen=True, slots=True)
class Verdict:
    """検証の結果。"""

    violations: tuple[Violation, ...]
    outlet_temperature: Fraction | None

    @property
    def feasible(self) -> bool:
        """仕様を満たすか。"""
        return not self.violations


# --- 入力の復号（スキーマ検査） ---------------------------------------------


class SchemaError(Exception):
    """入力がスキーマに合わない（`invalidInput` の元）。"""


def _field(obj: dict[str, object], name: str, path: str) -> object:
    if name not in obj:
        msg = f"missing field: {path}"
        raise SchemaError(msg)
    return obj[name]


def _as_object(value: object, path: str) -> dict[str, object]:
    if not isinstance(value, dict):
        msg = f"wrong type: {path} (expected object)"
        raise SchemaError(msg)
    return cast("dict[str, object]", value)


def _as_array(value: object, path: str) -> list[object]:
    if not isinstance(value, list):
        msg = f"wrong type: {path} (expected array)"
        raise SchemaError(msg)
    return cast("list[object]", value)


def _as_int(value: object, path: str) -> int:
    # bool は int のサブクラスなので先に弾く（`true` を整数とみなさない）
    if isinstance(value, bool) or not isinstance(value, int):
        msg = f"wrong type: {path} (expected integer)"
        raise SchemaError(msg)
    return value


def _as_str(value: object, path: str) -> str:
    if not isinstance(value, str):
        msg = f"wrong type: {path} (expected string)"
        raise SchemaError(msg)
    return value


def _as_id(value: object, path: str) -> str:
    ident = _as_str(value, path)
    if _ID_PATTERN.fullmatch(ident) is None:
        msg = f"invalid id: {ident}"
        raise SchemaError(msg)
    return ident


def _decode_node(index: int, raw: object) -> Node:
    path = f"spec.nodes[{index}]"
    obj = _as_object(raw, path)
    ident = _as_id(_field(obj, "id", f"{path}.id"), f"{path}.id")
    kind = _as_str(_field(obj, "kind", f"{path}.kind"), f"{path}.kind")
    if kind not in NODE_KINDS:
        msg = f"unknown node kind: {kind}"
        raise SchemaError(msg)
    return Node(id=ident, kind=cast("NodeKind", kind))


def _decode_nodes(raw: list[object]) -> tuple[Node, ...]:
    nodes: list[Node] = []
    seen: set[str] = set()
    for index, item in enumerate(raw):
        node = _decode_node(index, item)
        if node.id in seen:
            msg = f"duplicate id: {node.id}"
            raise SchemaError(msg)
        seen.add(node.id)
        nodes.append(node)
    return tuple(nodes)


def _decode_edge(index: int, raw: object) -> Edge:
    path = f"spec.edges[{index}]"
    obj = _as_object(raw, path)
    ident = _as_id(_field(obj, "id", f"{path}.id"), f"{path}.id")
    src = _as_id(_field(obj, "from", f"{path}.from"), f"{path}.from")
    dst = _as_id(_field(obj, "to", f"{path}.to"), f"{path}.to")
    capacity = _as_int(_field(obj, "capacity", f"{path}.capacity"), f"{path}.capacity")
    return Edge(id=ident, src=src, dst=dst, capacity=capacity)


def _kind_of(spec: Spec, node_id: str) -> NodeKind | None:
    for node in spec.nodes:
        if node.id == node_id:
            return node.kind
    return None


def _decode_edges(raw: list[object], spec: Spec) -> tuple[Edge, ...]:
    edges: list[Edge] = []
    seen: set[str] = set()
    for index, item in enumerate(raw):
        edge = _decode_edge(index, item)
        if edge.id in seen:
            msg = f"duplicate id: {edge.id}"
            raise SchemaError(msg)
        src_kind = _kind_of(spec, edge.src)
        if src_kind is None:
            msg = f"unknown node: {edge.src}"
            raise SchemaError(msg)
        dst_kind = _kind_of(spec, edge.dst)
        if dst_kind is None:
            msg = f"unknown node: {edge.dst}"
            raise SchemaError(msg)
        if dst_kind == "source":
            msg = f"source node has incoming edge: {edge.id}"
            raise SchemaError(msg)
        if src_kind == "sink":
            msg = f"sink node has outgoing edge: {edge.id}"
            raise SchemaError(msg)
        seen.add(edge.id)
        edges.append(edge)
    return tuple(edges)


def _decode_spec(payload: dict[str, object]) -> Spec:
    obj = _as_object(_field(payload, "spec", "spec"), "spec")
    cold = _as_int(_field(obj, "coldTemperature", "spec.coldTemperature"), "spec.coldTemperature")
    boiling = _as_int(
        _field(obj, "boilingTemperature", "spec.boilingTemperature"), "spec.boilingTemperature"
    )
    required = _as_int(
        _field(obj, "requiredTemperature", "spec.requiredTemperature"),
        "spec.requiredTemperature",
    )
    demand = _as_int(_field(obj, "demand", "spec.demand"), "spec.demand")
    heater_max = _as_int(_field(obj, "heaterMax", "spec.heaterMax"), "spec.heaterMax")
    if demand < 0:
        msg = "spec.demand: must not be negative"
        raise SchemaError(msg)
    if required < cold:
        msg = "spec.requiredTemperature: must be >= coldTemperature"
        raise SchemaError(msg)
    if required > boiling:
        msg = "spec.requiredTemperature: must be <= boilingTemperature"
        raise SchemaError(msg)
    nodes = _decode_nodes(_as_array(_field(obj, "nodes", "spec.nodes"), "spec.nodes"))

    counts = {"source": 0, "heater": 0, "tank": 0, "sink": 0}
    for node in nodes:
        counts[node.kind] += 1
    if counts["heater"] != 1:
        msg = "spec.nodes: expected exactly one heater node"
        raise SchemaError(msg)
    if counts["sink"] != 1:
        msg = "spec.nodes: expected exactly one sink node"
        raise SchemaError(msg)
    if counts["source"] == 0:
        msg = "spec.nodes: expected at least one source node"
        raise SchemaError(msg)

    # 辺の検査にはノードの種別が要るので、先にノードだけで `Spec` を作ってから辺を足す。
    spec = Spec(
        cold_temperature=cold,
        boiling_temperature=boiling,
        required_temperature=required,
        demand=demand,
        heater_max=heater_max,
        nodes=nodes,
        edges=(),
    )
    edges = _decode_edges(_as_array(_field(obj, "edges", "spec.edges"), "spec.edges"), spec)
    return replace(spec, edges=edges)


def _decode_edge_state(index: int, raw: object) -> EdgeState:
    path = f"state.edges[{index}]"
    obj = _as_object(raw, path)
    flow = _as_int(_field(obj, "flow", f"{path}.flow"), f"{path}.flow")
    heat = _as_int(_field(obj, "heat", f"{path}.heat"), f"{path}.heat")
    return EdgeState(flow=flow, heat=heat)


def _decode_state(payload: dict[str, object], spec: Spec) -> State:
    obj = _as_object(_field(payload, "state", "state"), "state")
    raw_edges = _as_array(_field(obj, "edges", "state.edges"), "state.edges")
    if len(raw_edges) != len(spec.edges):
        msg = "state.edges: length mismatch"
        raise SchemaError(msg)
    edges = tuple(_decode_edge_state(index, item) for index, item in enumerate(raw_edges))
    heater_power = _as_int(_field(obj, "heaterPower", "state.heaterPower"), "state.heaterPower")
    return State(edges=edges, heater_power=heater_power)


def decode_input(payload: object) -> tuple[Spec, State]:
    """`input` を復号する。スキーマ違反は `SchemaError`。"""
    obj = _as_object(payload, "input")
    spec = _decode_spec(obj)
    state = _decode_state(obj, spec)
    return spec, state


# --- 検査 -------------------------------------------------------------------


def _inflow(spec: Spec, state: State, node_id: str) -> tuple[int, int]:
    flow = 0
    heat = 0
    for edge, edge_state in zip(spec.edges, state.edges, strict=True):
        if edge.dst == node_id:
            flow += edge_state.flow
            heat += edge_state.heat
    return flow, heat


def _outflow(spec: Spec, state: State, node_id: str) -> tuple[int, int]:
    flow = 0
    heat = 0
    for edge, edge_state in zip(spec.edges, state.edges, strict=True):
        if edge.src == node_id:
            flow += edge_state.flow
            heat += edge_state.heat
    return flow, heat


def _edge_violations(spec: Spec, state: State) -> list[Violation]:
    violations: list[Violation] = []
    for edge, edge_state in zip(spec.edges, state.edges, strict=True):
        if edge_state.flow < 0:
            violations.append(Violation("negativeFlow", edge.id, edge_state.flow))
        if edge_state.flow > edge.capacity:
            violations.append(Violation("capacityExceeded", edge.id, edge.capacity))
        if edge_state.heat < 0 or edge_state.heat > spec.boiling_temperature * edge_state.flow:
            violations.append(Violation("heatOutOfRange", edge.id, None))
    return violations


def _node_violations(spec: Spec, state: State) -> list[Violation]:
    violations: list[Violation] = []
    for node in spec.nodes:
        fin, hin = _inflow(spec, state, node.id)
        fout, hout = _outflow(spec, state, node.id)
        if node.kind == "source":
            # 流出する水はすべて給水温度。供給量そのものは自由。
            residual = hout - spec.cold_temperature * fout
            if residual != 0:
                violations.append(Violation("energyImbalance", node.id, residual))
        elif node.kind == "heater":
            if fin != fout:
                violations.append(Violation("massImbalance", node.id, fin - fout))
            residual = hin + state.heater_power - hout
            if residual != 0:
                violations.append(Violation("energyImbalance", node.id, residual))
        elif node.kind == "tank":
            if fin != fout:
                violations.append(Violation("massImbalance", node.id, fin - fout))
            residual = hin - hout
            if residual != 0:
                violations.append(Violation("energyImbalance", node.id, residual))
        else:  # sink
            if fin != spec.demand:
                violations.append(Violation("demandUnsatisfied", node.id, spec.demand))
            if fin > 0 and hin < spec.required_temperature * fin:
                violations.append(
                    Violation("outletTemperatureTooLow", node.id, spec.required_temperature)
                )
    return violations


def _heater_power_violations(spec: Spec, state: State) -> list[Violation]:
    for node in spec.nodes:
        if node.kind == "heater":
            if state.heater_power < 0 or state.heater_power > spec.heater_max:
                return [Violation("heaterPowerExceeded", node.id, spec.heater_max)]
            return []
    return []


def _outlet_temperature(spec: Spec, state: State) -> Fraction | None:
    for node in spec.nodes:
        if node.kind == "sink":
            fin, hin = _inflow(spec, state, node.id)
            return None if fin == 0 else Fraction(hin, fin)
    return None


def verify(spec: Spec, state: State) -> Verdict:
    """仕様と運転状態を突き合わせる。"""
    violations = [
        *_edge_violations(spec, state),
        *_node_violations(spec, state),
        *_heater_power_violations(spec, state),
    ]
    violations.sort(key=lambda v: (v.code, v.target))
    return Verdict(
        violations=tuple(violations),
        outlet_temperature=_outlet_temperature(spec, state),
    )


# --- JSON 表現 --------------------------------------------------------------


def _violation_to_json(violation: Violation) -> JsonValue:
    return {"code": violation.code, "target": violation.target, "detail": violation.detail}


def _fraction_to_json(value: Fraction) -> JsonValue:
    return {"num": value.numerator, "den": value.denominator}


def verdict_to_json(verdict: Verdict) -> JsonValue:
    """判定結果のワイヤー表現。"""
    temperature = verdict.outlet_temperature
    return {
        "feasible": verdict.feasible,
        "violations": [_violation_to_json(v) for v in verdict.violations],
        "derived": {
            "outletTemperature": None if temperature is None else _fraction_to_json(temperature)
        },
    }


def evaluate(value: JsonValue) -> Result:
    """入力を評価する。

    復号に失敗したら `invalidInput`、成功したら検証結果を返す。
    """
    try:
        spec, state = decode_input(value)
    except SchemaError as exc:
        return Err(ErrorValue(code="invalidInput", message=str(exc)))
    return Ok(verdict_to_json(verify(spec, state)))
