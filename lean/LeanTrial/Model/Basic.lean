import Lean
import LeanTrial.Basic

open Lean

/-!
# 給湯システムのドメイン型と入力の復号

Python 側 `python/src/lean_trial/model.py` と**同じ意味論**を持つ実装。
ワイヤー表現は `docs/spec/protocol.md`。

このファイルはドメインの型と、`spec` / `state` の復号（スキーマ検査）だけを持つ。
検査の意味論は `LeanTrial/Model/Verify.lean`、性質は `LeanTrial/Proof/Basic.lean`。
-/

namespace LeanTrial

/-! ## ドメイン型 -/

/-- ノード種別。`docs/spec/protocol.md` の表と同じ 4 種。 -/
inductive NodeKind where
  | source
  | heater
  | tank
  | sink
  deriving Repr, BEq, DecidableEq, Inhabited

namespace NodeKind

/-- `heater` との `BEq` を等号に直す。 -/
theorem beq_heater (k : NodeKind) : (k == .heater) = true ↔ k = .heater := by
  cases k <;> decide

/-- `sink` との `BEq` を等号に直す。 -/
theorem beq_sink (k : NodeKind) : (k == .sink) = true ↔ k = .sink := by
  cases k <;> decide

/-- ワイヤー表現の文字列から種別へ。未知なら `none`。 -/
def ofString : String → Option NodeKind
  | "source" => some .source
  | "heater" => some .heater
  | "tank" => some .tank
  | "sink" => some .sink
  | _ => none

/-- 種別からワイヤー表現の文字列へ。 -/
def toString : NodeKind → String
  | .source => "source"
  | .heater => "heater"
  | .tank => "tank"
  | .sink => "sink"

end NodeKind

/-- 給湯システムのノード（水の状態）。 -/
structure Node where
  id : String
  kind : NodeKind
  deriving Repr, BEq, Inhabited

/-- 配管。`src` から `dst` へ水が流れる。 -/
structure Edge where
  id : String
  src : String
  dst : String
  capacity : Int
  deriving Repr, BEq, Inhabited

/-- 機器仕様（グラフの形と諸元）。 -/
structure Spec where
  coldTemperature : Int
  boilingTemperature : Int
  requiredTemperature : Int
  demand : Int
  heaterMax : Int
  nodes : Array Node
  edges : Array Edge
  deriving Inhabited

/-! ### ドメインの整合

`decodeSpec` が `invalidInput` として弾く条件のうち、値の大小関係だけを述語にしたもの。
定理は `Spec.verify` が任意の `Spec` を受け取るので、この仮定を明示的に渡す。
-/

/-- 温度と需要の整合。`invalidInput` と同じ条件。 -/
def Spec.Sane (spec : Spec) : Prop :=
  0 ≤ spec.demand ∧ spec.coldTemperature ≤ spec.requiredTemperature ∧
    spec.requiredTemperature ≤ spec.boilingTemperature

/-- `Sane` の Bool 版。 -/
def Spec.saneB (spec : Spec) : Bool :=
  decide (0 ≤ spec.demand) && decide (spec.coldTemperature ≤ spec.requiredTemperature) &&
    decide (spec.requiredTemperature ≤ spec.boilingTemperature)

theorem Spec.saneB_iff (spec : Spec) : Spec.saneB spec = true ↔ Spec.Sane spec := by
  simp [Spec.saneB, Spec.Sane, and_assoc]

/-- 1 本の辺の運転状態。 -/
structure EdgeState where
  flow : Int
  heat : Int
  deriving Repr, BEq, Inhabited

/-- 運転状態。`edges` は `Spec.edges` と同じ長さ・同じ順序。 -/
structure State where
  edges : Array EdgeState
  heaterPower : Int
  deriving Inhabited

/-- ノード id から種別を引く。未知なら `none`。 -/
def Spec.kindOf (spec : Spec) (id : String) : Option NodeKind :=
  (spec.nodes.find? fun n => n.id == id).map Node.kind

/-! ## 違反コード -/

/-- 仕様違反の種別。`docs/spec/protocol.md` の表と同じ語彙。 -/
inductive ViolationCode where
  | negativeFlow
  | capacityExceeded
  | heatOutOfRange
  | massImbalance
  | energyImbalance
  | heaterPowerExceeded
  | demandUnsatisfied
  | outletTemperatureTooLow
  deriving Repr, BEq, DecidableEq, Inhabited

namespace ViolationCode

/-- ワイヤー表現の文字列。**仕様の表と同じ綴り**を保つ。 -/
def toString : ViolationCode → String
  | .negativeFlow => "negativeFlow"
  | .capacityExceeded => "capacityExceeded"
  | .heatOutOfRange => "heatOutOfRange"
  | .massImbalance => "massImbalance"
  | .energyImbalance => "energyImbalance"
  | .heaterPowerExceeded => "heaterPowerExceeded"
  | .demandUnsatisfied => "demandUnsatisfied"
  | .outletTemperatureTooLow => "outletTemperatureTooLow"

