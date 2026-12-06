# Power Action Slot

**Added:** 2026-12-06
**Summary:** A third per-round action slot, next to the two hands, filled by powers granted by blessings (including saint tiers) and by rare+ items' PowerRiders.

## Notes
A round is: mainhand + offhand + one power + consumables. Powers are `PowerData` (`extends ActionData`): flat authored `power` like spells, no mana, gated by one-per-round plus their own `cooldown`. Sources are `BlessingData.powers` and `PowerRider` (riders stay off commons, so THE LAW holds). Implemented as a third `Player.ActionSlot` (renamed from `Hand`), so registries, cooldowns, targeting and the GUI rows all generalize.

Open questions:
- Should a saint's power carry across tiers (same power on every tier) or upgrade per tier? At the moment only Ambush tier 1 grants Ambush Strike, so ascending to tier 2 removes it.
- Should some powers be stat-scaled, or have charges per combat? We chose flat + cooldown only for v1.
- Icons and a distinct visual treatment for the Power row.

## Shipped
- 2026-12-06: `ActionSlot` rename, `PowerData`, `PowerRider`, `BlessingData.powers`, `ItemInstance.granted_powers()`, Power row in the GUI, `player_power_used` lifecycle signal, content-editor schema/wizard/guide support. Sample content: `ambush_strike` (Ambush tier 1), `radiant_burst` via the EPIC `radiant` rider. In-game playtest passed the same day. See [[design.md]] — Power is a third action slot, [[daily/2026-12-06]].

## Remaining
- Decide saint tier 2/3 powers; author more powers and power-granting blessings/riders.
- Power icons.
