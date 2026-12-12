import Lean
import LeanTrial

/-!
# `lean-trial-test` 実行ファイル

Lean 単体で完結する自己テスト。成功なら exit 0、失敗なら exit 1。

注意: `Json.compress` はキーをアルファベット順に並べるので、
レスポンスの検査は文字列前方一致ではなくキー引きで行う。
-/

open Lean LeanTrial

/-- `kind` が期待値か。 -/
def hasKind (line : String) (expected : String) : Bool :=
  ((respond line).getObjVal? "kind").toOption == some (Json.str expected)

/-- `value` が期待値か。 -/
def hasValue (line : String) (expected : Json) : Bool :=
  ((respond line).getObjVal? "value").toOption == some expected

/-- `code` が期待値か。 -/
def hasCode (line : String) (expected : String) : Bool :=
  ((respond line).getObjVal? "code").toOption == some (Json.str expected)

def checks : List (String × Bool) :=
  [ ("ok: 入力をそのまま返す", hasValue "{\"input\":42}" (Json.num 42))
  , ("error: JSON として不正", hasKind "{oops" "error" && hasCode "{oops" "invalidInput")
  , ("error: input 欠落", hasKind "{\"x\":1}" "error" && hasCode "{\"x\":1}" "invalidInput")
  ]

def main : IO UInt32 := do
  let mut failures : Nat := 0
  for (name, ok) in checks do
    let status := if ok then "pass" else "FAIL"
    IO.println s!"[{status}] {name}"
    if !ok then
      failures := failures + 1
  if failures == 0 then
    IO.println s!"{checks.length} checks passed"
    return 0
  else
    IO.eprintln s!"{failures} check(s) failed"
    return 1
