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
  /-- `heater` ノードが存在する。 -/
  heater_exists : ∃ n ∈ spec.nodes, n.kind = .heater
  /-- `sink` ノードが存在する。 -/
  sink_exists : ∃ n ∈ spec.nodes, n.kind = .sink
  /-- ノード id が一意。 -/
  nodes_nodup : (spec.nodes.toList.map fun n => n.id).Nodup
  /-- 辺 id が一意。 -/
  edges_nodup : (spec.edges.toList.map fun e => e.id).Nodup

/-- `WellFormed` の Bool 版。`#guard` と `decide` で使う。 -/
def Spec.wellFormedB (spec : Spec) (st : State) : Bool :=
  (st.edges.size == spec.edges.size) &&
    spec.edges.toList.all (fun e => (spec.kindOf e.src).isSome && (spec.kindOf e.dst).isSome) &&
    spec.nodes.toList.any (fun n => n.kind == .heater) &&
    spec.nodes.toList.any (fun n => n.kind == .sink) &&
    (spec.nodes.toList.map (fun n => n.id)).Nodup &&
    (spec.edges.toList.map (fun e => e.id)).Nodup

/-- `wellFormedB` と `WellFormed` は同じ述語。 -/
theorem Spec.wellFormedB_iff (spec : Spec) (st : State) :
    Spec.wellFormedB spec st = true ↔ Spec.WellFormed spec st := by
  simp only [Spec.wellFormedB, Bool.and_eq_true, beq_iff_eq,
    List.all_eq_true, List.any_eq_true, Option.isSome_iff_ne_none, Array.mem_toList_iff,
    decide_eq_true_eq, NodeKind.beq_heater, NodeKind.beq_sink]
  constructor
  · rintro ⟨⟨⟨⟨⟨hLen, hAll⟩, hH⟩, hS⟩, hN⟩, hE⟩
    exact
      { edgeLen := hLen
        src_mem := fun e he => (hAll e he).1
        dst_mem := fun e he => (hAll e he).2
        heater_exists := hH
        sink_exists := hS
        nodes_nodup := hN
        edges_nodup := hE }
  · intro hw
    exact ⟨⟨⟨⟨⟨hw.edgeLen, fun e he => ⟨hw.src_mem e he, hw.dst_mem e he⟩⟩,
      hw.heater_exists⟩, hw.sink_exists⟩, hw.nodes_nodup⟩, hw.edges_nodup⟩

end LeanTrial
