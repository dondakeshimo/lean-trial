import Lean
import LeanTrial.Basic
import LeanTrial.Model.Basic
import LeanTrial.Model.Verify
import LeanTrial.Bridge.JsonLines

open Lean LeanTrial

/-!
# 給湯システムの性質

検証器 `Spec.verify` が何を保証するか、と、このドメインで成り立つ物理・数学の事実。

`lake build` の時点で `#guard` が走るので、検証器の振る舞いもここで検査される。
-/

namespace LeanTrial

/-! ## 検証器の基本性質 -/

/-- `feasible` は「違反が空」と同じこと（定義そのもの）。 -/
theorem feasible_eq_isEmpty (v : Verdict) : v.feasible = v.violations.isEmpty := rfl

/-- 辺が無ければ流入は 0。 -/
@[simp] theorem inflow_empty (v : String) : inflow #[] v = (0, 0) := rfl

/-- 辺が無ければ流出は 0。 -/
@[simp] theorem outflow_empty (v : String) : outflow #[] v = (0, 0) := rfl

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

/-! ## 検証器の振る舞い（`lake build` 時に走る） -/

/-- 検証結果の `value` からフィールドを引く。キー順に依存しないための補助。 -/
def valueField (line field : String) : Option Json :=
  match (respond line).getObjVal? "value" with
  | .ok value => (value.getObjVal? field).toOption
  | .error _ => none

/-- `value.violations` を配列として引く。 -/
def valueViolations (line : String) : Option (Array Json) :=
  match valueField line "violations" with
  | some v => (v.getArr?).toOption
  | none => none

/-- `value.derived.outletTemperature.num` を引く。 -/
def derivedNum (line : String) : Option Int :=
  match valueField line "derived" with
  | none => none
  | some derived =>
    match (derived.getObjVal? "outletTemperature").toOption with
    | none => none
    | some t => ((t.getObjVal? "num").toOption).bind fun n => (n.getInt?).toOption

/-- 最初の違反のコードを引く。 -/
def firstViolationCode (line : String) : Option String :=
  match valueViolations line with
  | some xs => (xs[0]?).bind fun v => ((v.getObjVal? "code").toOption).bind fun c => c.getStr?.toOption
  | none => none

/-- 仕様を満たす運転状態。蛇口の水温は 75 °C。 -/
def feasibleLine : String :=
  r#"{"input":{"spec":{"coldTemperature":15,"boilingTemperature":100,"requiredTemperature":60,"demand":200,"heaterMax":20000,"nodes":[{"id":"tap","kind":"source"},{"id":"heater","kind":"heater"},{"id":"faucet","kind":"sink"}],"edges":[{"id":"e1","from":"tap","to":"faucet","capacity":400},{"id":"e2","from":"tap","to":"heater","capacity":300},{"id":"e4","from":"heater","to":"faucet","capacity":300}]},"state":{"edges":[{"flow":0,"heat":0},{"flow":200,"heat":3000},{"flow":200,"heat":15000}],"heaterPower":12000}}}"#

/-- 要求温度に届かない運転状態。蛇口の水温は 30 °C。 -/
def tooColdLine : String :=
  r#"{"input":{"spec":{"coldTemperature":15,"boilingTemperature":100,"requiredTemperature":60,"demand":200,"heaterMax":20000,"nodes":[{"id":"tap","kind":"source"},{"id":"heater","kind":"heater"},{"id":"faucet","kind":"sink"}],"edges":[{"id":"e1","from":"tap","to":"faucet","capacity":400},{"id":"e2","from":"tap","to":"heater","capacity":300},{"id":"e4","from":"heater","to":"faucet","capacity":300}]},"state":{"edges":[{"flow":0,"heat":0},{"flow":200,"heat":3000},{"flow":200,"heat":6000}],"heaterPower":3000}}}"#

#guard valueField feasibleLine "feasible" == some (Json.bool true)
#guard valueField tooColdLine "feasible" == some (Json.bool false)
#guard (valueViolations tooColdLine).map (·.size) == some 1
#guard firstViolationCode tooColdLine == some "outletTemperatureTooLow"
#guard derivedNum feasibleLine == some 75
#guard derivedNum tooColdLine == some 30

end LeanTrial