end ViolationCode

/-- 1 件の違反。`target` は辺 id またはノード id。 -/
structure Violation where
  code : ViolationCode
  target : String
  detail : Option Int
  deriving Repr, BEq, Inhabited

/-! ## 入力の復号（スキーマ検査） -/

/-- スキーマ違反を `invalidInput` として返すための値を作る。 -/
def inputError (message : String) : ErrorValue :=
  { code := .invalidInput, message }

/-- フィールドを取り出す。無ければ `missing field: <path>`。 -/
def field (obj : Json) (name path : String) : Except ErrorValue Json :=
  match obj.getObjVal? name with
  | .ok value => .ok value
  | .error _ => .error (inputError s!"missing field: {path}")

/-- オブジェクトとして取り出す。 -/
def asObject (j : Json) (path : String) : Except ErrorValue Json :=
  match j with
  | .obj _ => .ok j
  | _ => .error (inputError s!"wrong type: {path} (expected object)")

/-- 配列として取り出す。 -/
def asArray (j : Json) (path : String) : Except ErrorValue (Array Json) :=
  match j with
  | .arr a => .ok a
  | _ => .error (inputError s!"wrong type: {path} (expected array)")

/-- 整数として取り出す。`true` や `1.0` は整数とみなさない。 -/
def asInt (j : Json) (path : String) : Except ErrorValue Int :=
  match j.getInt? with
  | .ok n => .ok n
  | .error _ => .error (inputError s!"wrong type: {path} (expected integer)")

/-- 文字列として取り出す。 -/
def asString (j : Json) (path : String) : Except ErrorValue String :=
  match j.getStr? with
  | .ok s => .ok s
  | .error _ => .error (inputError s!"wrong type: {path} (expected string)")

/-- `Option` を「無ければ `invalidInput`」に持ち上げる。 -/
def orInvalid {α : Type} (opt : Option α) (message : String) : Except ErrorValue α :=
  match opt with
  | some a => .ok a
  | none => .error (inputError message)

/-- 識別子に許す文字か。`[A-Za-z0-9_-]` のみ。 -/
def isIdChar (c : Char) : Bool :=
  let n := c.toNat
  (0x61 ≤ n && n ≤ 0x7A) || (0x41 ≤ n && n ≤ 0x5A) || (0x30 ≤ n && n ≤ 0x39) ||
    n == 0x5F || n == 0x2D

/-- 識別子として妥当か。空文字と ASCII 以外を弾く。 -/
def validId (s : String) : Bool :=
  !s.isEmpty && s.toList.all isIdChar

/-- 1 個のノードを復号する。 -/
def decodeNode (index : Nat) (j : Json) : Except ErrorValue Node := do
  let p := s!"spec.nodes[{index}]"
  let obj ← asObject j p
  let id ← asString (← field obj "id" s!"{p}.id") s!"{p}.id"
  if !validId id then
    throw (inputError s!"invalid id: {id}")
  let kindStr ← asString (← field obj "kind" s!"{p}.kind") s!"{p}.kind"
  let kind ← orInvalid (NodeKind.ofString kindStr) s!"unknown node kind: {kindStr}"
  return { id, kind }

/-- ノード列を添字順に復号する。id の重複は最初に見つかった時点で失敗。 -/
def decodeNodes (arr : Array Json) : Except ErrorValue (Array Node) :=
  let rec go (index : Nat) (rest : List Json) (seen : List String) (acc : Array Node) :
      Except ErrorValue (Array Node) :=
    match rest with
    | [] => .ok acc
    | j :: js => do
      let node ← decodeNode index j
      if seen.contains node.id then
        throw (inputError s!"duplicate id: {node.id}")
      go (index + 1) js (node.id :: seen) (acc.push node)
  go 0 arr.toList [] #[]

/-- 1 本の辺を復号する。 -/
def decodeEdge (index : Nat) (j : Json) : Except ErrorValue Edge := do
  let p := s!"spec.edges[{index}]"
  let obj ← asObject j p
  let id ← asString (← field obj "id" s!"{p}.id") s!"{p}.id"
  if !validId id then
    throw (inputError s!"invalid id: {id}")
  let src ← asString (← field obj "from" s!"{p}.from") s!"{p}.from"
  if !validId src then
    throw (inputError s!"invalid id: {src}")
  let dst ← asString (← field obj "to" s!"{p}.to") s!"{p}.to"
  if !validId dst then
    throw (inputError s!"invalid id: {dst}")
  let capacity ← asInt (← field obj "capacity" s!"{p}.capacity") s!"{p}.capacity"
  return { id, src, dst, capacity }

