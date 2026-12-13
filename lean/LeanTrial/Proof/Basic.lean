import Lean
import LeanTrial.Basic
import LeanTrial.Model.Verify

open Lean

/-!
# 給湯システムの性質

検証器 `Spec.verify` が何を保証するか、と、このドメインで成り立つ物理・数学の事実。

このモジュールは**対象のモデルだけ**に依存する（`Basic` と `Model/`）。
JSON Lines の境界（`Bridge/`）には依存しない。境界を含む振る舞いの検査は
`LeanTrialTest/Main.lean` の `#guard` が担う（`docs/adr/0004`）。
-/

namespace LeanTrial

/-! ## 検証器の基本性質 -/

/-- `feasible` は「違反が空」と同じこと（定義そのもの）。 -/
theorem feasible_eq_isEmpty (v : Verdict) : v.feasible = v.violations.isEmpty := rfl

/-! ## 混合の温度

2 系統の水を混ぜると、混合後の温度は**入力温度の最小値と最大値の間**に入る。
「混ぜて熱い水は作れない」という当たり前の事実だが、これは証明を要する定理で、
`heat = flow · temperature` という表現が物理的に正しいことの裏付けでもある。

`T * (fa + fb) = fa * Ta + fb * Tb` が混合の等式（両辺が「熱流量 × 流量」の形）。
-/
theorem mix_temperature_between (fa fb Ta Tb T : Int)
    (hfa : 0 ≤ fa) (hfb : 0 ≤ fb) (hpos : 0 < fa + fb)
    (hmix : T * (fa + fb) = fa * Ta + fb * Tb) :
    min Ta Tb ≤ T ∧ T ≤ max Ta Tb := by
  have hTa : Ta ≤ max Ta Tb := by omega
  have hTb : Tb ≤ max Ta Tb := by omega
  have hmina : min Ta Tb ≤ Ta := by omega
  have hminb : min Ta Tb ≤ Tb := by omega
  have hlow : (fa + fb) * min Ta Tb ≤ (fa + fb) * T := by
    calc (fa + fb) * min Ta Tb
        = fa * min Ta Tb + fb * min Ta Tb := Int.add_mul fa fb _
      _ ≤ fa * Ta + fb * Tb :=
          Int.add_le_add (Int.mul_le_mul_of_nonneg_left hmina hfa)
                         (Int.mul_le_mul_of_nonneg_left hminb hfb)
      _ = T * (fa + fb) := hmix.symm
      _ = (fa + fb) * T := Int.mul_comm _ _
  have hup : (fa + fb) * T ≤ (fa + fb) * max Ta Tb := by
    calc (fa + fb) * T = T * (fa + fb) := Int.mul_comm _ _
      _ = fa * Ta + fb * Tb := hmix
      _ ≤ fa * max Ta Tb + fb * max Ta Tb :=
          Int.add_le_add (Int.mul_le_mul_of_nonneg_left hTa hfa)
                         (Int.mul_le_mul_of_nonneg_left hTb hfb)
      _ = (fa + fb) * max Ta Tb := (Int.add_mul fa fb _).symm
  exact ⟨Int.le_of_mul_le_mul_left hlow hpos, Int.le_of_mul_le_mul_left hup hpos⟩

/-! ## ヒーター出力の下界

系全体で質量と熱の収支を足し合わせると、内部の辺は相殺して

- 質量: 供給量 `supply` = 需要 `demand`
- 熱: 蛇口の熱流量 `hOutlet` = `supply · cold + heater`

だけが残る。これと要求温度の不等式から、**ネットワークの形によらず**ヒーター出力の下界が出る。
これは「これ以上小さくはできない」という主張（弱双対性）の最小の実例になっている。
-/
theorem heater_power_lower_bound (cold req demand supply heater hOutlet : Int)
    (hSupply : supply = demand)
    (hEnergy : hOutlet = supply * cold + heater)
    (hReq : req * demand ≤ hOutlet) :
    (req - cold) * demand ≤ heater := by
  have hEnergy' : hOutlet = cold * demand + heater := by
    rw [hEnergy, hSupply, Int.mul_comm demand cold]
  rw [Int.sub_mul]
  omega

end LeanTrial
