# Sprint 11 • Economy, traders, barter and insurance

## Recommendation

Give players an exact choice between spending credits, trading materials, making gear and saving for insurance. A displayed offer binds the goods, destination, payment and stock. Only a verified local write completes a Citadel exchange. Preserve the existing science-fiction Hub, keyboard/controller focus, touch input, GL Compatibility, Godot 4.5, schema v2, protected starters, Soulbound, packed stock and the departure checkpoint. Standing approval covers this proposal.

Baseline: public `4ef7d6d75a38`, 29,681 mechanics assertions, 105/105 bills, F9 38/38 in both worlds and 58 mobile assertions. The release verified Android 15 install/update. No physical input or phone frame-rate inference follows from these checks.

## Audit and journey

On a fresh save, walk to Nyx or press K, choose Market & Contracts, compare Titanium with a Cobalt order, return to Armory for ammunition, and check the premium in Deploy. A second route starts at Inventory with a recovered gun, its rounds and optic. The live probe instantiated Main in a temporary profile, emitted actual button signals and forced local write failures. Test items were injected for mixed stacks and coverage; these were synthetic interactions. Other observations below come from code inspection.

| Observed | Evidence | Consequence | Decision | Check |
|---|---|---|---|---|
| A 140 cr sale paid 520 after a Gold Bullion Bar arrived | Reproduced, Market closure → sell_all_contraband | Unreviewed stock disappears | Compare sorted lines including FiR, price and recipient before commit | Change quantity, substitute an equal-value stack, change faction |
| Two drives, one FiR, show 189 each and 329 total; header formatting throws | Reproduced total and format error; inspected `hub_command_modal.gd` | Misleading proceeds | Show ordinary and FiR counts and actual totals; label intel inclusion | Open real Market in tests, include mixed stock |
| Failed writes showed 390 after Titanium, 979 after sale, +46 rep after donation, 470 after tool upgrade and 472 after one random crate; reload returned 650 | Reproduced from 650; Hub ignores save result | Vanishing gear, rep or spending power | Single save owner, restore affected dictionaries and balances before feedback | Force failure, retry, reload; check stock and tags |
| Insurance failed safely; ammo restored the balance but hydration changed equipment data | Reproduced, `GameState`, `EquipmentKit` | Rebuilding the whole profile can change unrelated state | Keep insurance rollback, bind exact copy list and paid refund. Use narrow rollback for commodity exchanges | Compare original IDs, active policy, magazine and balance |
| Daily bundle bought twice from one stale button: 650 → 130, 8 Titanium | Reproduced | Scarcity promise is absent | One bundle per ID per UTC day. Persist only last day and sold IDs, refuse backward refresh | Reload, rollover, rollback of clock, failed save |
| Companion and skill purchases and five direct Hub upgrades ignore failure; the loom already owns pack upgrades | Inspected Hub callbacks and workshop | Old callbacks can skip tiers or charge twice | Revalidate current tier/ownership; use existing loom path; rollback on failure | Repeat obsolete callback and failed purchase |
| Weapon sale clears copy after unloading with no projection; offer confirmation binds only UID | Inspected inventory, kit, workshop service | Overflow, changed sale price or lost attachments | Project stock after removing gun, returning ammo and fittings; verify condition, price and contents before consuming | Full stash, protected/insured and worn copies |
| One cast paid twice and yielded two fillets | Reproduced at home | Unbounded instant cash; full stash and failed saves can also lie | One payout per timed cast, real grid capacity, hold exact result for retry; keep active loot on raid ledger | Repeated reel, blocked output, save failure, closed and stale contexts |

### Supply chain and prices

Live counts: 24 weapons (two starters; 22 listed for purchase), 10 attachments, 31 abilities, six companion entries, 105 workshop bills, five factions and ten contracts. Registry defines four general daily offers; the Hub adds two rank unlocks. Six contraband and four intel definitions feed the exchange; Vault Keycard normally becomes a gadget. No automatic payout for goods at extraction. Recovered guns retain individual wear. Storage includes typed supplies, spare armor, stored guns and loose fittings. Use the existing grid simulation after paying ingredients, never stash key count.

| Model | Loaded retail | Fabrication fee plus components, unloaded | Current full-condition sale | Proposed maximum |
|---|---:|---:|---:|---:|
| Thermal Breacher |620|200|248|160|
| Glacier DMR |920|350|368|280|
| Null Vector Rail |1650|600|660|480|
| Aether Arc Cannon |2800|900|1120|720|

The positive cash spread consumes real materials. It is not evidence of a self-sustaining material loop. Cap the 40% buyback basis at 80% of fabrication fees for those models; apply the existing 20–100% condition multiplier. Same basis for every origin and both preview surfaces. Dismantling yields parts instead of cash. Fittings and rounds return once. Existing tempering, component recipes, permanent upgrades and specialist repair remain late-game spending options.

