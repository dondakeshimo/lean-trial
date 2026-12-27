import Lean
import LeanTrial.Model.Basic
import LeanTrial.Model.Verify
import LeanTrial.Proof.Soundness

/-!
# `verify` の出力どうしのクロスチェック

`verify` は違反の一覧と派生値（蛇口の水温）の 2 つを返す。ここでは、その 2 つが
矛盾しないことを示す。

- `outlet_meets_required`: 違反が空なら、派生した水温は要求温度以上。
  同じ量を「`outletTemperatureTooLow` の検査」と「`derived.outletTemperature` の計算」
  の 2 つの経路で扱っていることの一致。
-/

namespace LeanTrial

/-- 違反が空なら、派生した蛇口の水温は要求温度以上。 -/
theorem outlet_meets_required (spec : Spec) (st : State)
    (hs : spec.Sane)
    (hf : (spec.verify st).feasible = true)
    (q : Rat) (hq : (spec.verify st).outletTemperature = some q) :
    (spec.requiredTemperature : Rat) ≤ q := by
  change outletTemperature spec st = some q at hq
  unfold outletTemperature at hq
  cases hfind : spec.nodes.find? (fun n => n.kind == .sink) with
  | none => simp [hfind] at hq
  | some n =>
    rw [hfind] at hq
    dsimp only at hq
    have hk_beq : (n.kind == .sink) = true := by
      simpa using (Array.find?_some (xs := spec.nodes) hfind)
    have hk : n.kind = .sink := (NodeKind.beq_sink n.kind).mp hk_beq
    have hn_mem : n ∈ spec.nodes := Array.mem_of_find?_eq_some hfind
    have hnode : NodeOK spec st n := feasible_node hf n hn_mem
    have hsink : (inflow (spec.pairs st) n.id).1 = spec.demand ∧
        (0 < (inflow (spec.pairs st) n.id).1 →
          spec.requiredTemperature * (inflow (spec.pairs st) n.id).1 ≤
            (inflow (spec.pairs st) n.id).2) := by
      simpa only [NodeOK, hk] using hnode
    cases hpair : inflow (spec.pairs st) n.id with
    | mk fin hin =>
      rw [hpair] at hq
      dsimp only at hq
      split at hq
      · simp at hq
      · rename_i hne
        have hq_eq : Rat.divInt hin fin = q := by simpa using hq
        have hfin_ne : fin ≠ 0 := by
          intro h0
          apply hne
          simp [h0]
        have h1 : (inflow (spec.pairs st) n.id).1 = fin := by rw [hpair]
        have h2 : (inflow (spec.pairs st) n.id).2 = hin := by rw [hpair]
        have hfin_eq : fin = spec.demand := by rw [← h1]; exact hsink.1
        have hpos : 0 < fin := by
          have hd : 0 ≤ spec.demand := hs.1
          omega
        have hpos' : 0 < (inflow (spec.pairs st) n.id).1 := by rw [h1]; exact hpos
        have hbound : spec.requiredTemperature * fin ≤ hin := by
          have hb := hsink.2 hpos'
          rw [← h1, ← h2]
          exact hb
        rw [← hq_eq, Rat.divInt_eq_div]
        by_cases hle : (spec.requiredTemperature : Rat) ≤
            (hin : Rat) / (fin : Rat)
        · exact hle
        · exfalso
          have hlt0 : (hin : Rat) / (fin : Rat) < (spec.requiredTemperature : Rat) :=
            Rat.not_le.mp hle
          have hfin_rat : (0 : Rat) < (fin : Rat) := Rat.intCast_pos.mpr hpos
          have hlt : (hin : Rat) / (fin : Rat) * (fin : Rat) <
              (spec.requiredTemperature : Rat) * (fin : Rat) :=
            Rat.mul_lt_mul_of_pos_right hlt0 hfin_rat
          rw [Rat.div_mul_cancel (by simpa using hfin_ne)] at hlt
          have hle' : (spec.requiredTemperature : Rat) * (fin : Rat) ≤ (hin : Rat) := by
            have h := Rat.intCast_le_intCast.mpr hbound
            simpa using h
          exact (Rat.not_le.mpr hlt) hle'

end LeanTrial
