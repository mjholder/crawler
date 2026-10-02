# Attack Lineage — External Chain Structure

**Added:** 2026-10-01
**Summary:** Replace `AttackData.lineage_id` (string) + `next_tier` (one-way reference) with an external resource that holds the ordered tier chain.

## Notes

Current shape (shipped 2026-08-08, see [[design.md]] — Attack training is a third mutation axis,
[[daily/2026-08-08]]): each `AttackData` tier carries its own `lineage_id: StringName` and a
`next_tier: Resource` pointer to the next tier, forming a one-way linked list spread across
individual attack resources. Works, but the chain's shape is implicit — scattered across however
many `.tres` files happen to point at each other — rather than something you can look at in one
place.

Proposed direction: an external data structure (a new resource, conceptually like
`PatronSaintData` wrapping its three `BlessingData` tiers) that holds the ordered list of attack
tiers for one lineage directly, rather than each tier knowing about the next.

Open questions to resolve in the follow-up session:
- Does `WeaponData.attacks` keep referencing the tier-0 `AttackData` unchanged (no existing weapon
  resource needs edits, a registry maps tier-0 → its lineage), or does it reference the new lineage
  resource directly instead?
- Does per-tier `rarity` stay an explicit field, or get dropped in favor of the tier's position in
  the lineage's array?
- Where does the `lineage_id` (needed for `ItemInstance.attack_ranks` save-file keys) live — on the
  lineage resource once, or still duplicated on each tier?
- This was alternative (c) in the original decision and was rejected then specifically because "a
  weapon must reference the path object rather than the attack" — worth re-examining why that
  trade-off looks better now.

This only affects the training-chain plumbing, not the training mechanic itself (one-step-ahead
cap, promotion-on-full-training, rider draw) — see [[ideas/weapon-anatomy-power-and-scaling]] for
the broader power/scaling axis this sits beside.

## Resolution (2026-10-01)

- **Weapons reference the chain directly.** All three weapon moveset arrays are
  `Array[AttackChain]`; untrainable attacks get a common-only chain. No registry.
- **Per-tier `rarity` is dropped** — but not in favour of array position: the chain has one named
  slot per rarity (`common` … `legendary`), so a tier's rarity is its slot and gaps are explicit.
- **No `lineage_id` anywhere.** Save keys use the chain's `resource_path`
  (`ItemInstance.attack_tiers`), matching tags/riders.
- **Why (c) looks better now:** the "every `attacks` array must be rewritten" cost was a one-time
  migration of 10 weapons, while the linked list's costs (forward-only walk, scattered shape,
  clunky editor authoring) were ongoing.

See [[design.md]] — Attack chains are an external per-rarity resource.

## Shipped

- `AttackChain` resource (`scripts/attack_chain.gd`) with bidirectional walk helpers.
- `AttackData` stripped of `rarity` / `lineage_id` / `next_tier`; weapon arrays retyped.
- `ItemInstance.attack_tiers` + chain-based training API; `Player`, `game.gd` Trainer handler and
  `TrainerPanel` migrated.
- 17 chains in `resources/attacks/chains/` (slash/cleave/flail/brace with Uncommon tiers); 10
  weapons repointed.
- Content editor: schema exporter allowlist, annotations, `AttackChainBuilder` panel, sidebar entry,
  docs. `create-weapon` skill updated.

## Remaining

- Nothing for the restructure itself. Authoring Rare+ tiers is tracked in the daily "Next session".
