# AGENTS.md

Lean 4 と Python で「数理的な証明」と「プロダクションコード」を同居させる試み。
**Lean を検証器として Python 実装と突き合わせる**（AWS Cedar と同じ構図）ことを目的とする。

## 設計方針

1. **Lean は直接使わない。** アプリケーションから Lean を呼び出さないし、Lean から Python も呼ばない。
   同じ入力列を両方に与え、出力が一致することを確認する（差分テスト）。
2. **Lean と Python は同格。** どちらかを他方の下に置かない。サブディレクトリを並列に持つ。
3. **結合点は 1 つだけ。** `docs/spec/protocol.md` の JSON Lines 仕様。ここを変える時は
   Lean / Python / 仕様書の 3 つを同時に更新する。
4. **エラーは例外ではなく値。** 成功も失敗も JSON に落として比較する。
5. **ドメインは未決定。** 現時点のモデルは恒等関数の仮実装（`evaluate input = ok input`）。

## ツリー（ファイル索引）

```
lean-trial/
├─ AGENTS.md                     # このファイル（構成と作業規約の索引）
├─ README.md                     # 目的、今の問題（給湯システムの仕様検証）、複雑性の追加候補
├─ mise.toml                     # ツールの導入（uv / elan）とタスクの定義（`mise tasks` で一覧）
├─ .gitignore                    # Python + Lean。`lib/` と `*.so` が ignore 済みな点に注意
├─ docs/
│  ├─ adr/                       # 設計判断の記録（1 決定 = 1 ファイル）
│  │  ├─ TEMPLATE.md             # ADR の雛形
│  │  ├─ INDEX.md                # ADR の索引と運用手順
│  │  ├─ 0001_verifier_api_spec.md                 # 検証器 API の仕様（採用）
│  │  ├─ 0002_spec_layout_and_violation_codes.md   # docs/spec への移動と違反コードの置き場（採用）
│  │  └─ 0003_mise_and_version_ownership.md        # Make → mise、バージョンは elan / uv（採用）
│  └─ spec/
│     └─ protocol.md             # 結合点の仕様（JSON Lines、入力スキーマ、違反コード、比較規則）
├─ corpus/                       # 差分テスト用の共有入力（JSONL、1 行 = 1 `input`）
│  └─ heater.jsonl               # 給湯システムの 38 ケース
├─ scripts/
│  └─ check.sh                   # 全チェックの順序と見出し（`mise run check` の中身）
├─ lean/                         # Lake パッケージ（ここが Lean 側のルート）
│  ├─ lean-toolchain             # Lean のバージョン固定（commit する）
│  ├─ lakefile.toml              # ターゲット定義（lib + exe 2 つ）
│  ├─ lake-manifest.json         # 依存の固定（commit する）
│  ├─ LeanTrial.lean             # lib の入口。下のモジュールを import するだけ
│  ├─ LeanTrial/
│  │  ├─ Basic.lean              # Result / ErrorCode / ErrorValue と JSON 表現（プロトコルの語彙）
│  │  ├─ Model/
│  │  │  ├─ Basic.lean           # ドメイン型と入力の復号（スキーマ検査）
│  │  │  ├─ Verify.lean          # 検証器 `Spec.verify` と `evaluate`。I/O を持たない
│  │  │  └─ WellFormed.lean      # `verify` が前提にしている構造の不変条件 `WellFormed`
│  │  ├─ Bridge/
│  │  │  └─ JsonLines.lean       # 1 行 1 リクエストの境界面 `respond`
│  │  └─ Proof/
│  │     ├─ Basic.lean           # モデルに依存しない算術的な事実
│  │     ├─ Verify.lean          # `verify` の出力の精密化（辺・ノード・ヒーター出力）
│  │     ├─ Witness.lean         # 仮定の非空虚性の証人
│  │     ├─ CrossCheck.lean      # `verify` の出力どうしのクロスチェック
│  │     └─ Aggregate.lean       # 集計補題（ノードの和 = 辺の和）と収支・ヒーター下界
│  ├─ Main.lean                  # exe `lean-trial`: stdin → 1 行 1 レスポンス
│  └─ LeanTrialTest/
│     └─ Main.lean               # exe `lean-trial-test`: 自己テスト + `#guard`（ワイヤー検査）
└─ python/                       # Python パッケージ（uv 管理）
   ├─ pyproject.toml             # 依存・ruff・mypy・pytest の設定を集約
   ├─ uv.lock                    # 依存の固定（commit する）
   ├─ .python-version            # uv が読む Python のバージョン（3.13）
   ├─ src/lean_trial/
   │  ├─ __init__.py
   │  ├─ protocol.py             # ワイヤー表現の encode/decode（仕様の Python 側）
   │  ├─ model.py                # 検証器 `evaluate`（Lean と同じ意味論）
   │  ├─ corpus.py               # `corpus/` の読み込み
   │  ├─ lean_cli.py             # Lean 実行ファイルをバッチ起動するドライバ
   │  ├─ json_equal.py           # JSON 値の意味論的比較（bool と数値を区別）
   │  └─ differential.py         # 結果列の比較とレポート（ドメイン非依存）
   └─ tests/
      ├─ test_protocol.py        # ワイヤー表現の roundtrip と異常系
      ├─ test_differential.py    # 比較器・json_equal の単体テスト
      ├─ test_model.py           # 検証器の意味論（固定値での単体テスト）
      ├─ test_corpus.py          # コーパスの読み込みと Python 側だけで閉じる検査
      └─ test_lean_cli.py        # Lean を実際に起動する統合テスト（`integration` マーカー）
