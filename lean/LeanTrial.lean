import LeanTrial.Basic
import LeanTrial.Model.Basic
import LeanTrial.Model.Verify
import LeanTrial.Bridge.JsonLines
import LeanTrial.Spec.Basic

/-!
# LeanTrial

Lean を「検証器」として Python 実装と突き合わせるためのモデル。

`lean/` と `python/` は同格であり、片方が他方を呼び出す関係にはない。
唯一の結合点は `docs/spec/protocol.md` で定義した JSON Lines の入出力契約。

レイヤ:

- `LeanTrial.Basic`            : 結果・エラーの型と JSON 表現（プロトコルの語彙）
- `LeanTrial.Model.Basic`      : ドメイン型と入力の復号（スキーマ検査）
- `LeanTrial.Model.Verify`     : 検証器の意味論。I/O を持たない
- `LeanTrial.Bridge.JsonLines` : 1 行 1 リクエストの境界面
- `LeanTrial.Spec.Basic`       : 性質の証明と `#guard`（`lake build` 時に検査される）
-/
