# AGENTS.md

Lean 4 と Python で「数理的な証明」と「プロダクションコード」を同居させる試み。
**Lean を検証器として Python 実装と突き合わせる**（AWS Cedar と同じ構図）ことを目的とする。

## 設計方針

1. **Lean は直接使わない。** アプリケーションから Lean を呼び出さないし、Lean から Python も呼ばない。
   同じ入力列を両方に与え、出力が一致することを確認する（差分テスト）。
2. **Lean と Python は同格。** どちらかを他方の下に置かない。サブディレクトリを並列に持つ。
3. **結合点は 1 つだけ。** `spec/protocol.md` の JSON Lines 仕様。ここを変える時は
   Lean / Python / 仕様書の 3 つを同時に更新する。
4. **エラーは例外ではなく値。** 成功も失敗も JSON に落として比較する。
5. **ドメインは未決定。** 現時点のモデルは恒等関数の仮実装（`evaluate input = ok input`）。

## ツリー（ファイル索引）

```
lean-trial/
├─ AGENTS.md                     # このファイル（構成と作業規約の索引）
├─ README.md                     # リポジトリの目的（1 行）
├─ Makefile                      # 開発用の入口。`make help` で一覧
├─ .gitignore                    # Python + Lean。`lib/` と `*.so` が ignore 済みな点に注意
├─ spec/
│  └─ protocol.md                # 結合点の仕様（JSON Lines、エラーコード、比較規則）
├─ corpus/                       # 差分テスト用の共有入力。形式は未決定（現状 .gitkeep のみ）
├─ scripts/
│  └─ check.sh                   # Lean + Python の全チェック（`make check` の中身）
├─ lean/                         # Lake パッケージ（ここが Lean 側のルート）
│  ├─ lean-toolchain             # Lean のバージョン固定（commit する）
│  ├─ lakefile.toml              # ターゲット定義（lib + exe 2 つ）
│  ├─ lake-manifest.json         # 依存の固定（commit する）
│  ├─ LeanTrial.lean             # lib の入口。下の 4 つを import するだけ
│  ├─ LeanTrial/
│  │  ├─ Basic.lean              # Result / ErrorCode / ErrorValue と JSON 表現（プロトコルの語彙）
│  │  ├─ Model/
│  │  │  └─ Basic.lean           # モデル本体 `evaluate`。I/O を持たない（仮実装）
│  │  ├─ Bridge/
│  │  │  └─ JsonLines.lean       # 1 行 1 リクエストの境界面 `respond`
│  │  └─ Spec/
│  │     └─ Basic.lean           # 性質の証明と `#guard`（`lake build` 時に検査される）
│  ├─ Main.lean                  # exe `lean-trial`: stdin → 1 行 1 レスポンス
│  └─ LeanTrialTest/
│     └─ Main.lean               # exe `lean-trial-test`: Lean 単体の自己テスト
└─ python/                       # Python パッケージ（uv 管理）
   ├─ pyproject.toml             # 依存・ruff・mypy・pytest の設定を集約
   ├─ uv.lock                    # 依存の固定（commit する）
   ├─ src/lean_trial/
   │  ├─ __init__.py
   │  ├─ protocol.py             # ワイヤー表現の encode/decode（仕様の Python 側）
   │  ├─ model.py                # モデル本体 `evaluate`（Lean と同じ意味論、仮実装）
   │  ├─ lean_cli.py             # Lean 実行ファイルをバッチ起動するドライバ
   │  ├─ json_equal.py           # JSON 値の意味論的比較（bool と数値を区別）
   │  └─ differential.py         # 結果列の比較とレポート（ドメイン非依存）
   └─ tests/
      ├─ test_protocol.py        # ワイヤー表現の roundtrip と異常系
      ├─ test_differential.py    # 比較器・json_equal の単体テスト
      └─ test_lean_cli.py        # Lean を実際に起動する統合テスト（`integration` マーカー）
```

## コマンド

```bash
make setup        # Lean ビルド + Python 依存同期
make lean-build   # cd lean && lake build（Spec/ の #guard もここで走る）
make lean-test    # cd lean && lake exe lean-trial-test
make py-check     # ruff check / ruff format --check / mypy / pytest
make check        # 上記すべて（scripts/check.sh）
make clean        # .lake と Python キャッシュを削除
```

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
  両方と `spec/protocol.md`（必要なら `corpus/`）を同じコミットで更新する。
- **Lean 側のモデルは I/O を持たない。** I/O は `LeanTrial/Bridge/` に隔離する。
  証明（`Spec/`）は `Model/` に依存してよいが、その逆は禁止。
- **`lean/` のディレクトリ名 = モジュール名。** 追加したファイルは `LeanTrial.lean`
  （または親）から import しないと `lake build` でビルドされない。
- **`lean/` に `lib/` を作らない。** ルート `.gitignore`（Python テンプレ）が `lib/` を
  ignore しているため、ファイルが git に入らない事故になる。
- **Lean の出力文字列を前方一致で検査しない。** `Json.compress` はキーを
  アルファベット順に並べる。キー引き（`getObjVal?`）で検査する。
- Python 側は ruff / mypy(strict) / pytest がすべて通る状態を保つ。`tests/` は
  docstring と型注釈の規則を免除している（`pyproject.toml` の per-file-ignores）。
- 依存を追加したら `uv.lock` と `lake-manifest.json` を一緒にコミットする。

## 現状

- モデルは**恒等関数の仮実装**（`evaluate input = ok input`）。差分テストの配管だけが通っている。
- Mathlib は**入れていない**（方針: なしで始め、証明が本格化したら toolchain ごと切り替える）。
- 差分テストは「正常系の値」と「異常系の code/message」の両方を比較する。

## 未決定（勝手に決めない）

- 対象ドメイン（何の意味論を 2 実装で持つか）
- `corpus/` の形式と持ち方（手書き固定ケース / 生成器 / 両方）
- 証明の対象（どの性質を `Spec/` で示すか）と Mathlib 導入のタイミング

## 環境メモ

- Lean は elan 管理（`~/.elan`）。`lean-toolchain` でバージョン固定。`lake` が PATH に
  無ければ `source ~/.elan/env` するかログインシェル（`bash -l`）から実行する。
- GUI は無い。VS Code / InfoView は使えない前提で、CLI（`lake build` / `#guard` / pytest）で回す。
- Python は uv 管理（`python/.venv`）。`uv` が PATH に無ければ
  `curl -LsSf https://astral.sh/uv/install.sh | sh`。
