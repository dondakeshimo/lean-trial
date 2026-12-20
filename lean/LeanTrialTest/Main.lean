import Lean
import LeanTrial

/-!
# `lean-trial-test` 実行ファイル

Lean 単体で完結する自己テスト。成功なら exit 0、失敗なら exit 1。

注意: `Json.compress` はキーをアルファベット順に並べるので、
レスポンスの検査は文字列前方一致ではなくキー引きで行う。
-/

open Lean LeanTrial

namespace Test

/-- トップレベルのフィールドを引く。 -/
def topField (line field : String) : Option Json :=
  match (respond line).getObjVal? field with
  | .ok value => some value
  | .error _ => none

/-- `value` の中のフィールドを引く。 -/
def valueField (line field : String) : Option Json :=
  match topField line "value" with
  | some value =>
    match value.getObjVal? field with
    | .ok v => some v
    | .error _ => none
  | none => none

/-- `kind` が期待値か。 -/
def hasKind (line : String) (expected : String) : Bool :=
  topField line "kind" == some (Json.str expected)

/-- `code` が期待値か。 -/
def hasCode (line : String) (expected : String) : Bool :=
  topField line "code" == some (Json.str expected)

/-- `value.feasible` が期待値か。 -/
def hasFeasible (line : String) (expected : Bool) : Bool :=
  valueField line "feasible" == some (Json.bool expected)

/-- 違反コードの一覧。 -/
def violationCodes (line : String) : List String :=
  match valueField line "violations" with
  | some v =>
    match v.getArr? with
    | .ok arr =>
      arr.toList.filterMap fun o =>
        match o.getObjVal? "code" with
        | .ok c => c.getStr?.toOption
        | .error _ => none
    | .error _ => []
  | none => []

/-- 違反コードに `expected` が含まれるか。 -/
def hasViolation (line : String) (expected : String) : Bool :=
  (violationCodes line).contains expected

/-- 蛇口の水温の分子。 -/
def derivedNum (line : String) : Option Int :=
  match valueField line "derived" with
  | some derived =>
    match (derived.getObjVal? "outletTemperature").toOption with
    | some t =>
      match (t.getObjVal? "num").toOption with
      | some n => (Json.getInt? n).toOption
      | none => none
    | none => none
  | none => none

/-- 共通の `spec`。tap / heater / faucet の 3 ノード、3 辺。 -/
def specJson : String :=
  r#""spec":{"coldTemperature":15,"boilingTemperature":100,"requiredTemperature":60,"demand":200,"heaterMax":20000,"nodes":[{"id":"tap","kind":"source"},{"id":"heater","kind":"heater"},{"id":"faucet","kind":"sink"}],"edges":[{"id":"e1","from":"tap","to":"faucet","capacity":400},{"id":"e2","from":"tap","to":"heater","capacity":300},{"id":"e4","from":"heater","to":"faucet","capacity":300}]}"#

/-- `spec` と `state` を組み合わせて 1 リクエスト行にする。 -/
def requestWith (spec state : String) : String :=
  "{\"input\":{" ++ spec ++ ",\"state\":" ++ state ++ "}}"

/-- 共通の `spec` と、与えられた `state` でリクエスト行を作る。 -/
def request (state : String) : String :=
  requestWith specJson state

/-- 仕様を満たす運転状態。蛇口の水温は 75 °C。 -/
def okState : String :=
  r#"{"edges":[{"flow":0,"heat":0},{"flow":200,"heat":3000},{"flow":200,"heat":15000}],"heaterPower":12000}"#

/-- 蛇口が冷たい運転状態。蛇口の水温は 30 °C。 -/
def tooColdState : String :=
  r#"{"edges":[{"flow":0,"heat":0},{"flow":200,"heat":3000},{"flow":200,"heat":6000}],"heaterPower":3000}"#

/-- 容量を超える運転状態。 -/
def overflowState : String :=
  r#"{"edges":[{"flow":0,"heat":0},{"flow":200,"heat":3000},{"flow":400,"heat":30000}],"heaterPower":27000}"#

/-- ヒーター出力が上限を超える運転状態。 -/
def hotHeaterState : String :=
  r#"{"edges":[{"flow":0,"heat":0},{"flow":200,"heat":3000},{"flow":200,"heat":15000}],"heaterPower":30000}"#

/-- `state.edges` の長さが足りない運転状態。 -/
def shortState : String :=
  r#"{"edges":[{"flow":0,"heat":0},{"flow":200,"heat":3000}],"heaterPower":12000}"#

/-- 未知のノード種別を含む `spec`。 -/
def unknownKindSpec : String :=
  r#""spec":{"coldTemperature":15,"boilingTemperature":100,"requiredTemperature":60,"demand":200,"heaterMax":20000,"nodes":[{"id":"tap","kind":"pond"},{"id":"heater","kind":"heater"},{"id":"faucet","kind":"sink"}],"edges":[]}"#

/-- 未知のノードを参照する辺を含む `spec`。 -/
def danglingEdgeSpec : String :=
  r#""spec":{"coldTemperature":15,"boilingTemperature":100,"requiredTemperature":60,"demand":200,"heaterMax":20000,"nodes":[{"id":"tap","kind":"source"},{"id":"heater","kind":"heater"},{"id":"faucet","kind":"sink"}],"edges":[{"id":"e1","from":"tap","to":"sea","capacity":400}]}"#

