import LeanTrial.Basic
import LeanTrial.Model.Basic
import LeanTrial.Model.Verify
import LeanTrial.Model.WellFormed
import LeanTrial.Bridge.JsonLines
import LeanTrial.Proof.Basic
import LeanTrial.Proof.Verify
import LeanTrial.Proof.Witness
import LeanTrial.Proof.CrossCheck
import LeanTrial.Proof.Aggregate

/-!
# LeanTrial

Lean を「検証器」として Python 実装と突き合わせるためのモデル。

`lean/` と `python/` は同格であり、片方が他方を呼び出す関係にはない。
唯一の結合点は `docs/spec/protocol.md` で定義した JSON Lines の入出力契約。

レイヤ:

- `LeanTrial.Basic`            : 結果・エラーの型と JSON 表現（プロトコルの語彙）
- `LeanTrial.Model.Basic`      : ドメイン型と入力の復号（スキーマ検査）
- `LeanTrial.Model.Verify`     : 検証器の意味論。I/O を持たない
- `LeanTrial.Model.WellFormed` : 検証器が前提にしている構造の不変条件
- `LeanTrial.Bridge.JsonLines` : 1 行 1 リクエストの境界面
- `LeanTrial.Proof.Basic`      : モデルに依存しない算術的な事実
- `LeanTrial.Proof.Verify`     : `verify` の出力についての定理
- `LeanTrial.Proof.Witness`    : 仮定の非空虚性の証人
- `LeanTrial.Proof.CrossCheck` : `verify` の出力どうしのクロスチェック
- `LeanTrial.Proof.Aggregate`  : 集計補題と系全体の収支・ヒーター下界
-/
