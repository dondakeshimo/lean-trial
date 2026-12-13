# 0004. 証明を Proof/ に改名し、ワイヤー検査を LeanTrialTest に分離する

- 状態: 採用
- 日付: 2026-12-13
- 関連: [0001](0001_verifier_api_spec.md), [0002](0002_spec_layout_and_violation_codes.md), `AGENTS.md`

## 背景

`lean/LeanTrial/` の依存グラフは次の深さになっていた（循環なし）。

| module | 深さ | import 先 |
| --- | --- | --- |
| `LeanTrial.Basic` | 0 | `Lean` のみ |
| `LeanTrial.Model.Basic` | 1 | Basic |
| `LeanTrial.Model.Verify` | 2 | Basic, Model.Basic |
| `LeanTrial.Bridge.JsonLines` | 3 | + Model.Verify |
| `LeanTrial.Spec.Basic` | 4 | + Bridge.JsonLines |

これを見て「最も抽象度が高いはずの `Spec` が全モジュールに依存している」と読めたが、
これは 2 つの別々の問題が重なった錯覚だった。

**第一に、名前。** `Spec` が 3 つのものを指していた。

1. `structure Spec` — 機器仕様（`Model/Basic.lean`）
2. `def Spec.verify` — 検証器の意味論そのもの（`Model/Verify.lean`）。これが本物の「spec」
3. `LeanTrial.Spec.*` — 定理と `#guard`（`Spec/Basic.lean`）

仕様の意味論は `Model/` にあり、`Spec/` には証明が入っていた。名前が実態と逆で、
しかも `def Spec.verify` はドメイン型 `Spec` の名前空間に生えているので `LeanTrial.Spec`
と 1 語違いで並ぶ。Lean では定理は対象のモデルより後に来るのが唯一可能な向きであり、
依存数は抽象度ではなく「capstone かどうか」を表す。名前がその読み違いを誘っていた。

**第二に、余計な依存辺。** `Spec/Basic.lean` が `Bridge.JsonLines` を import していたのは、
定理のためではなく `respond` を叩くヘルパ 4 個と `#guard` 6 個のためだけだった。
定理（`feasible_eq_isEmpty`、`mix_temperature_between`、`heater_power_lower_bound`）は
`Verdict` / `inflow` / `Int` しか触らない。結果、**ワイヤー表現を変えると無関係な定理ファイルが
ビルドできなくなる**。`Bridge/JsonLines.lean` の「`Model/` と `Spec/` は I/O を持たない」という
説明も、実際の import 辺と食い違っていた。

## 検討した選択肢

### 案 A: 現状維持（`Spec/` のまま、`Bridge/` 依存も許容）

- 利点: 変更がゼロ
- 欠点: 命名の衝突が残る
- 欠点: 定理がプロトコルに縛られたまま。`docs/spec/protocol.md` を触るたびに定理側が壊れる
- 判断: 却下

### 案 B: `Proof/` に改名し、ワイヤー検査を `Proof/Wire.lean` に分ける

- 利点: 命名は直る
- 欠点: `LeanTrialTest/Main.lean` に `topField` / `valueField` / `hasFeasible` /
  `violationCodes` / `derivedNum` が既にあり、2 つ目の JSON ヘルパ群を複製することになる
- 欠点: 同じ検査が `checks`（実行時）と `#guard`（ビルド時）の 2 箇所に散る
- 判断: 却下

### 案 C: `Proof/` に改名し、ワイヤー検査は `LeanTrialTest/Main.lean` に寄せる

- 利点: 命名が実態と一致する（＝モデルについての証明）
- 利点: 定理ファイルがプロトコルから独立する
- 利点: 既存のヘルパを再利用でき、JSON を引くコードが 1 箇所に集まる
- 欠点: 証明（`Proof/`）と境界での確認（`LeanTrialTest/`）が物理的に離れる
- 判断: **採用**

### 案 D: 検証器の名前も `Spec.verify` → `verify` にする

- 利点: `Spec` の意味がさらに絞られる
- 欠点: ドメイン型 `Spec` のメソッドであることは自然で、Python 側の `spec.verify` とも対応する
- 判断: 却下（今回は構造だけ直す）

## 決定

1. `lean/LeanTrial/Spec/` を `lean/LeanTrial/Proof/` に改名する
   （`LeanTrial.Spec.Basic` → `LeanTrial.Proof.Basic`）。
2. `Proof/` の import は `LeanTrial.Basic` と `LeanTrial.Model.Verify` だけにする。
   `Bridge/` を import しない。
3. ワイヤー表現に触る `#guard` は `LeanTrialTest/Main.lean` に置く。`#guard` は
   elaboration 時に評価されるので、`lake build` での検査は失われない
   （`lean-trial-test` は `defaultTargets` に入っている）。
4. 定義に付随する `simp` 補題（`inflow_empty`、`outflow_empty`）は
   `Model/Verify.lean` の定義直後に移す。`Proof/` を import しない利用者にも効く。
5. 依存の向きを `AGENTS.md` の規約に明記する: `Proof/` → `Model/` → `Basic` の一方向で、
   `Proof/` は `Bridge/` に依存しない。逆向きの import は禁止。
6. `structure Spec`（ドメイン型）と `Spec.verify`（検証器）の名前は変えない。

## 帰結

良くなること:

- 依存グラフの深さが層の意味と一致する。`Proof/` は境界を知らずに済む
- プロトコルを変えたときに壊れるのは `LeanTrialTest` だけで、定理は無傷
- 「Spec」が指すものが 2 つ（ドメイン型 / 検証器メソッド）に絞られ、フォルダ名との衝突が消える
- ワイヤー表現を引くヘルパが `LeanTrialTest/Main.lean` の 1 箇所に集まる

悪くなること / 受け入れるトレードオフ:

- ビルド時の `#guard` の失敗が `LeanTrialTest.Main` に出る。定理ファイルではないので、
  証明の破綻と境界の破綻をエラーメッセージだけで見分けることはできない
- 定理（`Proof/`）とその境界での確認（`LeanTrialTest/`）が物理的に離れる。両方見る必要がある
- `#guard` と `checks` は同じ主張を 2 通りの方法で書いている（ビルド時と実行時）

後で必要になる作業:

- `Proof/Basic.lean` が肥大したら関心ごとに分割する（例: `Proof/Mix.lean`、`Proof/Heater.lean`）
- `#guard` と `checks` の二重管理がつらくなったら、`checks` から `#guard` を生成する仕組みを検討する
