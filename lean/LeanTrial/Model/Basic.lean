import Lean
import LeanTrial.Basic

open Lean

/-!
# モデル本体

Python 側 `python/src/lean_trial/model.py` と**同じ意味論**を持つ実装。

現時点ではドメイン未決定のため恒等関数の仮実装。
ドメインが決まったら、この `evaluate` だけを差し替える
（入出力の形＝ `spec/protocol.md` は変えない）。
-/

namespace LeanTrial

/-- モデル評価。成功は `.ok`、失敗は `.error` を値として返す。 -/
def evaluate (input : Json) : Except ErrorValue Json :=
  -- TODO(domain): ドメイン決定後、実際の意味論に置き換える。
  .ok input

end LeanTrial
