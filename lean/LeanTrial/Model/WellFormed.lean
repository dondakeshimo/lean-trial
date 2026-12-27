import Lean
import LeanTrial.Model.Basic

open Lean

/-!
# 検証器が前提にしている構造の不変条件

`Spec.WellFormed` は、`verify` が暗黙に前提にしているが `verify` 自身は検査しない
構造の条件。`decodeInput` が `invalidInput` として弾いている項目のうち、定理に必要な
ものだけを写したもの。定理はこの仮定を明示的に受け取る。

`Spec.Sane`（`Model/Basic.lean`）はプロトコルで `invalidInput` として検査する値の大小関係。

`decodeInput_sound` が、実際に復号に成功した `spec` / `state` が `Sane` と `WellFormed`
を満たすことを示す（仮定がデコーダの検査から乖離していないことの結び目）。
-/

namespace LeanTrial

/-- `verify` が前提にしている構造の不変条件。 -/
structure Spec.WellFormed (spec : Spec) (st : State) : Prop where
  /-- `state.edges` と `spec.edges` の長さが同じ（`zip` で切り詰められない）。 -/
  edgeLen : st.edges.size = spec.edges.size
  /-- 各辺の `from` がノードとして存在する。 -/
  src_mem : ∀ e ∈ spec.edges, spec.kindOf e.src ≠ none
  /-- 各辺の `to` がノードとして存在する。 -/
  dst_mem : ∀ e ∈ spec.edges, spec.kindOf e.dst ≠ none
  /-- `sink` ノードから流出する辺はない（辺の `from` は `sink` でない）。 -/
  src_not_sink : ∀ e ∈ spec.edges, ∀ n ∈ spec.nodes, e.src = n.id → n.kind ≠ .sink
  /-- `source` ノードに流入する辺はない（辺の `to` は `source` でない）。 -/
  dst_not_source : ∀ e ∈ spec.edges, ∀ n ∈ spec.nodes, e.dst = n.id → n.kind ≠ .source
  /-- `heater` ノードが存在する。 -/
  heater_exists : ∃ n ∈ spec.nodes, n.kind = .heater
  /-- `sink` ノードが存在する。 -/
  sink_exists : ∃ n ∈ spec.nodes, n.kind = .sink
  /-- `heater` ノードはちょうど 1 個。 -/
  heater_count : (spec.nodes.toList.filter (fun n => n.kind == .heater)).length = 1
  /-- `sink` ノードはちょうど 1 個。 -/
  sink_count : (spec.nodes.toList.filter (fun n => n.kind == .sink)).length = 1
  /-- ノード id が一意。 -/
  nodes_nodup : (spec.nodes.toList.map fun n => n.id).Nodup
  /-- 辺 id が一意。 -/
  edges_nodup : (spec.edges.toList.map fun e => e.id).Nodup

/-! ## デコーダの健全性（`decodeInput` → `Sane` ∧ `WellFormed`） -/

private theorem nodeKind_beq_eq_true_iff (a b : NodeKind) :
    (a == b) = true ↔ a = b := by
  cases a <;> cases b <;> decide

private theorem array_filter_size_eq {α : Type} (p : α → Bool) (xs : Array α) :
    (xs.filter p).size = (xs.toList.filter p).length := by
  change (xs.filter p).toList.length = (List.filter p xs.toList).length
  rw [Array.toList_filter]

private theorem exists_node_of_filter_size_eq_one (xs : Array Node) (k : NodeKind)
    (h : (xs.filter (fun n => n.kind == k)).size = 1) :
    ∃ n ∈ xs, n.kind = k := by
  obtain ⟨a, ha⟩ := Array.size_eq_one_iff.mp h
  have hmem : a ∈ xs.filter (fun n => n.kind == k) := by rw [ha]; simp
  have h1 := (Array.mem_filter.mp hmem).1
  have h2 := (Array.mem_filter.mp hmem).2
  exact ⟨a, h1, (nodeKind_beq_eq_true_iff a.kind k).mp h2⟩

