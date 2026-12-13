# 0003. タスクランナーを Make から mise に替え、ランタイムのバージョンは各言語のマネージャに任せる

- 状態: 採用
- 日付: 2026-12-13
- 関連: `mise.toml`, `scripts/check.sh`, `lean/lean-toolchain`, `python/.python-version`

## 背景

最初は `Makefile` でタスクを定義していた。しかし Make は

- レシピがシェルに渡る前提で、`.PHONY` やタブインデントなど「Make の都合」を覚える必要がある
- ツールのバージョン管理はできない（`lake` / `uv` が PATH にあることを前提にしていた）
- 環境変数や PATH の設定をプロジェクトに閉じ込められない

一方このリポジトリは **Lean と Python の 2 ランタイム**を 1 つのディレクトリで扱うので、
「どのバージョンの Lean / Python で動かすか」をリポジトリに書けるほうがよい。

さらに、Lean と Python では**バージョンの持ち方が違う**。

- Lean は `lean/lean-toolchain` に書くのがエコシステムの慣習で、elan がそれを読む
- Python は uv が `python/.python-version` を読む

問題は「mise にバージョンを書くか、各言語のマネージャに任せるか」である。mise に書くと
**同じバージョンが 2 か所**になり、片方だけ上げる事故が起きる（しかも mise は
`lean-toolchain` を idiomatic version file として読まないため、自動では揃わない）。

## 検討した選択肢

### 案 A: Make のまま、ツール管理だけ別途行う

- 利点: 変更が小さい
- 欠点: ツール管理の置き場所が決まらない（asdf / elan / uv / README 手順が混在する）
- 判断: 却下

### 案 B: mise に一本化し、mise が Lean と Python のバージョンも持つ

- 利点: `mise install` だけで全ツールが揃う。レイヤが 1 つ少ない
- 欠点: **Lean のバージョンが `mise.toml` と `lean/lean-toolchain` の 2 か所**になる。
  一致を検査することはできても、ずれること自体は防げない
- 欠点: **Python も二重になる。** 既存の `.venv` があると mise の Python は使われず、
  「mise は 3.13 と言っているのに venv は 3.14」という状態が普通に起きる
- 欠点: VS Code の Lean 拡張や InfoView は elan を前提にしており、mise 管理の Lean と共存しにくい
- 判断: 却下（一度は採用したが、二重管理が実際に問題になったので取り下げた）

### 案 C: mise をタスクランナーと「導入」に限定し、バージョンは各言語のマネージャに任せる

- 利点: バージョンの正が 1 つずつになる（Lean は `lean-toolchain`、Python は `.python-version`）
- 利点: 2 つのランタイムで構図が揃う。覚えることが減る
- 利点: elan 前提のツール（VS Code 拡張など）とそのまま共存できる
- 欠点: `mise install` だけでは Lean が使えない（elan の初期化が要る）
- 判断: **採用**

### 案 D: just / task など別のランナー

- 利点: Make より書きやすい
- 欠点: ツールの導入は結局別途必要になる
- 判断: 却下

## 決定

### タスクランナー

1. `Makefile` を削除し、`mise.toml` の `[tasks]` に移す。タスク名は Make のターゲット名を
   ほぼ引き継ぐ（`lean-build` / `lean-test` / `py-check` / `check` / `clean` / `setup`）。
2. `mise run check` は `scripts/check.sh` を呼ぶ。**順序と fail fast はスクリプトが持ち**、
   個々のコマンドは mise のタスクが持つ（二重定義を避ける）。
3. `depends` は**並列に走る**ので、順序が要る処理は `run` に直列で書く。
   （実測: `sleep` を入れた 2 タスクが同時に走った）

### ツールの導入とバージョン

4. `[tools]` は **`uv` と `github:leanprover/elan` だけ**。mise に Lean / Python の
   バージョンは書かない。`[env] _.path = ["{{env.HOME}}/.elan/bin"]` で elan の proxy
   （`elan` / `lean` / `lake`）を PATH に足す。
5. **Lean のバージョンの正は `lean/lean-toolchain` ただ 1 つ**（elan が読む）。
   `elan-setup` タスクが `~/.elan/bin/elan` の無いときだけ
   `elan-init -y --no-modify-path --default-toolchain none` を実行し（冪等）、
   `lean-setup` タスクが `elan toolchain install "$(cat lean-toolchain)"` でツールチェーンを入れる。
6. **Python のバージョンの正は `python/.python-version` ただ 1 つ**（uv が読む）。
7. `scripts/check.sh` は、かつての「バージョン一致検査」をやめ、`elan-setup` の実行と
   `lean-toolchain` の表示に置き換える。

## 帰結

良くなること:

- ツールの導入が `mise install` に、バージョンが各言語のファイルに分かれ、二重管理が無い
- 2 つのランタイムで構図が揃う（mise は導入、elan/uv がバージョン）
- `mise tasks` で説明付きのタスク一覧が出る（Make の `help` を自前で書かなくてよい）
- タスクに `dir` を書けるので、`cd` を含むレシピが減る
- elan 前提のツール（VS Code 拡張、InfoView）と共存できる

悪くなること / 受け入れるトレードオフ:

- `mise trust` という初回手順が増える
- `mise install` だけでは Lean が使えない。`mise run elan-setup` が要る
  （`mise run setup` と `mise run check` は内部で実行する）
- 初回は elan が Lean をダウンロードする（~600 MB）。`mise run setup` で先に落とせる
- `~/.elan` というリポジトリ外の状態ができる。`mise run clean` では消さない
- PATH が 2 段になる（mise の shim → elan の proxy）。`mise exec -- which lean` で確認できる
- mise が使えない環境では `scripts/check.sh` を直接叩けない（`mise run` を含むため）

後で必要になる作業:

- CI を入れるときは `mise install` → `mise run setup` → `mise run check` の順に叩く
- elan のバージョンも固定したくなったら、`github:leanprover/elan` に具体的なバージョンを書く
