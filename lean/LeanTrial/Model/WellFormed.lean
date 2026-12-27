import Lean
import LeanTrial.Model.Basic

/-!
# 検証器が前提にしている構造の不変条件

`Spec.WellFormed` は、`verify` が暗黙に前提にしているが `verify` 自身は検査しない
構造の条件。`decodeInput` が `invalidInput` として弾いている項目のうち、定理に必要な
ものだけを写したもの。定理はこの仮定を明示的に受け取る。

`Spec.Sane`（`Model/Basic.lean`）はプロトコルで `invalidInput` として検査する値の大小関係。
-/

namespace LeanTrial

/-- `verify` が前提にしている構造の不変条件。 -/
structure Spec.WellFormed (spec : Spec) (st : State) : Prop where
  /-- `state.edges` と `spec.edges` の長さが同じ（`zip` で切り詰められない）。 -/
  edgeLen : st.edges.size = spec.edges.size
  /-- 各辺の `from` がノードとして存在する。 -/
  src_mem : ∀ e ∈ spec.edges, spec.kindOf e.src ≠ none
  /-- 各辺の `to` がノードとして存在する。 -/
  dst_mem : ∀ e ∈ spec.edges, spec.kindOf e.dst ≠ none
  /-- `source` ノードに流入する辺はない（辺の `from` は `source` でない）。 -/
  src_not_sink : ∀ e ∈ spec.edges, ∀ n ∈ spec.nodes, e.src = n.id → n.kind ≠ .sink
  /-- `sink` ノードから流出する辺はない（辺の `to` は `sink` でない）。 -/
  dst_not_source : ∀ e ∈ spec.edges, ∀ n ∈ spec.nodes, e.dst = n.id → n.kind ≠ .source
  /-- `heater` ノードが存在する。 -/
  heater_exists : ∃ n ∈ spec.nodes, n.kind = .heater
  /-- `sink` ノードが存在する。 -/
  sink_exists : ∃ n ∈ spec.nodes, n.kind = .sink
  /-- `heater` ノードはちょうど 1 個。 -/
  heater_count : (spec.nodes.toList.filter (fun n => n.kind == .heater)).length = 1
  /-- `sink` ノードはちょうど 1 個。 -/
  sink_count : (spec.nodes.toList.filter (fun n => n.kind == .sink)).length = 1
  /-- ノード id が一意。 -/
  nodes_nodup : (spec.nodes.toList.map fun n => n.id).Nodup
  /-- 辺 id が一意。 -/
  edges_nodup : (spec.edges.toList.map fun e => e.id).Nodup

end LeanTrial