private theorem decodeNodes_go_nodup (index : Nat) (rest : List Json) (seen : List String)
    (acc : Array Node) (out : Array Node)
    (hacc : (acc.toList.map Node.id).Nodup)
    (hseen : ∀ id ∈ acc.toList.map Node.id, id ∈ seen)
    (h : decodeNodes.go index rest seen acc = .ok out) :
    (out.toList.map Node.id).Nodup := by
  induction rest generalizing index seen acc with
  | nil =>
      simp [decodeNodes.go] at h
      subst h
      exact hacc
  | cons j js ih =>
      simp [decodeNodes.go] at h
      simp only [bind, Except.bind] at h
      cases hd : decodeNode index j with
      | error e => simp [hd] at h
      | ok node =>
          simp only [hd] at h
          split at h
          · simp at h
          · rename_i hnot
            apply ih (index + 1) (node.id :: seen) (acc.push node)
            · rw [Array.toList_push, List.map_append, List.nodup_append]
              refine ⟨hacc, by simp, ?_⟩
              intro a ha b hb
              obtain rfl := List.mem_singleton.mp hb
              intro heq
              apply hnot
              rw [← heq]
              exact hseen a ha
            · intro id hid
              rw [Array.toList_push, List.map_append, List.mem_append] at hid
              rcases hid with hid | hid
              · exact List.mem_cons_of_mem node.id (hseen id hid)
              · have hEq : id = node.id := List.mem_singleton.mp hid
                rw [hEq]
                exact List.mem_cons_self ..
            · exact h

private theorem decodeNodes_nodup (arr : Array Json) (nodes : Array Node)
    (h : decodeNodes arr = .ok nodes) : (nodes.toList.map Node.id).Nodup := by
  have hgo : decodeNodes.go 0 arr.toList [] #[] = .ok nodes := by
    simpa [decodeNodes] using h
  exact decodeNodes_go_nodup 0 arr.toList [] #[] nodes (by simp) (by simp) hgo

/-- `decodeEdges` が通した辺が満たす条件。 -/
private def EdgeGood (spec : Spec) (e : Edge) : Prop :=
  spec.kindOf e.src ≠ none ∧ spec.kindOf e.dst ≠ none ∧
    spec.kindOf e.src ≠ some .sink ∧ spec.kindOf e.dst ≠ some .source

private theorem decodeEdges_go_props (spec : Spec) (index : Nat) (rest : List Json)
    (seen : List String) (acc out : Array Edge)
    (hnodup : (acc.toList.map Edge.id).Nodup)
    (hseen : ∀ id ∈ acc.toList.map Edge.id, id ∈ seen)
    (hgood : ∀ e ∈ acc, EdgeGood spec e)
    (h : decodeEdges.go spec index rest seen acc = .ok out) :
    (out.toList.map Edge.id).Nodup ∧ (∀ e ∈ out, EdgeGood spec e) := by
  induction rest generalizing index seen acc with
  | nil =>
      simp [decodeEdges.go] at h
      subst h
      exact ⟨hnodup, hgood⟩
  | cons j js ih =>
      simp [decodeEdges.go] at h
      simp only [bind, Except.bind] at h
      cases hd : decodeEdge index j with
      | error e => simp [hd] at h
      | ok edge =>
          simp only [hd] at h
          split at h
          · simp at h
          · rename_i hnotseen
            simp only [orInvalid] at h
            cases hsrc : spec.kindOf edge.src with
            | none => simp [hsrc] at h
            | some s =>
              cases hdst : spec.kindOf edge.dst with
              | none => simp [hsrc, hdst] at h
              | some d =>
                simp only [hsrc, hdst, throw, throwThe, MonadExceptOf.throw] at h
                split at h
                · simp at h
                · rename_i hnotds
                  split at h
                  · simp at h
                  · rename_i hnots
                    have hgoodEdge : EdgeGood spec edge := by
                      refine ⟨?_, ?_, ?_, ?_⟩
                      · simp [hsrc]
                      · simp [hdst]
                      · intro heq
                        have hsd : s = .sink := Option.some.inj (by
                          rw [hsrc] at heq
                          exact heq)
                        exact hnots ((nodeKind_beq_eq_true_iff s .sink).mpr hsd)
                      · intro heq
                        have hdd : d = .source := Option.some.inj (by
                          rw [hdst] at heq
                          exact heq)
                        exact hnotds ((nodeKind_beq_eq_true_iff d .source).mpr hdd)
                    have hnodup' : ((acc.push edge).toList.map Edge.id).Nodup := by
                      rw [Array.toList_push, List.map_append, List.nodup_append]
                      refine ⟨hnodup, by simp, ?_⟩
                      intro a ha b hb
                      obtain rfl := List.mem_singleton.mp hb
                      intro heq
                      apply hnotseen
                      rw [← heq]
                      exact hseen a ha
                    have hseen' : ∀ id ∈ (acc.push edge).toList.map Edge.id,
                        id ∈ edge.id :: seen := by
                      intro id hid
                      rw [Array.toList_push, List.map_append, List.mem_append] at hid
                      rcases hid with hid | hid
                      · exact List.mem_cons_of_mem edge.id (hseen id hid)
                      · have hEq : id = edge.id := List.mem_singleton.mp hid
                        rw [hEq]
                        exact List.mem_cons_self ..
                    have hgood' : ∀ e ∈ acc.push edge, EdgeGood spec e := by
                      intro e he
                      rw [Array.mem_push] at he
                      rcases he with he | rfl
                      · exact hgood e he
                      · exact hgoodEdge
                    exact ih (index + 1) (edge.id :: seen) (acc.push edge)
                      hnodup' hseen' hgood' h