```

## コマンド

ツールの導入とタスクは `mise.toml`。初回だけ `mise trust` が要る。

```bash
mise install          # uv と elan を入れる（Lean 本体はまだ入らない）
mise tasks            # タスク一覧（説明付き）
mise run setup        # elan 初期化 → Lean 取得 → ビルド → Python 依存同期
mise run elan-setup   # elan を初期化する（冪等）
mise run lean-setup   # lean/lean-toolchain のツールチェーンを入れる
mise run lean-build   # cd lean && lake build（LeanTrialTest の #guard もここで走る）
mise run lean-test    # cd lean && lake exe lean-trial-test
mise run py-check     # ruff check / ruff format --check / mypy / pytest（並列）
mise run check        # 上記すべて（scripts/check.sh。順番に実行）
mise run clean        # .lake と Python キャッシュを削除
```

`mise run check` は最初に `elan-setup` を流し、`lean/lean-toolchain` の内容を表示する。

個別に叩く場合:

```bash
cd lean && lake build
cd lean && lake exe lean-trial                     # stdin に JSON Lines
printf '{"input":42}\n' | (cd lean && lake exe lean-trial)

cd python && uv run pytest -m integration          # Lean を起動するテストだけ
cd python && uv run mypy
cd python && uv run ruff check .
```

## 作業規約

- **`lean/` と `python/` のモデルは常に同期させる。** `evaluate` の意味論を変えるときは
  両方と `docs/spec/protocol.md`（必要なら `corpus/`）を同じコミットで更新する。
- **Lean 側のモデルは I/O を持たない。** I/O は `LeanTrial/Bridge/` に隔離する。
  依存の向きは `Proof/` → `Model/` → `Basic` の一方向だけ。**`Proof/` は `Bridge/` に
  依存しない**（ワイヤー表現に触る検査は `LeanTrialTest/Main.lean` の `#guard` に置く）。
  逆向きの import はいずれも禁止。
- **`lean/` のディレクトリ名 = モジュール名。** 追加したファイルは `LeanTrial.lean`
  （または親）から import しないと `lake build` でビルドされない。
- **`lean/` に `lib/` を作らない。** ルート `.gitignore`（Python テンプレ）が `lib/` を
  ignore しているため、ファイルが git に入らない事故になる。
- **Lean の出力文字列を前方一致で検査しない。** `Json.compress` はキーを
  アルファベット順に並べる。キー引き（`getObjVal?`）で検査する。
- Python 側は ruff / mypy(strict) / pytest がすべて通る状態を保つ。`tests/` は
  docstring と型注釈の規則を免除している（`pyproject.toml` の per-file-ignores）。
- 依存を追加したら `uv.lock` と `lake-manifest.json` を一緒にコミットする。
- **設計判断は `docs/adr/` に記録する。** 新しい決定は `TEMPLATE.md` をコピーし、
  `INDEX.md` に 1 行足す。過去の ADR は書き換えず、変更は新しい ADR で行う。
- **数式や制約の定式化はドキュメントではなく Lean に置く。** README と ADR は
  「何を検証するか」と「なぜその API か」を書き、式そのものは `lean/` が持つ。

## 現状

- 題材は「給湯システムの仕様検証」に決定（`README.md`）。API は ADR 0001、仕様の置き場と違反コードは ADR 0002。
- モデルは**検証器**（`spec` と `state` を受け取り違反の一覧を返す）。最適化はしない。
- `corpus/` は **JSONL の `input` 列**（1 行 1 ケース）。38 ケースは手書き固定。
- Mathlib は**入れていない**（方針: なしで始め、証明が本格化したら toolchain ごと切り替える）。
- 差分テストは「正常系の値」と「異常系の code/message」の両方を比較する。
- Lean 側の層は `Proof/` → `Model/` → `Basic` の一方向。`Proof/` は `Bridge/` を知らない（ADR 0004）。
- `Proof/Verify.lean` が `verify` の出力についての定理、`Proof/CrossCheck.lean` が出力どうしの一致、`Proof/Witness.lean` が仮定の非空虚性、`Proof/Aggregate.lean` が集計補題と系全体の収支・ヒーター下界を持つ。

## 未決定（勝手に決めない）

- `corpus/` の生成方法（手書き固定のみ / 生成器を併用）
- 証明の対象をどこまで広げるか（現在は `verify` の辺・ノード・ヒーター出力の条件、派生水温と違反検査の一致、系全体の集計収支とヒーター下界まで）
- Mathlib 導入のタイミング

## 環境メモ

- **mise は「導入」だけ。** `[tools]` は `uv` と `github:leanprover/elan`。
  バージョンは mise に書かない（二重管理になるため。ADR 0003）。
- **Lean のバージョンの正は `lean/lean-toolchain` ただ 1 つ。** elan が読む。
  `~/.elan/bin` が PATH に入る（`[env] _.path`）。初回は `mise run elan-setup` → `mise run lean-setup`。
- **Python のバージョンの正は `python/.python-version`。** uv が読む（`python/.venv`）。
- GUI は無い。VS Code / InfoView は使えない前提で、CLI（`lake build` / `#guard` / pytest）で回す。
