import Lean
import LeanTrial.Model.Basic
import LeanTrial.Model.Verify
import LeanTrial.Model.WellFormed
import LeanTrial.Proof.Soundness

/-!
# 仮定の非空虚性

`Spec.Sane`・`WellFormed`・`verify` の `feasible` を同時に満たす入力が実在することを示す。
証人は `corpus/heater.jsonl` の 1 行目（ヒーター直行の正常な運転）。

これがないと、これらの前提を持つ定理が空虚に真になりうる。
-/

namespace LeanTrial

/-- 証人の `spec`。 -/
def witnessSpec : Spec :=
  { coldTemperature := 15, boilingTemperature := 100, requiredTemperature := 60
    demand := 200, heaterMax := 20000
    nodes := #[⟨"tap", .source⟩, ⟨"heater", .heater⟩, ⟨"tank", .tank⟩, ⟨"faucet", .sink⟩]
    edges := #[⟨"e1", "tap", "faucet", 400⟩, ⟨"e2", "tap", "heater", 300⟩,
      ⟨"e3", "tap", "tank", 200⟩, ⟨"e4", "heater", "faucet", 300⟩,
      ⟨"e5", "heater", "tank", 200⟩, ⟨"e6", "tank", "faucet", 200⟩] }

/-- 証人の `state`。蛇口の水温は 75 °C。 -/
def witnessState : State :=
  { edges := #[⟨0, 0⟩, ⟨200, 3000⟩, ⟨0, 0⟩, ⟨200, 15000⟩, ⟨0, 0⟩, ⟨0, 0⟩]
    heaterPower := 12000 }

theorem witness_sane : witnessSpec.Sane := by
  rw [← Spec.saneB_iff]
  decide

theorem witness_wellFormed : witnessSpec.WellFormed witnessState := by
  refine
    { edgeLen := by decide
      src_mem := by decide
      dst_mem := by decide
      src_not_sink := by decide
      dst_not_source := by decide
      heater_exists := by decide
      sink_exists := by decide
      heater_count := by decide
      sink_count := by decide
      nodes_nodup := by decide
      edges_nodup := by decide }

private theorem witness_edge_ok :
    ∀ p ∈ witnessSpec.pairs witnessState, EdgeOK witnessSpec p := by
  have h : (witnessSpec.pairs witnessState).toList.all
      (fun p => decide (EdgeOK witnessSpec p)) = true := by
    decide
  intro p hp
  have h' := (List.all_eq_true.mp h) p (Array.mem_toList_iff.mpr hp)
  simpa using h'

private theorem witness_node_ok :
    ∀ n ∈ witnessSpec.nodes, NodeOK witnessSpec witnessState n := by
  have h : witnessSpec.nodes.toList.all
      (fun n => decide (NodeOK witnessSpec witnessState n)) = true := by
    decide
  intro n hn
  have h' := (List.all_eq_true.mp h) n (Array.mem_toList_iff.mpr hn)
  simpa using h'

theorem witness_feasible : (witnessSpec.verify witnessState).feasible = true := by
  rw [feasible_iff]
  refine ⟨(edgeViolations_empty_iff _ _).mpr witness_edge_ok,
    (nodeViolations_empty_iff _ _).mpr witness_node_ok, ?_⟩
  rw [heaterPowerViolations_empty_iff _ _ witness_wellFormed.heater_exists]
  decide

/-- 仮定をすべて満たす入力が存在する。 -/
theorem witness_exists :
    ∃ (spec : Spec) (st : State),
      spec.Sane ∧ spec.WellFormed st ∧ (spec.verify st).feasible = true :=
  ⟨witnessSpec, witnessState, witness_sane, witness_wellFormed, witness_feasible⟩

end LeanTrial
