# プロトコル仕様

Lean と Python の間の**唯一の結合点**。片方が他方を import することはない。
両者が同じ入力列を受け取り、同じ結果列を返すことを比較する（差分テスト）。

- Lean 側の実装: `lean/LeanTrial/Basic.lean`（語彙）、`lean/LeanTrial/Bridge/JsonLines.lean`（境界面）、`lean/LeanTrial/Model/Basic.lean`（入力の復号）、`lean/LeanTrial/Model/Verify.lean`（意味論）
- Python 側の実装: `python/src/lean_trial/protocol.py`、`python/src/lean_trial/lean_cli.py`、`python/src/lean_trial/model.py`

## 転送形式

**JSON Lines**。1 行 = 1 ケース。UTF-8。

### リクエスト（呼び出し側 → モデル）

```json
{"input": <任意の JSON>}
```

- `input` は必須。無ければ `invalidInput` エラーになる。
- `input` の中身はドメインが決める（下記「ドメイン」）。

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

エラーコードは **プロトコル上の異常** だけを表す。ドメイン上の「仕様を満たさない」は
エラーではなく `kind: "ok"` の値として返す（下記「違反コード」）。

---

## ドメイン: 給湯システムの仕様検証

モデルは**検証器**である。機器仕様（`spec`）と運転状態（`state`）を受け取り、
運転状態が仕様を満たすかを判定する。**最適化はしない**。

### 入力

```json
{
  "spec": {
    "coldTemperature": 15,
    "boilingTemperature": 100,
    "requiredTemperature": 60,
    "demand": 300,
    "heaterMax": 20000,
    "nodes": [
      {"id": "tap",    "kind": "source"},
      {"id": "heater", "kind": "heater"},
      {"id": "tank",   "kind": "tank"},
      {"id": "faucet", "kind": "sink"}
    ],
    "edges": [
      {"id": "e1", "from": "tap",   "to": "faucet", "capacity": 400},
      {"id": "e2", "from": "tap",   "to": "heater", "capacity": 300},
      {"id": "e3", "from": "tap",   "to": "tank",   "capacity": 200},
      {"id": "e4", "from": "heater", "to": "faucet", "capacity": 300},
      {"id": "e5", "from": "heater", "to": "tank",   "capacity": 200},
      {"id": "e6", "from": "tank",   "to": "faucet", "capacity": 200}
    ]
  },
  "state": {
    "edges": [
      {"flow": 0, "heat": 0},
      {"flow": 200, "heat": 3000},
      {"flow": 0, "heat": 0},
      {"flow": 200, "heat": 12000},
      {"flow": 0, "heat": 0},
      {"flow": 0, "heat": 0}
    ],
    "heaterPower": 9000
  }
}
```

- `state.edges` は `spec.edges` と **同じ長さ・同じ順序**。位置で対応する
- 未知のフィールドは無視する（前方互換のため）

### 単位

| 量 | フィールド | 単位 | 型 |
| --- | --- | --- | --- |
| 質量流量 | `flow` | g/s | 整数 |
| 熱流量 | `heat` | °C·g/s | 整数 |
| 温度 | `*Temperature` | °C | 整数 |
| ヒーター出力 | `heaterPower` | °C·g/s | 整数 |

熱流量は `c_p` を吸収した値である。**浮動小数は使わない**（Lean `Int` / Python `int`）。

識別子（`nodes[].id`, `edges[].id`）は空でなく、`[A-Za-z0-9_-]+` に一致すること。
これは Lean と Python で文字列の順序を一致させるための制約でもある。

### ノード種別

| kind | 個数 | 質量収支 | 熱収支 |
| --- | --- | --- | --- |
| `source` | 1 個以上 | なし（供給量は自由） | `Σ_out heat = coldTemperature · Σ_out flow` |
| `heater` | ちょうど 1 個 | `Σ_in flow = Σ_out flow` | `Σ_in heat + heaterPower = Σ_out heat` |
| `tank` | 0 個以上 | `Σ_in flow = Σ_out flow` | `Σ_in heat = Σ_out heat` |
| `sink` | ちょうど 1 個 | `Σ_in flow = demand` | `Σ_in heat ≥ requiredTemperature · Σ_in flow` |

`source` は流入辺を持たず、`sink` は流出辺を持たない。

### 入力の妥当性（`invalidInput`）

以下を**上から順に**適用し、最初に失敗したものをエラーとして返す。
`spec` を全部読んでから `state` を読む（**この順序が `message` の一致条件になる**）。