Worked example: start with 650 cr, 10 Iron, 8 Copper, 4 Sulfur, 8 Coal. Refine four Iron into two bars and two Copper into one ingot (20 base seconds, one 35-second Coal Coke at 1.25× leaves 15 fuel seconds). Spend the bars, ingot, two Sulfur and 200 cr for an unloaded Breacher. Remaining: 450 cr, 6 Iron, 6 Copper, 2 Sulfur, 7 Coal. Armory Shells ×16 costs 50, or fabricate with 2 Iron + 1 Sulfur. With the purchase, equip and insure at 150; 250 cr left. A clean extraction ends coverage, a covered loss returns the same copy with wear, and cancellation before departure restores exactly 150. Buying loaded from the start leaves 30 and makes insurance unaffordable. Fresh starters require no premium; the 275 rig reference value stays uninsured.

### Local design and tuning defaults

Use the replacement-cost decision from Tarkov, the supply specialties of STALKER and Warframe’s visible ingredient trade-offs. Keep short-session access: Armory sells permanent stock, Nyx buys valuables and sells a random crate, industrial requisitions supply rare inputs, medical and ordnance barter provide recovery. Trade-off: constrain discounted bulk goods while leaving ammunition, crafting, free starter deployment and repeat expeditions available. No player trading, online time authority or real-money systems.

* Titanium ×4 / 260, Cobalt ×4 / 210, Mithril ×2 / 340, Aether Shard ×2 / 420. Friendly adds three medkits / 195; Honored adds one core / 480. Highest rank reduces these and crates by 5% per rank. Crate: 280 × 0.85 × rank factor, rounded once (238 fresh; 190 at Exalted); maximum cashback 120. Keep five existing outcomes and preflight all possible deliveries to avoid revealing or rerolling a blocked prize.
* Repeatable barter: 2 Wood + 1 Stone → one Field Medkit; 1 Copper + 1 Coal → 30 Kinetic rounds. No credits or FiR granted. Inputs compete with tool upgrades, smelting and construction. Both outputs are outside the exchange. No auto-consumption of rig or secure case.
* Keep premium = max(40, round(max(150, round(12% of eligible replacement value)) × (1 − discount))). Vanguard and best rank discount up to 35%. Exclude starters, Soulbound, supplies and loose goods. Show replacement basis and exact premium separately. Keep +35% FiR on eligible units only. A 140 drive plus one FiR drive gives 140 + 189 = 329 or 46 rep at baseline. Donation is irreversible after the local write.
* K → Market: balance and discounts → proceeds/rep + recipient → daily stock and reset → barter cost and usable output → contracts. Show sold or missing-cost reasons inline, preserve focus and use text plus existing feedback sounds. Keep detailed mission progression for 11.5.

| Context | Legal operations and destination | Owner / failure |
|---|---|---|
| Home | Purchase, barter and sell stash goods; change abilities, upgrade and cover exact kit; fish into stash | GameState and market service re-quote; no success until saved |
| Departing / active | Freeze cover; no home exchange. Field catches enter actual pouch and rig/backpack with world counts | Session checkpoint excludes field gains; failed fit pays nothing |
| Interrupted / settling | No trading or catch settlement | Existing verified departure snapshot or frozen retry payload |
| Debrief | Only committed haul’s unsold contraband, once | Preserve extraction on failed optional sale; no home donation |
| Reload | Existing stock, policy and optional daily record | Missing daily data starts available; old IDs cannot unlock new offers |

## Delivery order and acceptance

1. Reproduce the 140→520 stale sale and failed writes through actual Hub callbacks, including insurance control. Add a complete purchase → reload → sold out path. Commit failing regressions.
2. Share checked quotes across Hub, inventory and debrief. Restore exact state on failure and require stock, price, recipient and coverage to match. Verify all four craft/sale comparisons and returned parts.
3. Move offers to keyed data with rank eligibility, day and bounded stock state. Exercise old saves, rollover, full grids and zero-credit barter. Bind the real interface and check buttons in portrait and landscape.
4. Close instant fishing cash and upgrade/recruitment replay paths. Track one catch until a successful commit. Keep evidence for blocked, repeated and failed interactions.
5. Require isolated mechanics, F9, all bills, responsive UI, script and rendered performance, clean diff and verified public assets before 11.5. Physical Android, cloud interruption, controller hardware, manipulated clocks and long-term balance require separate validation.

Example after the change: a player spends the last available Copper and Coal on 30 rounds, deploys for free, extracts a drive, sees the exact FiR premium and chooses credits to insure a replacement for the next expedition.
