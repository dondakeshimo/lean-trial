import Lean
import LeanTrial.Basic
import LeanTrial.Model.Basic

open Lean

/-!
# 給湯システムの検証器

`Spec`（機器仕様）と `State`（運転状態）を受け取り、違反の一覧を返す。
意味論は `docs/spec/protocol.md` の「違反コード」節と同じ。

最適化はしない。**与えられた運転状態が仕様を満たすか**だけを判定する。
-/

namespace LeanTrial

/-- 1 本の辺の（質量流量, 熱流量）を足し込む対象。 -/
abbrev EdgePair := Edge × EdgeState

/-- 仕様と運転状態を辺ごとに突き合わせた列。

`Array.zip` はカーネルで簡約できない（`decide` が止まる）ため、`List.zip` を使う。
長さが違うときは短い方に切り詰められる点は同じ。 -/
def Spec.pairs (spec : Spec) (st : State) : Array EdgePair :=
  (List.zip spec.edges.toList st.edges.toList).toArray

/-- ノード `v` に**流入**する辺の（流量合計, 熱量合計）。 -/
def inflow (pairs : Array EdgePair) (v : String) : Int × Int :=
  pairs.foldl
    (fun acc p => if p.1.dst == v then (acc.1 + p.2.flow, acc.2 + p.2.heat) else acc)
    (0, 0)

/-- ノード `v` から**流出**する辺の（流量合計, 熱量合計）。 -/
def outflow (pairs : Array EdgePair) (v : String) : Int × Int :=
  pairs.foldl
    (fun acc p => if p.1.src == v then (acc.1 + p.2.flow, acc.2 + p.2.heat) else acc)
    (0, 0)

/-! 定義に付随する `simp` 補題。`Proof/` を import しない利用者にも効くよう、
定義と同じモジュールに置く（ADR 0004）。 -/

/-- 辺が無ければ流入は 0。 -/
@[simp] theorem inflow_empty (v : String) : inflow #[] v = (0, 0) := rfl

/-- 辺が無ければ流出は 0。 -/
@[simp] theorem outflow_empty (v : String) : outflow #[] v = (0, 0) := rfl

/-! ## 検査 -/