| # | 条件 | message |
| --- | --- | --- |
| 1 | `input` が object でない | `wrong type: input (expected object)` |
| 2 | `spec` が無い | `missing field: spec` |
| 3 | `spec` が object でない | `wrong type: spec (expected object)` |
| 4 | `spec.coldTemperature` が無い / 整数でない | `missing field: ...` / `wrong type: spec.coldTemperature (expected integer)` |
| 5 | `spec.boilingTemperature` 同上 | 同上 |
| 6 | `spec.requiredTemperature` 同上 | 同上 |
| 7 | `spec.demand` 同上 | 同上 |
| 8 | `spec.heaterMax` 同上 | 同上 |
| 9 | `spec.demand` が負 | `spec.demand: must not be negative` |
| 10 | `spec.requiredTemperature < spec.coldTemperature` | `spec.requiredTemperature: must be >= coldTemperature` |
| 11 | `spec.requiredTemperature > spec.boilingTemperature` | `spec.requiredTemperature: must be <= boilingTemperature` |
| 12 | `spec.nodes` が無い / array でない | `missing field: spec.nodes` / `wrong type: spec.nodes (expected array)` |
| 13 | 各ノード（添字順）: object でない | `wrong type: spec.nodes[i] (expected object)` |
| 14 | 各ノード: `id` が無い / string でない / パターン外 | `missing field: ...id` / `wrong type: ...id (expected string)` / `invalid id: <id>` |
| 15 | 各ノード: `kind` が無い / string でない / 未知 | `missing field: ...kind` / `wrong type: ...kind (expected string)` / `unknown node kind: <kind>` |
| 16 | 各ノード: `id` が既出 | `duplicate id: <id>` |
| 17 | `heater` ノードが 1 個でない | `spec.nodes: expected exactly one heater node` |
| 18 | `sink` ノードが 1 個でない | `spec.nodes: expected exactly one sink node` |
| 19 | `source` ノードが 0 個 | `spec.nodes: expected at least one source node` |
| 20 | `spec.edges` が無い / array でない | `missing field: spec.edges` / `wrong type: spec.edges (expected array)` |
| 21 | 各辺（添字順）: object でない | `wrong type: spec.edges[i] (expected object)` |
| 22 | 各辺: `id` / `from` / `to` が無い / string でない / パターン外 | 同上の形 |
| 23 | 各辺: `capacity` が無い / 整数でない | `missing field: ...capacity` / `wrong type: ...capacity (expected integer)` |
| 24 | 各辺: `id` が既出 | `duplicate id: <id>` |
| 25 | 各辺: `from` / `to` が未知のノード | `unknown node: <id>` |
| 26 | 各辺: `to` が `source` ノード | `source node has incoming edge: <edge id>` |
| 27 | 各辺: `from` が `sink` ノード | `sink node has outgoing edge: <edge id>` |
| 28 | `state` が無い | `missing field: state` |
| 29 | `state` が object でない | `wrong type: state (expected object)` |
| 30 | `state.edges` が無い / array でない | `missing field: state.edges` / `wrong type: state.edges (expected array)` |
| 31 | `state.edges` の長さが `spec.edges` と違う | `state.edges: length mismatch` |
| 32 | 各要素（添字順）: object でない / `flow`, `heat` が無い・整数でない | 同上の形 |
| 33 | `state.heaterPower` が無い / 整数でない | `missing field: state.heaterPower` / `wrong type: state.heaterPower (expected integer)` |

`...` は当該パス（例: `spec.nodes[2].id`, `state.edges[0].flow`）。

### 違反コード

`spec` と `state` が妥当なとき、次の検査を行う。違反は値として返す。

| code | target | 条件 | `detail` |
| --- | --- | --- | --- |
| `negativeFlow` | 辺 id | `flow < 0` | 実際の `flow` |
| `capacityExceeded` | 辺 id | `flow > capacity` | `capacity` |
| `heatOutOfRange` | 辺 id | `heat < 0` または `heat > boilingTemperature · flow` | `null` |
| `massImbalance` | ノード id | 上表の質量収支が成り立たない（`tank` / `heater` のみ） | `Σ_in flow − Σ_out flow` |
| `energyImbalance` | ノード id | 上表の熱収支が成り立たない（`source` / `heater` / `tank`） | 左辺 `−` 右辺 |
| `heaterPowerExceeded` | `heater` ノード id | `heaterPower < 0` または `heaterPower > heaterMax` | `heaterMax` |
| `demandUnsatisfied` | `sink` ノード id | `Σ_in flow ≠ demand` | `demand` |
| `outletTemperatureTooLow` | `sink` ノード id | `Σ_in flow > 0` かつ `Σ_in heat < requiredTemperature · Σ_in flow` | `requiredTemperature` |

`detail` は整数または `null`。`target` は辺 id またはノード id。

**違反の順序は `(code, target)` の昇順**（どちらも文字列の符号位置順）。
同じ `(code, target)` が 2 回現れることはない。

### 出力

```json
{"kind": "ok", "value": {
  "feasible": false,
  "violations": [
    {"code": "outletTemperatureTooLow", "target": "faucet", "detail": 60}
  ],
  "derived": {
    "outletTemperature": {"num": 30, "den": 1}
  }
}}
```

- `feasible` は `violations` が空かどうか
- `derived.outletTemperature` は蛇口の水温 `Σ_in heat / Σ_in flow`。`Σ_in flow = 0` なら `null`
- 有理数は `{"num": int, "den": int}` の**正規形**で表す。`den > 0`、`gcd(num, den) = 1`、
  ゼロは `{"num": 0, "den": 1}`

---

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
- `message` の文言一致は厳しめの規則。上の表の文言は**そのまま**使うこと。
- 配列は順序を持つ。`violations` は上記の規則でソートし、`state.edges` は
  `spec.edges` と同じ順序で読む。

## 未決定

- 証明の対象をどこまで広げるか（現在は `verify` の辺・ノード・ヒーター出力の条件、派生水温と違反検査の一致、系全体の収支とヒーター下界まで）
- Mathlib 導入のタイミング
- 入力を広げるときの形式（`README.md` の「複雑性の追加候補」を参照）