private theorem decodeEdges_props (arr : Array Json) (spec : Spec) (edges : Array Edge)
    (h : decodeEdges arr spec = .ok edges) :
    (edges.toList.map Edge.id).Nodup ∧ (∀ e ∈ edges, EdgeGood spec e) := by
  have hgo : decodeEdges.go spec 0 arr.toList [] #[] = .ok edges := by
    simpa [decodeEdges] using h
  exact decodeEdges_go_props spec 0 arr.toList [] #[] edges (by simp) (by simp) (by simp) hgo

private theorem decodeState_go_size (rest : List Json) (index : Nat) (acc out : Array EdgeState)
    (h : decodeState.go rest index acc = .ok out) :
    out.size = acc.size + rest.length := by
  induction rest generalizing index acc with
  | nil =>
      simp [decodeState.go] at h
      subst h
      simp
  | cons j js ih =>
      simp [decodeState.go] at h
      simp only [bind, Except.bind] at h
      cases hd : decodeEdgeState index j with
      | error e => simp [hd] at h
      | ok edge =>
          simp only [hd] at h
          have ih' := ih (index + 1) (acc.push edge) h
          have hpush : (acc.push edge).size = acc.size + 1 := by
            rw [Array.size, Array.size, Array.toList_push, List.length_append]
            simp
          rw [ih', hpush]
          simp [Nat.add_comm, Nat.add_left_comm]

private theorem decodeState_edges_size (input : Json) (spec : Spec) (st : State)
    (h : decodeState input spec = .ok st) : st.edges.size = spec.edges.size := by
  unfold decodeState at h
  simp only [bind, Bind.bind, Except.bind, pure, Pure.pure, Except.pure,
    throw, throwThe, MonadExceptOf.throw] at h
  repeat (split at h <;> try simp_all)
  subst h
  dsimp only at *
  have hsize := decodeState_go_size _ _ _ _ (by assumption)
  simp only [Array.size_empty, Nat.zero_add, Array.length_toList] at hsize
  omega

private theorem decodeSpec_sound (input : Json) (spec : Spec)
    (h : decodeSpec input = .ok spec) :
    spec.Sane ∧
    (spec.nodes.toList.map Node.id).Nodup ∧
    (spec.nodes.toList.filter (fun n => n.kind == .heater)).length = 1 ∧
    (spec.nodes.toList.filter (fun n => n.kind == .sink)).length = 1 ∧
    (∃ n ∈ spec.nodes, n.kind = .heater) ∧
    (∃ n ∈ spec.nodes, n.kind = .sink) ∧
    (spec.edges.toList.map Edge.id).Nodup ∧
    (∀ e ∈ spec.edges, EdgeGood spec e) := by
  unfold Spec.Sane
  unfold decodeSpec at h
  simp only [bind, Bind.bind, Except.bind, pure, Pure.pure, Except.pure,
    throw, throwThe, MonadExceptOf.throw] at h
  repeat (split at h <;> try simp_all)
  subst h
  dsimp only at *
  refine ⟨⟨by omega, by omega, by omega⟩, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · apply decodeNodes_nodup
    assumption
  · rw [← array_filter_size_eq]
    assumption
  · rw [← array_filter_size_eq]
    assumption
  · apply exists_node_of_filter_size_eq_one
    assumption
  · apply exists_node_of_filter_size_eq_one
    assumption
  · have hprops := decodeEdges_props _ _ _ (by assumption)
    exact hprops.1
  · have hprops := decodeEdges_props _ _ _ (by assumption)
    simpa [EdgeGood, Spec.kindOf] using hprops.2

private theorem Node.eq_of_mem_id_eq {l : List Node}
    (hnodup : (l.map Node.id).Nodup)
    {m n : Node} (hm : m ∈ l) (hn : n ∈ l) (hid : m.id = n.id) : m = n := by
  induction l with
  | nil => simp at hm
  | cons a t ih =>
      rw [List.map_cons, List.nodup_cons] at hnodup
      obtain ⟨hnota, hnodup_t⟩ := hnodup
      rw [List.mem_cons] at hm hn
      rcases hm with hm | hm
      · subst hm
        rcases hn with hn | hn
        · subst hn; rfl
        · apply absurd ?_ hnota
          rw [hid]
          exact List.mem_map.mpr ⟨n, hn, rfl⟩
      · rcases hn with hn | hn
        · subst hn
          apply absurd ?_ hnota
          rw [← hid]
          exact List.mem_map.mpr ⟨m, hm, rfl⟩
        · exact ih hnodup_t hm hn

private theorem Spec.kindOf_eq_some_of_mem (spec : Spec) (n : Node) (hn : n ∈ spec.nodes)
    (hnodup : (spec.nodes.toList.map Node.id).Nodup) :
    spec.kindOf n.id = some n.kind := by
  unfold Spec.kindOf
  cases hfind : spec.nodes.find? (fun m => m.id == n.id) with
  | none =>
      have hsome : (spec.nodes.find? (fun m => m.id == n.id)).isSome = true := by
        rw [Array.find?_isSome]
        exact ⟨n, hn, by simp⟩
      rw [hfind] at hsome
      simp at hsome
  | some m =>
      have hbeq : (m.id == n.id) = true := by
        simpa using (Array.find?_some (xs := spec.nodes) hfind)
      have hm : m ∈ spec.nodes := Array.mem_of_find?_eq_some hfind
      have hmid : m.id = n.id := by simpa using hbeq
      have hmeq : m = n := Node.eq_of_mem_id_eq hnodup
        (Array.mem_toList_iff.mpr hm) (Array.mem_toList_iff.mpr hn) hmid
      simp [hmeq]

private theorem decodeInput_components (input : Json) (spec : Spec) (st : State)
    (h : decodeInput input = .ok (spec, st)) :
    ∃ obj, asObject input "input" = .ok obj ∧
      decodeSpec obj = .ok spec ∧ decodeState obj spec = .ok st := by
  unfold decodeInput at h
  simp only [bind, Bind.bind, Except.bind, pure, Pure.pure, Except.pure] at h
  repeat (split at h <;> try simp_all)

/-- `decodeInput` が受け入れた `spec` / `state` は `Sane` かつ `WellFormed`。 -/
theorem decodeInput_sound (input : Json) (spec : Spec) (st : State)
    (h : decodeInput input = .ok (spec, st)) :
    spec.Sane ∧ spec.WellFormed st := by
  obtain ⟨obj, _, hspec, hstate⟩ := decodeInput_components input spec st h
  obtain ⟨hsane, hnodes_nodup, hheater_count, hsink_count,
    hheater_exists, hsink_exists, hedges_nodup, hedges_good⟩ :=
      decodeSpec_sound obj spec hspec
  have hstateLen := decodeState_edges_size obj spec st hstate
  refine ⟨hsane, ?_⟩
  refine
    { edgeLen := hstateLen
      src_mem := ?_
      dst_mem := ?_
      src_not_sink := ?_
      dst_not_source := ?_
      heater_exists := hheater_exists
      sink_exists := hsink_exists
      heater_count := hheater_count
      sink_count := hsink_count
      nodes_nodup := hnodes_nodup
      edges_nodup := hedges_nodup }
  · intro e he
    exact (hedges_good e he).1
  · intro e he
    exact (hedges_good e he).2.1
  · intro e he n hn hsrcEq hkind
    have hkindOf := Spec.kindOf_eq_some_of_mem spec n hn hnodes_nodup
    have hEq : spec.kindOf e.src = some .sink := by
      rw [hsrcEq, hkindOf, hkind]
    exact (hedges_good e he).2.2.1 hEq
  · intro e he n hn hdstEq hkind
    have hkindOf := Spec.kindOf_eq_some_of_mem spec n hn hnodes_nodup
    have hEq : spec.kindOf e.dst = some .source := by
      rw [hdstEq, hkindOf, hkind]
    exact (hedges_good e he).2.2.2 hEq

end LeanTrial
