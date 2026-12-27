import Lean
import LeanTrial.Model.Basic
import LeanTrial.Model.Verify
import LeanTrial.Model.WellFormed
import LeanTrial.Proof.Soundness
import LeanTrial.Proof.Arithmetic

/-!
# 集計補題

ノードごとの収支を足し合わせると、内部の辺は src と dst で 1 回ずつ現れて相殺する。
ここではその「二重計上」を証明する。

- `sumF`: リストの整数和
- `part`: 鍵が一致する要素だけの和
- `sum_parts_eq`: ノードごとの和の合計 = 全要素の和
-/

namespace LeanTrial

/-! ## リストの整数和 -/

/-- `f` を各要素に適用した和。 -/
def sumF {α : Type} (f : α → Int) (l : List α) : Int := (l.map f).sum

theorem sumF_nil {α : Type} (f : α → Int) : sumF f [] = 0 := by
  simp [sumF]

theorem sumF_cons {α : Type} (f : α → Int) (a : α) (l : List α) :
    sumF f (a :: l) = f a + sumF f l := by
  simp [sumF, List.sum_cons]

theorem sumF_append {α : Type} (f : α → Int) (a b : List α) :
    sumF f (a ++ b) = sumF f a + sumF f b := by
  simp [sumF, List.map_append, List.sum_append]

theorem sumF_add {α : Type} (f g : α → Int) (l : List α) :
    sumF (fun x => f x + g x) l = sumF f l + sumF g l := by
  induction l with
  | nil => simp [sumF]
  | cons a t ih => simp only [sumF_cons, ih]; omega

theorem sumF_const_zero {α : Type} (l : List α) :
    sumF (fun _ : α => (0 : Int)) l = 0 := by
  induction l with
  | nil => simp [sumF]
  | cons a t ih => simp only [sumF_cons, ih, Int.add_zero]

theorem sumF_eq_zero_of_forall {α : Type} (f : α → Int) (l : List α)
    (h : ∀ x ∈ l, f x = 0) : sumF f l = 0 := by
  induction l with
  | nil => simp [sumF]
  | cons a t ih =>
    simp only [sumF_cons, h a (by simp), ih (fun x hx => h x (by simp [hx])), Int.zero_add]

/-- 鍵が `v` に一致する要素だけの `f` の和。 -/
def part {α : Type} (key : α → String) (f : α → Int) (l : List α) (v : String) : Int :=
  sumF f (l.filter (fun a => key a == v))

theorem part_cons {α : Type} (key : α → String) (f : α → Int) (a : α) (l : List α)
    (v : String) :
    part key f (a :: l) v = (if key a == v then f a else 0) + part key f l v := by
  unfold part
  by_cases h : (key a == v) = true
  · have hpos : List.filter (fun x => key x == v) (a :: l)
        = a :: List.filter (fun x => key x == v) l :=
      List.filter_cons_of_pos (p := fun x => key x == v) h
    rw [hpos, sumF_cons, ite_eq_left h]
  · have hneg : List.filter (fun x => key x == v) (a :: l)
        = List.filter (fun x => key x == v) l :=
      List.filter_cons_of_neg (p := fun x => key x == v) h
    rw [hneg, ite_eq_right h, Int.zero_add]

/-- 一意な `d` に対して、指示関数の和は `c` か 0。 -/
theorem sumF_indicator (ids : List String) (d : String) (c : Int) (hnodup : ids.Nodup) :
    sumF (fun id => if d == id then c else 0) ids = if d ∈ ids then c else 0 := by
  induction ids with
  | nil => simp [sumF]
  | cons h t ih =>
    rw [List.nodup_cons] at hnodup
    obtain ⟨hnotmem, hnodup_t⟩ := hnodup
    simp only [sumF_cons, ih hnodup_t]
    by_cases heq : d = h
    · subst heq
      have hnot : ¬ d ∈ t := hnotmem
      have hbeq : (d == d) = true := by simp
      simp [hnot]
    · have hbeq : (d == h) = false := by
        simp [heq]
      have hmem : d ∈ h :: t ↔ d ∈ t := by
        simp [heq]
      simp [hbeq, hmem]

