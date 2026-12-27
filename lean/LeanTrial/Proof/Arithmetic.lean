import Lean

/-!
# 給湯システムの算術的な事実

モデルに直接依存しない、整数の算術として成り立つ性質だけを置く。
検証器 `Spec.verify` の出力についての性質は `Proof/Soundness.lean` と
`Proof/Consistency.lean` にある（`Proof/` は `Model/` にのみ依存し、I/O を持たない。ADR 0004）。
-/

namespace LeanTrial

/-! ## ヒーター出力の下界

系全体で質量と熱の収支を足し合わせると、内部の辺は相殺して

- 質量: 供給量 `supply` = 需要 `demand`
- 熱: 蛇口の熱流量 `hOutlet` = `supply · cold + heater`

だけが残る。これと要求温度の不等式から、**ネットワークの形によらず**ヒーター出力の下界が出る。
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