-- 1 本の辺についての違反。`edgeViolations` の `flatMap` 用。
def edgeToViolations (spec : Spec) (p : EdgePair) : Array Violation :=
  let e := p.1
  let s := p.2
  (if s.flow < 0 then #[⟨.negativeFlow, e.id, some s.flow⟩] else #[])
  ++ (if s.flow > e.capacity then #[⟨.capacityExceeded, e.id, some e.capacity⟩] else #[])
  ++ (if s.heat < 0 || s.heat > spec.boilingTemperature * s.flow then
        #[⟨.heatOutOfRange, e.id, none⟩] else #[])

/-- 辺ごとの検査。 -/
def edgeViolations (spec : Spec) (st : State) : Array Violation :=
  (spec.pairs st).flatMap (edgeToViolations spec)

-- 1 個のノードについての違反。種別によって収支の形が変わる。
def nodeToViolations (spec : Spec) (pairs : Array EdgePair) (heaterPower : Int)
    (n : Node) : Array Violation :=
  let (fin, hin) := inflow pairs n.id
  let (fout, hout) := outflow pairs n.id
  match n.kind with
  | .source =>
    -- 流出する水はすべて給水温度。供給量そのものは自由。
    let residual := hout - spec.coldTemperature * fout
    if residual != 0 then #[⟨.energyImbalance, n.id, some residual⟩] else #[]
  | .heater =>
    (if fin != fout then #[⟨.massImbalance, n.id, some (fin - fout)⟩] else #[])
    ++ (let residual := hin + heaterPower - hout
        if residual != 0 then #[⟨.energyImbalance, n.id, some residual⟩] else #[])
  | .tank =>
    (if fin != fout then #[⟨.massImbalance, n.id, some (fin - fout)⟩] else #[])
    ++ (let residual := hin - hout
        if residual != 0 then #[⟨.energyImbalance, n.id, some residual⟩] else #[])
  | .sink =>
    (if fin != spec.demand then #[⟨.demandUnsatisfied, n.id, some spec.demand⟩] else #[])
    ++ (if 0 < fin && hin < spec.requiredTemperature * fin then
          #[⟨.outletTemperatureTooLow, n.id, some spec.requiredTemperature⟩] else #[])

/-- ノードごとの検査。種別によって収支の形が変わる。 -/
def nodeViolations (spec : Spec) (st : State) : Array Violation :=
  let pairs := spec.pairs st
  spec.nodes.flatMap (nodeToViolations spec pairs st.heaterPower)

/-- ヒーター出力の検査。`heater` ノードはちょうど 1 個ある前提。 -/
def heaterPowerViolations (spec : Spec) (st : State) : Array Violation :=
  match spec.nodes.find? (fun n => n.kind == .heater) with
  | none => #[]
  | some n =>
    if st.heaterPower < 0 || st.heaterPower > spec.heaterMax then
      #[⟨.heaterPowerExceeded, n.id, some spec.heaterMax⟩]
    else #[]

/-- 蛇口の水温。流入が無いときは未定義（`none`）。 -/
def outletTemperature (spec : Spec) (st : State) : Option Rat :=
  match spec.nodes.find? (fun n => n.kind == .sink) with
  | none => none
  | some n =>
    let (fin, hin) := inflow (spec.pairs st) n.id
    if fin == 0 then none else some (Rat.divInt hin fin)

/-! ## 判定結果 -/

/-- 検証の結果。 -/
structure Verdict where
  /-- `(code, target)` の昇順に並べた違反。 -/
  violations : Array Violation
  /-- 蛇口の水温。流入が無ければ `none`。 -/
  outletTemperature : Option Rat
  deriving Inhabited

/-- 仕様を満たすか。 -/
def Verdict.feasible (v : Verdict) : Bool :=
  v.violations.isEmpty

/-- 違反の順序。`(code, target)` の昇順。 -/
def compareViolation (a b : Violation) : Ordering :=
  match String.compare a.code.toString b.code.toString with
  | .lt => .lt
  | .gt => .gt
  | .eq => String.compare a.target b.target

/-- `qsort` に渡す比較（昇順）。 -/
def violationLe (a b : Violation) : Bool :=
  match compareViolation a b with
  | .gt => false
  | _ => true

/-- 仕様と運転状態を突き合わせる。 -/
def Spec.verify (spec : Spec) (st : State) : Verdict :=
  let violations :=
    (edgeViolations spec st) ++ (nodeViolations spec st) ++ (heaterPowerViolations spec st)
  { violations := violations.qsort violationLe, outletTemperature := outletTemperature spec st }

/-! ## JSON 表現 -/

/-- 違反 1 件のワイヤー表現。 -/
def violationToJson (v : Violation) : Json :=
  Json.mkObj
    [ ("code", Json.str v.code.toString)
    , ("target", Json.str v.target)
    , ("detail", match v.detail with
        | some n => toJson n
        | none => Json.null)
    ]

/-- 有理数のワイヤー表現。`Rat` は既に正規化されている（`den > 0`, 既約）。 -/
def ratToJson (q : Rat) : Json :=
  Json.mkObj [("num", toJson q.num), ("den", toJson q.den)]

/-- 判定結果のワイヤー表現。 -/
def verdictToJson (v : Verdict) : Json :=
  Json.mkObj
    [ ("feasible", Json.bool v.feasible)
    , ("violations", Json.arr (v.violations.map violationToJson))
    , ("derived",
        Json.mkObj
          [ ("outletTemperature", match v.outletTemperature with
              | some q => ratToJson q
              | none => Json.null)
          ])
    ]

/-- モデル評価。入力を復号し、検証結果を JSON にして返す。 -/
def evaluate (input : Json) : Except ErrorValue Json := do
  let (spec, st) ← decodeInput input
  return verdictToJson (spec.verify st)

end LeanTrial
