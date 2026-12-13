# lean-trial

Lean 4 と Python で、数理的な「証明」とプロダクションコードを同居させる試み。

根っこの狙いは AWS Cedar と同じ構図にある。**Lean を検証器（verifier）として使い、
同じ入力を Python 実装にも与えて出力を突き合わせる。** Lean はアプリケーションから
呼ばれず、Lean から Python も呼ばれない。2 つの実装は同格で、結合点は JSON Lines の
プロトコル 1 つだけ（[`docs/spec/protocol.md`](docs/spec/protocol.md)）。

## v1 の問題: 給湯システムの仕様検証

給湯システムを、水の状態を表す **ノード** と、水の流れを表す **辺** からなる有向グラフとして与える。

```
        e1
 tap ──────────▶ faucet
  │                 ▲
  │ e2        e4    │
  ▼                 │
 heater ────────────┤
  │                 │
  │ e5        e6    │
  ▼                 │
 tank ──────────────┘
```

（図には現れていないが `e3: tap → tank` も存在する。）

| ノード | 種別 | 意味 |
| --- | --- | --- |
| `tap` | source | 水道水。流出する水はすべて給水温度 |
| `heater` | tank | 加熱タンク。ヒーター出力を持つ |
| `tank` | tank | 保温タンク |
| `faucet` | sink | 蛇口。需要量ちょうどの水が出て、要求温度以上でなければならない |

各辺は **質量流量** と **熱流量** を持つ。機器仕様として、辺ごとの容量、ヒーター出力の上限、
給水温度・要求温度・需要量が与えられる。

### 与えるもの

1. **仕様（spec）**: グラフの形、辺の容量、ヒーター上限、給水温度・要求温度・需要量
2. **運転状態（state）**: 各辺の質量流量と熱流量、ヒーター出力

### 判定すること

運転状態が仕様を満たすかどうかを判定し、満たさない場合は **違反の一覧** を返す。

| 違反コード | 意味 |
| --- | --- |
| `negativeFlow` | 流量が負 |
| `capacityExceeded` | 辺の流量が容量を超える |
| `heatOutOfRange` | 熱流量が水温として成立しない（沸点超、または質量なしの熱） |
| `massImbalance` | ノードで質量が保存しない |
| `energyImbalance` | ノードで熱が保存しない |
| `heaterPowerExceeded` | ヒーター出力が上限を超える |
| `demandUnsatisfied` | 蛇口の流量が需要と一致しない |
| `outletTemperatureTooLow` | 蛇口の水温が要求温度未満 |

あわせて、蛇口の水温のような **割り算で求まる派生量** も返す。

### 出力の形

制約違反はプロトコル上のエラーではないので、`kind: "ok"` の値として返す。
**実行不能であること** と **入力がスキーマに合わないこと**（`invalidInput`）は別物として扱う。

```json
{"kind": "ok", "value": {
  "feasible": false,
  "violations": [{"code": "outletTemperatureTooLow", "target": "faucet", "detail": 60}],
  "derived": {"outletTemperature": {"num": 30, "den": 1}}
}}
```

違反には `code`（違反の種別）、`target`（辺 id またはノード id）、`detail`（整数または `null`）が入る。
違反の詳細な定義は [`docs/spec/protocol.md`](docs/spec/protocol.md) を参照。

### v1 のスコープ

- 単一期（定常状態）。時間方向の蓄熱は扱わない
- 保温タンクは断熱（放熱なし）
- 流量・熱流量・温度はすべて整数単位。浮動小数は使わない
- **最適化はしない。** 「与えられた運転状態が仕様を満たすか」だけを判定する

## ロードマップ

v1 は「その運転状態が仕様を満たすか」を答えるだけ。以下は問題の定義を広げながら、
検証できる主張を増やしていく。

| 版 | 内容 | 何が増えるか |
| --- | --- | --- |
| v2 | 保温タンクの放熱を仕様に追加 | ドメインの表現力 |
| v3 | 時間軸を導入し、タンクの蓄熱を扱う | モデルの規模（検証器の形は変えない） |
| v4 | 「この運転状態より良いものは存在しない」ことの検証 | 最適性の証人を検査する |
| v5 | 「この仕様では要求を満たせない」ことの検証 | 実行不能性の証人を検査する |

v4 / v5 は、ソルバを信じずに **証拠だけを検査する** 方向への拡張。
API の決定は [`docs/adr/`](docs/adr/INDEX.md) に記録している。

## 開発

ツールの導入とタスクは [`mise.toml`](mise.toml) に集約している。

```bash
mise trust        # 初回だけ
mise install      # uv と elan
mise run setup    # elan を初期化し、Lean をビルドして Python の依存を同期
mise tasks        # タスク一覧
mise run check    # Lean + Python の全チェック
```

ランタイムのバージョンは「その言語のバージョン管理ツール」が持ち、mise はその**導入だけ**を担当する。

| ランタイム | バージョンの正 | 読む人 |
| --- | --- | --- |
| Lean | `lean/lean-toolchain` | elan |
| Python | `python/.python-version` | uv |

mise 自身にバージョンを書くと二重管理になるため、`[tools]` は `uv` と `elan` だけ。

構成と作業規約は [`AGENTS.md`](AGENTS.md)、設計判断は [`docs/adr/`](docs/adr/INDEX.md) を参照。
