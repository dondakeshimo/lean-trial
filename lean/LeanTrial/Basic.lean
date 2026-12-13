import Lean

open Lean

/-!
# LeanTrial

Lean を「検証器」として Python 実装と突き合わせるためのモデル。

`lean/` と `python/` は同格であり、片方が他方を呼び出す関係にはない。
唯一の結合点は `docs/spec/protocol.md` で定義した JSON Lines の入出力契約。
-/

namespace LeanTrial

/-- モデルが返せるエラーの種類。Python 側の `ErrorCode` と同じ値を保つ。 -/
inductive ErrorCode where
  | invalidInput
  | unimplemented
  | internal
  deriving Repr, BEq, ToJson, FromJson, Inhabited

/-- エラーは例外ではなく値として返す（Cedar 方式）。 -/
structure ErrorValue where
  code : ErrorCode
  message : String
  deriving Repr, BEq, ToJson, FromJson, Inhabited

/-- モデル評価の結果。成功も失敗も JSON に落ちる。 -/
inductive Result where
  | ok (value : Json)
  | error (error : ErrorValue)
  deriving BEq, Inhabited

namespace Result

/-- ワイヤー表現。`{"kind": "ok", "value": ...}` または
`{"kind": "error", "code": ..., "message": ...}`。 -/
def toJson : Result → Json
  | .ok value => Json.mkObj [("kind", Json.str "ok"), ("value", value)]
  | .error e =>
    Json.mkObj
      [ ("kind", Json.str "error")
      , ("code", Lean.toJson e.code)
      , ("message", Json.str e.message)
      ]

end Result

end LeanTrial
