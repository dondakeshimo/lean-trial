# ADR 索引

設計上の決定を 1 決定 1 ファイルで記録する。目的は「なぜそうなっているか」を残すこと。

| ID | タイトル | 状態 | 日付 |
| --- | --- | --- | --- |
| [0001](0001_verifier_api_spec.md) | 検証器 API の仕様を定める | 採用 | 2026-12-13 |
| [0002](0002_spec_layout_and_violation_codes.md) | spec を docs/spec に置き、違反コードを仕様に含める | 採用 | 2026-12-13 |
| [0003](0003_mise_and_version_ownership.md) | Make をやめて mise にし、ランタイムのバージョンは elan / uv に任せる | 採用 | 2026-12-13 |
| [0004](0004_proof_layout_and_wire_checks.md) | 証明を Proof/ に改名し、ワイヤー検査を LeanTrialTest に分離する | 採用 | 2026-12-13 |

## 運用

- ファイル名は `NNNN_snake_case_title.md`（4 桁の連番）
- 新しい ADR は [`TEMPLATE.md`](TEMPLATE.md) をコピーして作る
- **過去の ADR は書き換えない。** 決定を変えるときは新しい ADR を追加し、
  古いものの状態を「置換（[NNNN](NNNN_slug.md) による）」にする
- 決定と実装がずれたら、実装ではなく ADR を疑う。ずれを直すのも新しい ADR