/-- 辺列を添字順に復号する。重複 id・未知ノード・向きの違反をここで弾く。 -/
def decodeEdges (arr : Array Json) (spec : Spec) : Except ErrorValue (Array Edge) :=
  let rec go (index : Nat) (rest : List Json) (seen : List String) (acc : Array Edge) :
      Except ErrorValue (Array Edge) :=
    match rest with
    | [] => .ok acc
    | j :: js => do
      let edge ← decodeEdge index j
      if seen.contains edge.id then
        throw (inputError s!"duplicate id: {edge.id}")
      let srcKind ← orInvalid (spec.kindOf edge.src) s!"unknown node: {edge.src}"
      let dstKind ← orInvalid (spec.kindOf edge.dst) s!"unknown node: {edge.dst}"
      if dstKind == .source then
        throw (inputError s!"source node has incoming edge: {edge.id}")
      if srcKind == .sink then
        throw (inputError s!"sink node has outgoing edge: {edge.id}")
      go (index + 1) js (edge.id :: seen) (acc.push edge)
  go 0 arr.toList [] #[]

/-- `spec` を復号し、種別の個数を検査する。 -/
def decodeSpec (input : Json) : Except ErrorValue Spec := do
  let obj ← asObject (← field input "spec" "spec") "spec"
  let coldTemperature ← asInt (← field obj "coldTemperature" "spec.coldTemperature")
    "spec.coldTemperature"
  let boilingTemperature ← asInt (← field obj "boilingTemperature" "spec.boilingTemperature")
    "spec.boilingTemperature"
  let requiredTemperature ← asInt (← field obj "requiredTemperature" "spec.requiredTemperature")
    "spec.requiredTemperature"
  let demand ← asInt (← field obj "demand" "spec.demand") "spec.demand"
  let heaterMax ← asInt (← field obj "heaterMax" "spec.heaterMax") "spec.heaterMax"
  if demand < 0 then
    throw (inputError "spec.demand: must not be negative")
  if requiredTemperature < coldTemperature then
    throw (inputError "spec.requiredTemperature: must be >= coldTemperature")
  if requiredTemperature > boilingTemperature then
    throw (inputError "spec.requiredTemperature: must be <= boilingTemperature")
  let nodesArr ← asArray (← field obj "nodes" "spec.nodes") "spec.nodes"
  let nodes ← decodeNodes nodesArr
  let spec : Spec :=
    { coldTemperature, boilingTemperature, requiredTemperature, demand, heaterMax
      nodes, edges := #[] }
  if (nodes.filter fun n => n.kind == .heater).size != 1 then
    throw (inputError "spec.nodes: expected exactly one heater node")
  if (nodes.filter fun n => n.kind == .sink).size != 1 then
    throw (inputError "spec.nodes: expected exactly one sink node")
  if (nodes.filter fun n => n.kind == .source).size == 0 then
    throw (inputError "spec.nodes: expected at least one source node")
  let edgesArr ← asArray (← field obj "edges" "spec.edges") "spec.edges"
  let edges ← decodeEdges edgesArr spec
  return { spec with edges }

/-- 1 本の辺の運転状態を復号する。 -/
def decodeEdgeState (index : Nat) (j : Json) : Except ErrorValue EdgeState := do
  let p := s!"state.edges[{index}]"
  let obj ← asObject j p
  let flow ← asInt (← field obj "flow" s!"{p}.flow") s!"{p}.flow"
  let heat ← asInt (← field obj "heat" s!"{p}.heat") s!"{p}.heat"
  return { flow, heat }

/-- 運転状態を復号する。`edges` の長さは `spec.edges` と一致する必要がある。 -/
def decodeState (input : Json) (spec : Spec) : Except ErrorValue State := do
  let obj ← asObject (← field input "state" "state") "state"
  let arr ← asArray (← field obj "edges" "state.edges") "state.edges"
  if arr.size != spec.edges.size then
    throw (inputError "state.edges: length mismatch")
  let edges ← go arr.toList 0 #[]
  let heaterPower ← asInt (← field obj "heaterPower" "state.heaterPower")
    "state.heaterPower"
  return { edges, heaterPower }
where
  go (rest : List Json) (index : Nat) (acc : Array EdgeState) :
      Except ErrorValue (Array EdgeState) :=
    match rest with
    | [] => .ok acc
    | j :: js => do
      let edge ← decodeEdgeState index j
      go js (index + 1) (acc.push edge)

/-- `input` 全体を復号する。 -/
def decodeInput (input : Json) : Except ErrorValue (Spec × State) := do
  let obj ← asObject input "input"
  let spec ← decodeSpec obj
  let state ← decodeState obj spec
  return (spec, state)

end LeanTrial
