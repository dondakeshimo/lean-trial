import Lean
import LeanTrial.Basic
import LeanTrial.Model.Basic
import LeanTrial.Bridge.JsonLines

open Lean LeanTrial

/-!
# モデルの意味論

`LeanTrial.evaluate` の定義と、その性質。

現時点の実装は恒等関数（ドメイン未決定のための仮置き）。
ドメインが決まったら `evaluate` を差し替え、ここの性質を実際の仕様に置き換える。
-/

namespace LeanTrial

/-- 仮実装は成功しか返さない。 -/
theorem evaluate_placeholder_ok (j : Json) : evaluate j = .ok j := by
  rfl

/-- `lake build` の時点で実行される軽量アサーション。 -/
example : (evaluate (Json.str "x")).isOk = true := by decide

#guard (respond "{\"input\":{\"a\":1}}").compress == "{\"kind\":\"ok\",\"value\":{\"a\":1}}"
-- 注意: `Json.compress` はオブジェクトのキーをアルファベット順に並べるため、
-- 文字列の前方一致では検査しない。キー引きで検査する。
#guard ((respond "not json").getObjVal? "kind").toOption == some (Json.str "error")
#guard ((respond "{\"other\":1}").getObjVal? "kind").toOption == some (Json.str "error")
#guard ((respond "not json").getObjVal? "code").toOption == some (Json.str "invalidInput")

end LeanTrial