/-- `spec.demand` が負の `spec`（#9）。 -/
def negativeDemandSpec : String :=
  r#""spec":{"coldTemperature":15,"boilingTemperature":100,"requiredTemperature":60,"demand":-1,"heaterMax":20000,"nodes":[{"id":"tap","kind":"source"},{"id":"heater","kind":"heater"},{"id":"faucet","kind":"sink"}],"edges":[]}"#

/-- `spec.requiredTemperature < spec.coldTemperature` の `spec`（#10）。 -/
def requiredBelowColdSpec : String :=
  r#""spec":{"coldTemperature":15,"boilingTemperature":100,"requiredTemperature":10,"demand":200,"heaterMax":20000,"nodes":[{"id":"tap","kind":"source"},{"id":"heater","kind":"heater"},{"id":"faucet","kind":"sink"}],"edges":[]}"#

/-- `spec.requiredTemperature > spec.boilingTemperature` の `spec`（#11）。 -/
def requiredAboveBoilingSpec : String :=
  r#""spec":{"coldTemperature":15,"boilingTemperature":100,"requiredTemperature":150,"demand":200,"heaterMax":20000,"nodes":[{"id":"tap","kind":"source"},{"id":"heater","kind":"heater"},{"id":"faucet","kind":"sink"}],"edges":[]}"#

/-- 空の `state`（辺の長さが合わない）。 -/
def emptyState : String :=
  r#"{"edges":[],"heaterPower":0}"#

def checks : List (String × Bool) :=
  [ ("ok: 仕様を満たす", hasKind (request okState) "ok" && hasFeasible (request okState) true)
  , ("ok: 違反なし", violationCodes (request okState) == [])
  , ("ok: 蛇口の水温は 75", derivedNum (request okState) == some 75)
  , ("violation: 要求温度に届かない",
      hasFeasible (request tooColdState) false &&
        hasViolation (request tooColdState) "outletTemperatureTooLow")
  , ("violation: 蛇口の水温は 30", derivedNum (request tooColdState) == some 30)
  , ("violation: 容量超過",
      hasFeasible (request overflowState) false &&
        hasViolation (request overflowState) "capacityExceeded")
  , ("violation: ヒーター出力超過",
      hasFeasible (request hotHeaterState) false &&
        hasViolation (request hotHeaterState) "heaterPowerExceeded")
  , ("error: JSON として不正", hasKind "{oops" "error" && hasCode "{oops" "invalidInput")
  , ("error: input 欠落", hasKind "{\"x\":1}" "error" && hasCode "{\"x\":1}" "invalidInput")
  , ("error: input が object でない",
      hasKind "{\"input\":42}" "error" && hasCode "{\"input\":42}" "invalidInput")
  , ("error: spec 欠落",
      hasKind "{\"input\":{\"state\":{}}}" "error" &&
        hasCode "{\"input\":{\"state\":{}}}" "invalidInput")
  , ("error: state.edges の長さ不一致", hasCode (request shortState) "invalidInput")
  , ("error: 未知のノード種別", hasCode (requestWith unknownKindSpec emptyState) "invalidInput")
  , ("error: 未知のノードを参照する辺",
      hasCode (requestWith danglingEdgeSpec emptyState) "invalidInput")
  , ("error: demand が負", hasCode (requestWith negativeDemandSpec emptyState) "invalidInput")
  , ("error: required < cold",
      hasCode (requestWith requiredBelowColdSpec emptyState) "invalidInput")
  , ("error: required > boiling",
      hasCode (requestWith requiredAboveBoilingSpec emptyState) "invalidInput")
  ]

end Test

/-! ## ビルド時に走る検査

`lake build` の時点で評価される。実行時の `Test.checks` と違い、こちらは
**コンパイルが通ること自体**が検査になる。ワイヤー表現に触るので、証明を置く
`Proof/` ではなくここに置く（`docs/adr/0004`）。 -/

#guard Test.hasKind (Test.request Test.okState) "ok"
#guard Test.hasFeasible (Test.request Test.okState) true
#guard Test.violationCodes (Test.request Test.okState) == []
#guard Test.derivedNum (Test.request Test.okState) == some 75
#guard Test.hasFeasible (Test.request Test.tooColdState) false
#guard Test.hasViolation (Test.request Test.tooColdState) "outletTemperatureTooLow"
#guard Test.derivedNum (Test.request Test.tooColdState) == some 30
#guard Test.hasViolation (Test.request Test.overflowState) "capacityExceeded"
#guard Test.hasViolation (Test.request Test.hotHeaterState) "heaterPowerExceeded"
#guard Test.hasKind "{oops" "error" && Test.hasCode "{oops" "invalidInput"
#guard Test.hasCode (Test.requestWith Test.negativeDemandSpec Test.emptyState) "invalidInput"
#guard Test.hasCode (Test.requestWith Test.requiredBelowColdSpec Test.emptyState) "invalidInput"
#guard Test.hasCode (Test.requestWith Test.requiredAboveBoilingSpec Test.emptyState) "invalidInput"

def main : IO UInt32 := do
  let mut failures : Nat := 0
  for (name, ok) in Test.checks do
    let status := if ok then "pass" else "FAIL"
    IO.println s!"[{status}] {name}"
    if !ok then
      failures := failures + 1
  if failures == 0 then
    IO.println s!"{Test.checks.length} checks passed"
    return 0
  else
    IO.eprintln s!"{failures} check(s) failed"
    return 1
