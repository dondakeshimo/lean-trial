import Lean
import LeanTrial.Basic
import LeanTrial.Model.Basic
import LeanTrial.Model.Verify

open Lean

/-!
# JSON Lines 境界面

1 行 1 リクエストのストリーム処理。Python 側 `python/src/lean_trial/lean_cli.py` が
このプロトコルで Lean 実行ファイルを叩く（詳細は `docs/spec/protocol.md`）。

ここだけが「外界」に触れる層。`Model/` と `Proof/` は I/O を持たず、
`Proof/` はこのモジュールに依存しない（依存の向きは `Proof/` → `Model/` の一方向）。
-/

namespace LeanTrial

/-- 1 リクエスト行（`{"input": ...}`）から `input` を取り出す。 -/
def requestInput (request : Json) : Except ErrorValue Json :=
  match request.getObjVal? "input" with
  | .ok input => .ok input
  | .error _ => .error { code := .invalidInput, message := "missing required field: input" }

/-- 1 行を 1 レスポンス行に変換する。例外は投げず、常に JSON を返す。 -/
def respond (line : String) : Json :=
  match Json.parse line with
  | .error message =>
    (Result.error { code := .invalidInput, message := s!"invalid JSON: {message}" }).toJson
  | .ok request =>
    match requestInput request with
    | .error e => (Result.error e).toJson
    | .ok input =>
      match evaluate input with
      | .ok value => (Result.ok value).toJson
      | .error e => (Result.error e).toJson

end LeanTrial