/-- 二重計上：ノードごとの和の合計は、全要素の和に等しい。 -/
theorem sum_parts_eq {α : Type} (key : α → String) (f : α → Int)
    (ids : List String) (l : List α)
    (hkey : ∀ a ∈ l, key a ∈ ids) (hnodup : ids.Nodup) :
    sumF (fun id => part key f l id) ids = sumF f l := by
  induction l with
  | nil =>
    have hzero : ∀ id ∈ ids, part key f [] id = 0 := by
      intro id _
      simp [part, sumF]
    rw [sumF_eq_zero_of_forall _ _ hzero]
    simp [sumF]
  | cons a t ih =>
    have hkey_t : ∀ x ∈ t, key x ∈ ids := fun x hx => hkey x (by simp [hx])
    have ih' := ih hkey_t
    have hstep : ∀ id ∈ ids,
        part key f (a :: t) id = (if key a == id then f a else 0) + part key f t id := by
      intro id _
      exact part_cons key f a t id
    -- 各点で分解して和を分ける
    rw [show (fun id => part key f (a :: t) id) =
        (fun id => (if key a == id then f a else 0) + part key f t id) from by
      funext id; exact part_cons key f a t id]
    rw [sumF_add]
    rw [sumF_indicator ids (key a) (f a) hnodup]
    rw [ite_eq_left (hkey a (by simp))]
    rw [ih']
    simp [sumF_cons]

/-! ## `inflow` / `outflow` をフィルタの和にする -/

theorem foldl_inflow_fst (ps : List EdgePair) (v : String) (a b : Int) :
    (ps.foldl
      (fun acc p => if p.1.dst == v then (acc.1 + p.2.flow, acc.2 + p.2.heat) else acc)
      (a, b)).1 =
      a + part (fun p : EdgePair => p.1.dst) (fun p : EdgePair => p.2.flow) ps v := by
  induction ps generalizing a b with
  | nil => simp [part, sumF]
  | cons p ps ih =>
    rw [List.foldl_cons]
    by_cases h : (p.1.dst == v) = true
    · rw [ite_eq_left h]
      rw [ih (a + p.2.flow) (b + p.2.heat)]
      rw [part_cons, ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      rw [ih a b]
      rw [part_cons, ite_eq_right h]
      omega

theorem foldl_inflow_snd (ps : List EdgePair) (v : String) (a b : Int) :
    (ps.foldl
      (fun acc p => if p.1.dst == v then (acc.1 + p.2.flow, acc.2 + p.2.heat) else acc)
      (a, b)).2 =
      b + part (fun p : EdgePair => p.1.dst) (fun p : EdgePair => p.2.heat) ps v := by
  induction ps generalizing a b with
  | nil => simp [part, sumF]
  | cons p ps ih =>
    rw [List.foldl_cons]
    by_cases h : (p.1.dst == v) = true
    · rw [ite_eq_left h]
      rw [ih (a + p.2.flow) (b + p.2.heat)]
      rw [part_cons, ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      rw [ih a b]
      rw [part_cons, ite_eq_right h]
      omega

theorem foldl_outflow_fst (ps : List EdgePair) (v : String) (a b : Int) :
    (ps.foldl
      (fun acc p => if p.1.src == v then (acc.1 + p.2.flow, acc.2 + p.2.heat) else acc)
      (a, b)).1 =
      a + part (fun p : EdgePair => p.1.src) (fun p : EdgePair => p.2.flow) ps v := by
  induction ps generalizing a b with
  | nil => simp [part, sumF]
  | cons p ps ih =>
    rw [List.foldl_cons]
    by_cases h : (p.1.src == v) = true
    · rw [ite_eq_left h]
      rw [ih (a + p.2.flow) (b + p.2.heat)]
      rw [part_cons, ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      rw [ih a b]
      rw [part_cons, ite_eq_right h]
      omega

theorem foldl_outflow_snd (ps : List EdgePair) (v : String) (a b : Int) :
    (ps.foldl
      (fun acc p => if p.1.src == v then (acc.1 + p.2.flow, acc.2 + p.2.heat) else acc)
      (a, b)).2 =
      b + part (fun p : EdgePair => p.1.src) (fun p : EdgePair => p.2.heat) ps v := by
  induction ps generalizing a b with
  | nil => simp [part, sumF]
  | cons p ps ih =>
    rw [List.foldl_cons]
    by_cases h : (p.1.src == v) = true
    · rw [ite_eq_left h]
      rw [ih (a + p.2.flow) (b + p.2.heat)]
      rw [part_cons, ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      rw [ih a b]
      rw [part_cons, ite_eq_right h]
      omega

theorem inflow_fst_eq (pairs : Array EdgePair) (v : String) :
    (inflow pairs v).1 =
      part (fun p : EdgePair => p.1.dst) (fun p : EdgePair => p.2.flow) pairs.toList v := by
  unfold inflow
  rw [← Array.foldl_toList]
  have h := foldl_inflow_fst pairs.toList v 0 0
  simpa using h

theorem inflow_snd_eq (pairs : Array EdgePair) (v : String) :
    (inflow pairs v).2 =
      part (fun p : EdgePair => p.1.dst) (fun p : EdgePair => p.2.heat) pairs.toList v := by
  unfold inflow
  rw [← Array.foldl_toList]
  have h := foldl_inflow_snd pairs.toList v 0 0
  simpa using h

theorem outflow_fst_eq (pairs : Array EdgePair) (v : String) :
    (outflow pairs v).1 =
      part (fun p : EdgePair => p.1.src) (fun p : EdgePair => p.2.flow) pairs.toList v := by
  unfold outflow
  rw [← Array.foldl_toList]
  have h := foldl_outflow_fst pairs.toList v 0 0
  simpa using h

theorem outflow_snd_eq (pairs : Array EdgePair) (v : String) :
    (outflow pairs v).2 =
      part (fun p : EdgePair => p.1.src) (fun p : EdgePair => p.2.heat) pairs.toList v := by
  unfold outflow
  rw [← Array.foldl_toList]
  have h := foldl_outflow_snd pairs.toList v 0 0
  simpa using h


/-! ## ノードごとの和 = 全辺の和 -/

theorem sumF_map {α β : Type} (f : β → Int) (g : α → β) (l : List α) :
    sumF (fun a => f (g a)) l = sumF f (l.map g) := by
  unfold sumF
  rw [List.map_map]
  rfl

theorem sumF_congr {α : Type} (f g : α → Int) (l : List α)
    (h : ∀ x ∈ l, f x = g x) : sumF f l = sumF g l := by
  induction l with
  | nil => rfl
  | cons a t ih =>
    simp only [sumF_cons, h a (by simp), ih (fun x hx => h x (by simp [hx]))]

/-- ノード id の列。 -/
def Spec.nodeIds (spec : Spec) : List String :=
  spec.nodes.toList.map (fun n => n.id)

theorem List.mem_fst_of_mem_zip {α β : Type} {xs : List α} {ys : List β} {p : α × β}
    (h : p ∈ List.zip xs ys) : p.1 ∈ xs := by
  induction xs generalizing ys with
  | nil => simp [List.zip_nil_left] at h
  | cons x xs ih =>
    cases ys with
    | nil => simp at h
    | cons y ys =>
      simp only [List.zip_cons_cons, List.mem_cons] at h
      rcases h with ⟨rfl, rfl⟩ | h
      · simp
      · exact List.mem_cons_of_mem x (ih h)

theorem mem_edges_of_mem_pairs {spec : Spec} {st : State} {p : EdgePair}
    (hp : p ∈ (spec.pairs st).toList) : p.1 ∈ spec.edges := by
  have hp' : p ∈ List.zip spec.edges.toList st.edges.toList := by
    simpa [Spec.pairs] using hp
  exact Array.mem_toList_iff.mp (List.mem_fst_of_mem_zip hp')

theorem Spec.mem_nodeIds_of_kindOf_ne_none {spec : Spec} {id : String}
    (h : spec.kindOf id ≠ none) : id ∈ spec.nodeIds := by
  unfold Spec.kindOf at h
  cases hfind : spec.nodes.find? (fun n => n.id == id) with
  | none => simp [hfind] at h
  | some n =>
    have hb : (n.id == id) = true := by
      simpa using (Array.find?_some (xs := spec.nodes) hfind)
    have hn : n ∈ spec.nodes := Array.mem_of_find?_eq_some hfind
    have heq : n.id = id := by simpa using hb
    unfold Spec.nodeIds
    rw [← heq]
    exact List.mem_map.mpr ⟨n, Array.mem_toList_iff.mpr hn, rfl⟩

theorem mem_nodeIds_of_edge_dst {spec : Spec} {st : State} (hw : spec.WellFormed st)
    {p : EdgePair} (hp : p ∈ (spec.pairs st).toList) : p.1.dst ∈ spec.nodeIds := by
  have he : p.1 ∈ spec.edges := mem_edges_of_mem_pairs hp
  exact Spec.mem_nodeIds_of_kindOf_ne_none (hw.dst_mem p.1 he)

theorem mem_nodeIds_of_edge_src {spec : Spec} {st : State} (hw : spec.WellFormed st)
    {p : EdgePair} (hp : p ∈ (spec.pairs st).toList) : p.1.src ∈ spec.nodeIds := by
  have he : p.1 ∈ spec.edges := mem_edges_of_mem_pairs hp
  exact Spec.mem_nodeIds_of_kindOf_ne_none (hw.src_mem p.1 he)

/-- 流入の質量の合計 = 全辺の質量流量の合計。 -/
theorem sum_inflow_flow (spec : Spec) (st : State) (hw : spec.WellFormed st) :
    sumF (fun n : Node => (inflow (spec.pairs st) n.id).1) spec.nodes.toList
      = sumF (fun p : EdgePair => p.2.flow) (spec.pairs st).toList := by
  have hL : sumF (fun n : Node => (inflow (spec.pairs st) n.id).1) spec.nodes.toList
      = sumF (fun id => part (fun p : EdgePair => p.1.dst) (fun p : EdgePair => p.2.flow)
          (spec.pairs st).toList id) (spec.nodeIds) := by
    rw [show (fun n : Node => (inflow (spec.pairs st) n.id).1)
        = (fun n : Node => part (fun p : EdgePair => p.1.dst)
            (fun p : EdgePair => p.2.flow) (spec.pairs st).toList n.id) from by
      funext n; exact inflow_fst_eq (spec.pairs st) n.id]
    exact sumF_map (fun id => part (fun p : EdgePair => p.1.dst)
      (fun p : EdgePair => p.2.flow) (spec.pairs st).toList id)
      (fun n : Node => n.id) spec.nodes.toList
  rw [hL]
  exact sum_parts_eq (fun p : EdgePair => p.1.dst) (fun p : EdgePair => p.2.flow)
    (spec.nodeIds) (spec.pairs st).toList
    (fun p hp => mem_nodeIds_of_edge_dst hw hp) hw.nodes_nodup

/-- 流入の熱の合計 = 全辺の熱流量の合計。 -/
theorem sum_inflow_heat (spec : Spec) (st : State) (hw : spec.WellFormed st) :
    sumF (fun n : Node => (inflow (spec.pairs st) n.id).2) spec.nodes.toList
      = sumF (fun p : EdgePair => p.2.heat) (spec.pairs st).toList := by
  have hL : sumF (fun n : Node => (inflow (spec.pairs st) n.id).2) spec.nodes.toList
      = sumF (fun id => part (fun p : EdgePair => p.1.dst) (fun p : EdgePair => p.2.heat)
          (spec.pairs st).toList id) (spec.nodeIds) := by
    rw [show (fun n : Node => (inflow (spec.pairs st) n.id).2)
        = (fun n : Node => part (fun p : EdgePair => p.1.dst)
            (fun p : EdgePair => p.2.heat) (spec.pairs st).toList n.id) from by
      funext n; exact inflow_snd_eq (spec.pairs st) n.id]
    exact sumF_map (fun id => part (fun p : EdgePair => p.1.dst)
      (fun p : EdgePair => p.2.heat) (spec.pairs st).toList id)
      (fun n : Node => n.id) spec.nodes.toList
  rw [hL]
  exact sum_parts_eq (fun p : EdgePair => p.1.dst) (fun p : EdgePair => p.2.heat)
    (spec.nodeIds) (spec.pairs st).toList
    (fun p hp => mem_nodeIds_of_edge_dst hw hp) hw.nodes_nodup

/-- 流出の質量の合計 = 全辺の質量流量の合計。 -/
theorem sum_outflow_flow (spec : Spec) (st : State) (hw : spec.WellFormed st) :
    sumF (fun n : Node => (outflow (spec.pairs st) n.id).1) spec.nodes.toList
      = sumF (fun p : EdgePair => p.2.flow) (spec.pairs st).toList := by
  have hL : sumF (fun n : Node => (outflow (spec.pairs st) n.id).1) spec.nodes.toList
      = sumF (fun id => part (fun p : EdgePair => p.1.src) (fun p : EdgePair => p.2.flow)
          (spec.pairs st).toList id) (spec.nodeIds) := by
    rw [show (fun n : Node => (outflow (spec.pairs st) n.id).1)
        = (fun n : Node => part (fun p : EdgePair => p.1.src)
            (fun p : EdgePair => p.2.flow) (spec.pairs st).toList n.id) from by
      funext n; exact outflow_fst_eq (spec.pairs st) n.id]
    exact sumF_map (fun id => part (fun p : EdgePair => p.1.src)
      (fun p : EdgePair => p.2.flow) (spec.pairs st).toList id)
      (fun n : Node => n.id) spec.nodes.toList
  rw [hL]
  exact sum_parts_eq (fun p : EdgePair => p.1.src) (fun p : EdgePair => p.2.flow)
    (spec.nodeIds) (spec.pairs st).toList
    (fun p hp => mem_nodeIds_of_edge_src hw hp) hw.nodes_nodup

/-- 流出の熱の合計 = 全辺の熱流量の合計。 -/
theorem sum_outflow_heat (spec : Spec) (st : State) (hw : spec.WellFormed st) :
    sumF (fun n : Node => (outflow (spec.pairs st) n.id).2) spec.nodes.toList
      = sumF (fun p : EdgePair => p.2.heat) (spec.pairs st).toList := by
  have hL : sumF (fun n : Node => (outflow (spec.pairs st) n.id).2) spec.nodes.toList
      = sumF (fun id => part (fun p : EdgePair => p.1.src) (fun p : EdgePair => p.2.heat)
          (spec.pairs st).toList id) (spec.nodeIds) := by
    rw [show (fun n : Node => (outflow (spec.pairs st) n.id).2)
        = (fun n : Node => part (fun p : EdgePair => p.1.src)
            (fun p : EdgePair => p.2.heat) (spec.pairs st).toList n.id) from by
      funext n; exact outflow_snd_eq (spec.pairs st) n.id]
    exact sumF_map (fun id => part (fun p : EdgePair => p.1.src)
      (fun p : EdgePair => p.2.heat) (spec.pairs st).toList id)
      (fun n : Node => n.id) spec.nodes.toList
  rw [hL]
  exact sum_parts_eq (fun p : EdgePair => p.1.src) (fun p : EdgePair => p.2.heat)
    (spec.nodeIds) (spec.pairs st).toList
    (fun p hp => mem_nodeIds_of_edge_src hw hp) hw.nodes_nodup

/-! ## 和の線形性と種別ごとの分解 -/

theorem sumF_neg {α : Type} (f : α → Int) (l : List α) :
    sumF (fun x => -f x) l = -sumF f l := by
  induction l with
  | nil => simp [sumF]
  | cons a t ih => simp only [sumF_cons, ih]; omega

theorem sumF_sub {α : Type} (f g : α → Int) (l : List α) :
    sumF (fun x => f x - g x) l = sumF f l - sumF g l := by
  induction l with
  | nil => simp [sumF]
  | cons a t ih => simp only [sumF_cons, ih]; omega

theorem sumF_mul_left {α : Type} (c : Int) (f : α → Int) (l : List α) :
    sumF (fun x => c * f x) l = c * sumF f l := by
  induction l with
  | nil => simp [sumF]
  | cons a t ih =>
    simp only [sumF_cons, ih]
    rw [Int.mul_add]

theorem sumF_const_mul_length {α : Type} (c : Int) (l : List α) :
    sumF (fun _ : α => c) l = c * l.length := by
  induction l with
  | nil => simp [sumF]
  | cons a t ih =>
    simp only [sumF_cons, ih, List.length_cons]
    rw [Int.natCast_add_one, Int.mul_add, Int.mul_one]
    omega

theorem NodeKind.beq_eq_true_iff (a b : NodeKind) : (a == b) = true ↔ a = b := by
  cases a <;> cases b <;> decide

theorem sumF_by_kinds (g : Node → Int) (nodes : List Node) :
    sumF g nodes =
      sumF g (nodes.filter (fun n => n.kind == .source))
      + sumF g (nodes.filter (fun n => n.kind == .heater))
      + sumF g (nodes.filter (fun n => n.kind == .tank))
      + sumF g (nodes.filter (fun n => n.kind == .sink)) := by
  induction nodes with
  | nil => simp [sumF]
  | cons n rest ih =>
    cases hk : n.kind <;>
      simp [sumF_cons, List.filter_cons_of_pos, List.filter_cons_of_neg, ih, hk,
        NodeKind.beq_eq_true_iff] <;> omega

/-- 種別 `k` のノードだけの和。 -/
def sumKind (spec : Spec) (k : NodeKind) (g : Node → Int) : Int :=
  sumF g (spec.nodes.toList.filter (fun n => n.kind == k))

theorem sum_kinds (spec : Spec) (g : Node → Int) :
    sumF g spec.nodes.toList =
      sumKind spec .source g + sumKind spec .heater g
        + sumKind spec .tank g + sumKind spec .sink g :=
  sumF_by_kinds g spec.nodes.toList

theorem kind_eq_of_mem_filter {l : List Node} {k : NodeKind} {n : Node}
    (h : n ∈ l.filter (fun x => x.kind == k)) : n.kind = k := by
  rw [List.mem_filter] at h
  exact (NodeKind.beq_eq_true_iff n.kind k).mp h.2

theorem length_filter_of_count {spec : Spec} {k : NodeKind}
    (h : (spec.nodes.toList.filter (fun n => n.kind == k)).length = 1) :
    ∃ n, spec.nodes.toList.filter (fun n => n.kind == k) = [n] := by
  have := List.length_eq_one_iff.mp h
  exact this

/-! ## 流入・流出のゼロ（`source` / `sink`） -/

theorem part_eq_zero_of_no_match {α : Type} (key : α → String) (f : α → Int)
    (l : List α) (v : String) (h : ∀ x ∈ l, key x ≠ v) :
    part key f l v = 0 := by
  unfold part
  have hempty : l.filter (fun x => key x == v) = [] := by
    rw [List.filter_eq_nil_iff]
    intro x hx hb
    exact h x hx (by simpa using hb)
  rw [hempty]
  simp [sumF]

/-- `source` ノードへの流入はない。 -/
theorem Spec.WellFormed.inflow_eq_zero_of_source {spec : Spec} {st : State}
    (hw : spec.WellFormed st) {n : Node} (hn : n ∈ spec.nodes) (hk : n.kind = .source) :
    inflow (spec.pairs st) n.id = (0, 0) := by
  have h : ∀ p ∈ (spec.pairs st).toList, p.1.dst ≠ n.id := by
    intro p hp hd
    have he : p.1 ∈ spec.edges := mem_edges_of_mem_pairs hp
    exact hw.dst_not_source p.1 he n hn hd hk
  refine Prod.ext ?_ ?_
  · rw [inflow_fst_eq]
    exact part_eq_zero_of_no_match _ _ _ _ h
  · rw [inflow_snd_eq]
    exact part_eq_zero_of_no_match _ _ _ _ h

/-- `sink` ノードからの流出はない。 -/
theorem Spec.WellFormed.outflow_eq_zero_of_sink {spec : Spec} {st : State}
    (hw : spec.WellFormed st) {n : Node} (hn : n ∈ spec.nodes) (hk : n.kind = .sink) :
    outflow (spec.pairs st) n.id = (0, 0) := by
  have h : ∀ p ∈ (spec.pairs st).toList, p.1.src ≠ n.id := by
    intro p hp hs
    have he : p.1 ∈ spec.edges := mem_edges_of_mem_pairs hp
    exact hw.src_not_sink p.1 he n hn hs hk
  refine Prod.ext ?_ ?_
  · rw [outflow_fst_eq]
    exact part_eq_zero_of_no_match _ _ _ _ h
  · rw [outflow_snd_eq]
    exact part_eq_zero_of_no_match _ _ _ _ h

/-! ## ノード単位の量と残差 -/

/-- ノードの流入質量流量。 -/
def nodeInFlow (spec : Spec) (st : State) (n : Node) : Int :=
  (inflow (spec.pairs st) n.id).1

/-- ノードの流入熱流量。 -/
def nodeInHeat (spec : Spec) (st : State) (n : Node) : Int :=
  (inflow (spec.pairs st) n.id).2

/-- ノードの流出質量流量。 -/
def nodeOutFlow (spec : Spec) (st : State) (n : Node) : Int :=
  (outflow (spec.pairs st) n.id).1

/-- ノードの流出熱流量。 -/
def nodeOutHeat (spec : Spec) (st : State) (n : Node) : Int :=
  (outflow (spec.pairs st) n.id).2

/-- 質量収支の残差（`NodeOK` の質量条件）。 -/
def massResidual (spec : Spec) (st : State) (n : Node) : Int :=
  match n.kind with
  | .source => 0
  | .heater => nodeInFlow spec st n - nodeOutFlow spec st n
  | .tank => nodeInFlow spec st n - nodeOutFlow spec st n
  | .sink => nodeInFlow spec st n - spec.demand

/-- 熱収支の残差（`NodeOK` の熱条件）。 -/
def heatResidual (spec : Spec) (st : State) (n : Node) : Int :=
  match n.kind with
  | .source => nodeOutHeat spec st n - spec.coldTemperature * nodeOutFlow spec st n
  | .heater => nodeInHeat spec st n + st.heaterPower - nodeOutHeat spec st n
  | .tank => nodeInHeat spec st n - nodeOutHeat spec st n
  | .sink => 0

theorem massResidual_eq_zero (spec : Spec) (st : State)
    (hf : (spec.verify st).feasible = true) {n : Node} (hn : n ∈ spec.nodes) :
    massResidual spec st n = 0 := by
  have hok : NodeOK spec st n := feasible_node hf n hn
  cases hk : n.kind <;>
    simp only [NodeOK, massResidual, nodeInFlow, nodeOutFlow, hk] at hok ⊢ <;>
    omega

theorem heatResidual_eq_zero (spec : Spec) (st : State)
    (hf : (spec.verify st).feasible = true) {n : Node} (hn : n ∈ spec.nodes) :
    heatResidual spec st n = 0 := by
  have hok : NodeOK spec st n := feasible_node hf n hn
  cases hk : n.kind <;>
    simp only [NodeOK, heatResidual, nodeInHeat, nodeOutHeat, nodeOutFlow, hk] at hok ⊢ <;>
    omega

/-! ## 収支の寄与と全体の和 -/

/-- 質量収支の和をとったときのノードの寄与。 -/
def massContribution (spec : Spec) (st : State) (n : Node) : Int :=
  match n.kind with
  | .source => -nodeOutFlow spec st n
  | .heater => 0
  | .tank => 0
  | .sink => spec.demand

/-- 熱収支の和をとったときのノードの寄与。 -/
def heatContribution (spec : Spec) (st : State) (n : Node) : Int :=
  match n.kind with
  | .source => -(spec.coldTemperature * nodeOutFlow spec st n)
  | .heater => -st.heaterPower
  | .tank => 0
  | .sink => nodeInHeat spec st n

theorem mass_telescope (spec : Spec) (st : State) (hw : spec.WellFormed st)
    (hf : (spec.verify st).feasible = true) {n : Node} (hn : n ∈ spec.nodes) :
    nodeInFlow spec st n - nodeOutFlow spec st n = massContribution spec st n := by
  have hm := massResidual_eq_zero spec st hf hn
  cases hk : n.kind with
  | source =>
    have hz := hw.inflow_eq_zero_of_source hn hk
    simp [nodeInFlow, hz, massContribution, hk]
  | heater =>
    simpa [massResidual, massContribution, hk] using hm
  | tank =>
    simpa [massResidual, massContribution, hk] using hm
  | sink =>
    have hz := hw.outflow_eq_zero_of_sink hn hk
    simp [massResidual, massContribution, nodeOutFlow, hz, hk] at hm ⊢
    omega

theorem heat_telescope (spec : Spec) (st : State) (hw : spec.WellFormed st)
    (hf : (spec.verify st).feasible = true) {n : Node} (hn : n ∈ spec.nodes) :
    nodeInHeat spec st n - nodeOutHeat spec st n = heatContribution spec st n := by
  have hh := heatResidual_eq_zero spec st hf hn
  cases hk : n.kind with
  | source =>
    have hz := hw.inflow_eq_zero_of_source hn hk
    simp [heatResidual, heatContribution, nodeInHeat, nodeOutFlow, hz, hk] at hh ⊢
    omega
  | heater =>
    simp [heatResidual, heatContribution, hk] at hh ⊢
    omega
  | tank =>
    simp [heatResidual, heatContribution, hk] at hh ⊢
    omega
  | sink =>
    have hz := hw.outflow_eq_zero_of_sink hn hk
    simp [heatContribution, nodeOutHeat, hz, hk]

theorem sum_massContribution (spec : Spec) (st : State) (hw : spec.WellFormed st)
    (hf : (spec.verify st).feasible = true) :
    sumF (massContribution spec st) spec.nodes.toList = 0 := by
  have h1 : sumF (nodeInFlow spec st) spec.nodes.toList
      = sumF (fun p : EdgePair => p.2.flow) (spec.pairs st).toList :=
    sum_inflow_flow spec st hw
  have h2 : sumF (nodeOutFlow spec st) spec.nodes.toList
      = sumF (fun p : EdgePair => p.2.flow) (spec.pairs st).toList :=
    sum_outflow_flow spec st hw
  have htele : sumF (fun n => nodeInFlow spec st n - nodeOutFlow spec st n)
      spec.nodes.toList = 0 := by
    rw [sumF_sub, h1, h2]
    omega
  rw [← sumF_congr (fun n => nodeInFlow spec st n - nodeOutFlow spec st n)
    (massContribution spec st) spec.nodes.toList
    (fun n hn => mass_telescope spec st hw hf (Array.mem_toList_iff.mp hn))]
  exact htele

theorem sum_heatContribution (spec : Spec) (st : State) (hw : spec.WellFormed st)
    (hf : (spec.verify st).feasible = true) :
    sumF (heatContribution spec st) spec.nodes.toList = 0 := by
  have h1 : sumF (nodeInHeat spec st) spec.nodes.toList
      = sumF (fun p : EdgePair => p.2.heat) (spec.pairs st).toList :=
    sum_inflow_heat spec st hw
  have h2 : sumF (nodeOutHeat spec st) spec.nodes.toList
      = sumF (fun p : EdgePair => p.2.heat) (spec.pairs st).toList :=
    sum_outflow_heat spec st hw
  have htele : sumF (fun n => nodeInHeat spec st n - nodeOutHeat spec st n)
      spec.nodes.toList = 0 := by
    rw [sumF_sub, h1, h2]
    omega
  rw [← sumF_congr (fun n => nodeInHeat spec st n - nodeOutHeat spec st n)
    (heatContribution spec st) spec.nodes.toList
    (fun n hn => heat_telescope spec st hw hf (Array.mem_toList_iff.mp hn))]
  exact htele

/-! ## 種別ごとの和の評価 -/

theorem sumKind_congr {spec : Spec} {k : NodeKind} {f g : Node → Int}
    (h : ∀ n ∈ spec.nodes.toList.filter (fun n => n.kind == k), f n = g n) :
    sumKind spec k f = sumKind spec k g := by
  unfold sumKind
  exact sumF_congr f g _ h

theorem sumKind_eq_of_singleton {spec : Spec} {k : NodeKind} (g : Node → Int)
    (hcount : (spec.nodes.toList.filter (fun n => n.kind == k)).length = 1)
    {n : Node} (hn : n ∈ spec.nodes) (hk : n.kind = k) :
    sumKind spec k g = g n := by
  unfold sumKind
  have hmem : n ∈ spec.nodes.toList.filter (fun n => n.kind == k) := by
    rw [List.mem_filter]
    exact ⟨Array.mem_toList_iff.mpr hn, (NodeKind.beq_eq_true_iff n.kind k).mpr hk⟩
  obtain ⟨a, ha⟩ := List.length_eq_one_iff.mp hcount
  have hmem' : n ∈ [a] := by rw [← ha]; exact hmem
  rw [List.mem_singleton] at hmem'
  subst hmem'
  rw [ha]
  simp [sumF]

theorem sumKind_const {spec : Spec} {k : NodeKind} (c : Int)
    (hcount : (spec.nodes.toList.filter (fun n => n.kind == k)).length = 1) :
    sumKind spec k (fun _ => c) = c := by
  unfold sumKind
  rw [sumF_const_mul_length, hcount]
  simp

theorem sumKind_zero {spec : Spec} {k : NodeKind} :
    sumKind spec k (fun _ => (0 : Int)) = 0 := by
  unfold sumKind
  exact sumF_const_zero _

theorem sumKind_massContribution_source (spec : Spec) (st : State) :
    sumKind spec .source (massContribution spec st)
      = -sumKind spec .source (nodeOutFlow spec st) := by
  unfold sumKind
  rw [← sumF_neg]
  exact sumF_congr _ _ _ (fun n hn => by
    have hk : n.kind = .source := kind_eq_of_mem_filter hn
    simp [massContribution, hk])

theorem sumKind_massContribution_heater (spec : Spec) (st : State) :
    sumKind spec .heater (massContribution spec st) = 0 := by
  unfold sumKind
  exact sumF_eq_zero_of_forall _ _ (fun n hn => by
    have hk : n.kind = .heater := kind_eq_of_mem_filter hn
    simp [massContribution, hk])

theorem sumKind_massContribution_tank (spec : Spec) (st : State) :
    sumKind spec .tank (massContribution spec st) = 0 := by
  unfold sumKind
  exact sumF_eq_zero_of_forall _ _ (fun n hn => by
    have hk : n.kind = .tank := kind_eq_of_mem_filter hn
    simp [massContribution, hk])

theorem sumKind_massContribution_sink (spec : Spec) (st : State) (hw : spec.WellFormed st) :
    sumKind spec .sink (massContribution spec st) = spec.demand := by
  have hcongr : ∀ n ∈ spec.nodes.toList.filter (fun n => n.kind == .sink),
      massContribution spec st n = spec.demand := by
    intro n hn
    have hk : n.kind = .sink := kind_eq_of_mem_filter hn
    simp [massContribution, hk]
  rw [sumKind_congr hcongr]
  exact sumKind_const spec.demand hw.sink_count

theorem sumKind_heatContribution_source (spec : Spec) (st : State) :
    sumKind spec .source (heatContribution spec st)
      = -spec.coldTemperature * sumKind spec .source (nodeOutFlow spec st) := by
  unfold sumKind
  have hcongr : ∀ n ∈ spec.nodes.toList.filter (fun n => n.kind == .source),
      heatContribution spec st n = -(spec.coldTemperature * nodeOutFlow spec st n) := by
    intro n hn
    have hk : n.kind = .source := kind_eq_of_mem_filter hn
    simp [heatContribution, hk]
  rw [sumF_congr _ _ _ hcongr, sumF_neg, sumF_mul_left, Int.neg_mul]

theorem sumKind_heatContribution_heater (spec : Spec) (st : State)
    (hw : spec.WellFormed st) :
    sumKind spec .heater (heatContribution spec st) = -st.heaterPower := by
  have hcongr : ∀ n ∈ spec.nodes.toList.filter (fun n => n.kind == .heater),
      heatContribution spec st n = -st.heaterPower := by
    intro n hn
    have hk : n.kind = .heater := kind_eq_of_mem_filter hn
    simp [heatContribution, hk]
  rw [sumKind_congr hcongr]
  exact sumKind_const (-st.heaterPower) hw.heater_count

theorem sumKind_heatContribution_tank (spec : Spec) (st : State) :
    sumKind spec .tank (heatContribution spec st) = 0 := by
  unfold sumKind
  exact sumF_eq_zero_of_forall _ _ (fun n hn => by
    have hk : n.kind = .tank := kind_eq_of_mem_filter hn
    simp [heatContribution, hk])

theorem sumKind_heatContribution_sink (spec : Spec) (st : State) (hw : spec.WellFormed st)
    {n : Node} (hn : n ∈ spec.nodes) (hk : n.kind = .sink) :
    sumKind spec .sink (heatContribution spec st) = nodeInHeat spec st n := by
  have hcongr : ∀ m ∈ spec.nodes.toList.filter (fun m => m.kind == .sink),
      heatContribution spec st m = nodeInHeat spec st m := by
    intro m hm
    have hk' : m.kind = .sink := kind_eq_of_mem_filter hm
    simp [heatContribution, hk']
  have hval : sumKind spec .sink (nodeInHeat spec st) = nodeInHeat spec st n :=
    sumKind_eq_of_singleton (nodeInHeat spec st) hw.sink_count hn hk
  rw [sumKind_congr hcongr, hval]

/-! ## 系全体の収支とヒーター出力の下界 -/

/-- `source` ノードの流出質量流量の合計は需要量に等しい（質量保存）。 -/
theorem supply_eq_demand (spec : Spec) (st : State) (hw : spec.WellFormed st)
    (hf : (spec.verify st).feasible = true) :
    sumKind spec .source (nodeOutFlow spec st) = spec.demand := by
  have h := sum_massContribution spec st hw hf
  rw [sum_kinds spec (massContribution spec st)] at h
  rw [sumKind_massContribution_source, sumKind_massContribution_heater,
    sumKind_massContribution_tank, sumKind_massContribution_sink spec st hw] at h
  omega

/-- 蛇口に流入する熱流量は、ヒーター出力と給水由来の熱の合計に等しい（熱保存）。 -/
theorem sink_inflow_by_balance (spec : Spec) (st : State) (hw : spec.WellFormed st)
    (hf : (spec.verify st).feasible = true)
    {ns : Node} (hns_mem : ns ∈ spec.nodes) (hns : ns.kind = .sink) :
    nodeInHeat spec st ns = st.heaterPower + spec.coldTemperature * spec.demand := by
  have hsupply := supply_eq_demand spec st hw hf
  have h := sum_heatContribution spec st hw hf
  rw [sum_kinds spec (heatContribution spec st)] at h
  rw [sumKind_heatContribution_source, sumKind_heatContribution_heater spec st hw,
    sumKind_heatContribution_tank, sumKind_heatContribution_sink spec st hw hns_mem hns] at h
  rw [hsupply, Int.neg_mul] at h
  omega

/-- 検証器が仕様を満たすと言うなら、ヒーター出力は要求温度から導かれる下界以上。 -/
theorem feasible_heater_lower_bound (spec : Spec) (st : State)
    (hs : spec.Sane) (hw : spec.WellFormed st)
    (hf : (spec.verify st).feasible = true) :
    (spec.requiredTemperature - spec.coldTemperature) * spec.demand ≤ st.heaterPower := by
  obtain ⟨ns, hns_mem, hns_kind⟩ := hw.sink_exists
  have hbal := sink_inflow_by_balance spec st hw hf hns_mem hns_kind
  have hok : NodeOK spec st ns := feasible_node hf ns hns_mem
  have hsink : nodeInFlow spec st ns = spec.demand ∧
      (0 < nodeInFlow spec st ns →
        spec.requiredTemperature * nodeInFlow spec st ns ≤ nodeInHeat spec st ns) := by
    simpa [NodeOK, hns_kind, nodeInFlow, nodeInHeat] using hok
  have hP : 0 ≤ st.heaterPower ∧ st.heaterPower ≤ spec.heaterMax := feasible_heater hw hf
  have hsupply := supply_eq_demand spec st hw hf
  have hd : 0 ≤ spec.demand := hs.1
  by_cases hpos : 0 < spec.demand
  · have hposfin : 0 < nodeInFlow spec st ns := by rw [hsink.1]; exact hpos
    have hreq : spec.requiredTemperature * spec.demand ≤ nodeInHeat spec st ns := by
      have h := hsink.2 hposfin
      rwa [hsink.1] at h
    have henergy : nodeInHeat spec st ns
        = sumKind spec .source (nodeOutFlow spec st) * spec.coldTemperature + st.heaterPower := by
      rw [hbal, hsupply, Int.mul_comm]
      omega
    exact heater_power_lower_bound spec.coldTemperature spec.requiredTemperature
      spec.demand (sumKind spec .source (nodeOutFlow spec st)) st.heaterPower
      (nodeInHeat spec st ns) hsupply henergy hreq
  · have hd0 : spec.demand = 0 := by omega
    rw [hd0, Int.mul_zero]
    exact hP.1

end LeanTrial
