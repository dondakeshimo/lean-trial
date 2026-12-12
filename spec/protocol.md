# プロトコル仕様

Lean と Python の間の**唯一の結合点**。片方が他方を import することはない。
両者が同じ入力列を受け取り、同じ結果列を返すことを比較する（差分テスト）。

- Lean 側の実装: `lean/LeanTrial/Basic.lean`（語彙）、`lean/LeanTrial/Bridge/JsonLines.lean`（境界面）、`lean/LeanTrial/Model/Basic.lean`（意味論）
- Python 側の実装: `python/src/lean_trial/protocol.py`、`python/src/lean_trial/lean_cli.py`、`python/src/lean_trial/model.py`

## 転送形式

**JSON Lines**。1 行 = 1 ケース。UTF-8。

### リクエスト（呼び出し側 → モデル）

```json
{"input": <任意の JSON>}
```

- `input` は必須。無ければ `invalidInput` エラーになる。

### レスポンス（モデル → 呼び出し側）

成功:

```json
{"kind": "ok", "value": <任意の JSON>}
```

失敗:

```json
{"kind": "error", "code": "<エラーコード>", "message": "<人間向けの説明>"}
```

## エラーコード

| code | 意味 |
| --- | --- |
| `invalidInput` | 入力がスキーマに合わない（JSON として不正、必須フィールド欠落など） |
| `unimplemented` | まだ実装されていない入力 |
| `internal` | モデル内部の想定外 |

Lean 側は `LeanTrial.ErrorCode`、Python 側は `lean_trial.protocol.ErrorCode`
（`Literal`）で定義されている。**追加するときは両方と本表を同時に更新する**。

## ストリームの規則

- 1 行 1 リクエスト、レスポンスも 1 行。**順序は保存される**。
- 空行（空白のみの行を含む）は**終端**として扱い、以降は読まない。
- モデルは 1 リクエストにつき必ず 1 レスポンスを返す。例外は投げず、
  失敗も `kind: "error"` の値として返す（Cedar 方式）。
- 1 ケースごとにプロセスを起動せず、**1 プロセスでバッチ処理**する。
  （`lean_trial.lean_cli.run` がこの前提で実装されている。）

## 比較規則

`lean_trial.differential.compare` の規則:

1. 正常系は `value` の**値**が等しいこと。
2. 異常系は `code` が等しく、かつ `message` も等しいこと。
3. 片方だけ結果が無い（件数不一致）も不一致として報告する。

値の比較（`lean_trial.json_equal.json_equal`）:

- オブジェクトの**キー順は無視**する。
- `bool` と数値は区別する（`true` と `1` は等しくない）。
- 数値同士は値で比較する（`1` と `1.0` は等しい）。

## 実装上の注意

- **Lean の `Json.compress` はオブジェクトのキーをアルファベット順に並べる。**
  そのため出力文字列の前方一致で検査してはならない。キー引き（`getObjVal?`）で
  検査すること。Python 側は `json.loads` してから比較するので影響を受けない。
- `message` の文言一致は厳しめの規則。ドメインが決まって文言が安定しない場合は
  「`code` のみ一致」に緩めることを検討する（その場合は本ファイルと
  `differential.compare` を同時に更新する）。

## 未決定

- 対象ドメイン（何の意味論を 2 実装で持つか）
- corpus の持ち方（手書き固定ケース / 生成 / 両方）
- 現時点のモデルは**恒等関数**（`evaluate input = ok input`）の仮実装。
