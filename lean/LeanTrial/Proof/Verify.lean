import Lean
import LeanTrial.Basic
import LeanTrial.Model.Basic
import LeanTrial.Model.Verify
import LeanTrial.Model.WellFormed

/-!
# 検証器の出力についての性質

`Spec.verify` の返す違反が空であることと、辺・ノード・ヒーター出力の具体的な条件が
同値であることを示す。`Proof/` は `Model/` にのみ依存し、I/O を持たない（ADR 0004）。
-/

namespace LeanTrial

/-! ## 配列の補題 -/

/-- `Array.qsort` は要素数を保つ。 -/
theorem qsort_size {α : Type} (as : Array α) (lt : α → α → Bool) :
    (as.qsort lt).size = as.size := by
  rw [Array.qsort]
  split
  · rfl
  · exact Vector.size_toArray _

/-- ソートが空 ⟺ 元の配列が空。 -/
theorem qsort_empty_iff {α : Type} (as : Array α) (lt : α → α → Bool) :
    (as.qsort lt = #[]) ↔ (as = #[]) := by
  refine ⟨fun h => ?_, fun h => by rw [h]; rw [Array.qsort]; simp⟩
  have hsize := congrArg Array.size h
  simp only [Array.size_empty] at hsize
  rw [qsort_size] at hsize
  exact Array.size_eq_zero_iff.mp hsize

/-- `flatMap` が空 ⟺ 全要素が空。 -/
theorem flatMap_empty_iff {α β : Type} (as : Array α) (f : α → Array β) :
    as.flatMap f = #[] ↔ ∀ a ∈ as, f a = #[] := by
  constructor
  · rw [Array.eq_empty_iff_forall_not_mem]
    intro hall a ha
    rw [Array.eq_empty_iff_forall_not_mem]
    intro b hb
    exact hall b (Array.mem_flatMap.mpr ⟨a, ha, hb⟩)
  · intro h
    rw [Array.eq_empty_iff_forall_not_mem]
    intro b hb
    obtain ⟨a, ha, hb'⟩ := Array.mem_flatMap.mp hb
    rw [h a ha] at hb'
    simp at hb'

/-- 条件付きの 1 要素配列が空 ⟺ 条件が偽。 -/
theorem ite_singleton_empty_iff {α : Type} (b : Bool) (v : α) :
    ((if b then #[v] else #[]) = #[]) ↔ b = false := by
  cases b <;> simp

/-! ## 辺 -/

/-- 1 本の辺が満たすべき条件。 -/
def EdgeOK (spec : Spec) (p : EdgePair) : Prop :=
  0 ≤ p.2.flow ∧ p.2.flow ≤ p.1.capacity ∧
    0 ≤ p.2.heat ∧ p.2.heat ≤ spec.boilingTemperature * p.2.flow

instance EdgeOK.instDecidable (spec : Spec) (p : EdgePair) : Decidable (EdgeOK spec p) := by
  unfold EdgeOK
  infer_instance

/-- 辺の違反が空 ⟺ 検査対象の全辺が `EdgeOK`。 -/
theorem edgeViolations_empty_iff (spec : Spec) (st : State) :
    edgeViolations spec st = #[] ↔ ∀ p ∈ spec.pairs st, EdgeOK spec p := by
  rw [edgeViolations, flatMap_empty_iff]
  constructor
  · intro h p hp
    have h' := h p hp
    simpa [edgeToViolations, EdgeOK, not_or] using h'
  · intro h p hp
    have h' := h p hp
    simpa [edgeToViolations, EdgeOK, not_or] using h'

/-! ## ノード -/

/-- 1 個のノードが満たすべき収支の条件。 -/
def NodeOK (spec : Spec) (st : State) (n : Node) : Prop :=
  let pairs := spec.pairs st
  let (fin, hin) := inflow pairs n.id
  let (fout, hout) := outflow pairs n.id
  match n.kind with
  | .source => hout - spec.coldTemperature * fout = 0
  | .heater => fin = fout ∧ hin + st.heaterPower - hout = 0
  | .tank => fin = fout ∧ hin - hout = 0
  | .sink => fin = spec.demand ∧ (0 < fin → spec.requiredTemperature * fin ≤ hin)

instance NodeOK.instDecidable (spec : Spec) (st : State) (n : Node) :
    Decidable (NodeOK spec st n) := by
  unfold NodeOK
  cases n.kind <;> infer_instance

/-- ノードの違反が空 ⟺ 全ノードが `NodeOK`。 -/
theorem nodeViolations_empty_iff (spec : Spec) (st : State) :
    nodeViolations spec st = #[] ↔ ∀ n ∈ spec.nodes, NodeOK spec st n := by
  rw [nodeViolations, flatMap_empty_iff]
  constructor
  · intro h n hn
    have h' := h n hn
    obtain ⟨id, kind⟩ := n
    cases kind <;>
      simpa [nodeToViolations, NodeOK, ite_singleton_empty_iff, Array.append_eq_empty_iff,
        bne_eq_false_iff_eq, Bool.and_eq_false_iff, not_or] using h'
  · intro h n hn
    have h' := h n hn
    obtain ⟨id, kind⟩ := n
    cases kind <;>
      simpa [nodeToViolations, NodeOK, ite_singleton_empty_iff, Array.append_eq_empty_iff,
        bne_eq_false_iff_eq, Bool.and_eq_false_iff, not_or] using h'

/-! ## 検証器全体 -/

/-- `feasible` は 3 つの違反列がすべて空であること。 -/
theorem feasible_iff (spec : Spec) (st : State) :
    (spec.verify st).feasible = true ↔
      edgeViolations spec st = #[] ∧ nodeViolations spec st = #[] ∧
        heaterPowerViolations spec st = #[] := by
  simp only [Spec.verify, Verdict.feasible, Array.isEmpty_iff,
    Array.append_eq_empty_iff, qsort_empty_iff]
  constructor
  · intro h
    exact ⟨h.1.1, h.1.2, h.2⟩
  · intro h
    exact ⟨⟨h.1, h.2.1⟩, h.2.2⟩

/-- 検証器が仕様を満たすと言うなら、検査対象の全辺が条件を満たす。 -/
theorem feasible_edge {spec : Spec} {st : State}
    (hf : (spec.verify st).feasible = true) :
    ∀ p ∈ spec.pairs st, EdgeOK spec p := by
  have h := (feasible_iff spec st).mp hf
  exact (edgeViolations_empty_iff spec st).mp h.1

/-- 検証器が仕様を満たすと言うなら、全ノードが収支を満たす。 -/
theorem feasible_node {spec : Spec} {st : State}
    (hf : (spec.verify st).feasible = true) :
    ∀ n ∈ spec.nodes, NodeOK spec st n := by
  have h := (feasible_iff spec st).mp hf
  exact (nodeViolations_empty_iff spec st).mp h.2.1

/-- ヒーター出力の検査が空 ⟺ 範囲内（ヒーターが存在するとき）。 -/
theorem heaterPowerViolations_empty_iff (spec : Spec) (st : State)
    (hex : ∃ n ∈ spec.nodes, n.kind = .heater) :
    heaterPowerViolations spec st = #[] ↔
      0 ≤ st.heaterPower ∧ st.heaterPower ≤ spec.heaterMax := by
  unfold heaterPowerViolations
  have hfind : (spec.nodes.find? (fun n => n.kind == .heater)).isSome = true := by
    rw [Array.find?_isSome]
    obtain ⟨n, hn, hk⟩ := hex
    exact ⟨n, hn, NodeKind.beq_heater n.kind |>.mpr hk⟩
  cases h : spec.nodes.find? (fun n => n.kind == .heater) with
  | none =>
    rw [h] at hfind
    simp at hfind
  | some n =>
    simp only [ite_singleton_empty_iff, Bool.or_eq_false_iff, decide_eq_false_iff_not]
    omega

/-- 検証器が仕様を満たすと言うなら、ヒーター出力は範囲内。 -/
theorem feasible_heater {spec : Spec} {st : State} (hw : spec.WellFormed st)
    (hf : (spec.verify st).feasible = true) :
    0 ≤ st.heaterPower ∧ st.heaterPower ≤ spec.heaterMax := by
  have h := (feasible_iff spec st).mp hf
  exact (heaterPowerViolations_empty_iff spec st hw.heater_exists).mp h.2.2

end LeanTrial
