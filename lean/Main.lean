import Lean
import LeanTrial

/-!
# `lean-trial` 実行ファイル

stdin から JSON Lines を読み、1 行 1 行レスポンスを stdout に書く。
1 ケースごとにプロセスを起動すると overhead が積むため、**バッチ処理が前提**。

使い方:
```
$ printf '{"input": 42}\n' | lake exe lean-trial
{"kind":"ok","value":42}
```
-/

open Lean

/-- stdin を 1 行ずつ処理する。空行は終端として扱う。 -/
partial def mainLoop (stdin : IO.FS.Stream) (stdout : IO.FS.Stream) : IO Unit := do
  let line ← stdin.getLine
  if line.trimAscii.isEmpty then
    return ()
  stdout.putStrLn (LeanTrial.respond line).compress
  mainLoop stdin stdout

def main : IO UInt32 := do
  mainLoop (← IO.getStdin) (← IO.getStdout)
  return 0
