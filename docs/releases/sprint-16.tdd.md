# Sprint 16 • Early Access v0.16.0

[Live audit and design](sprint-16.plan.md) · baseline [Early Access v0.15.1](https://github.com/mani-moh/riftbound-omni-extraction/releases/tag/v0.15.1), `4b98ba1` · Godot 4.5 GL Compatibility · isolated profiles.

## RED to GREEN

The fresh-profile audit reproduced 8/8 registry NPCs as active despite there being no durable assignment state. It observed a 238-cr neutral mystery crate versus a 280-cr base and immediate Kora/Mirel/Sora extraction yields. The initial integrated RED run passed 30,610/30,615 and failed the missing crew-state/API contracts.

The implementation adds:

- `CrewEngine` with five stable, data-driven Duty Order definitions and optional `crew_duties` in schema-v2 profile data; current NPC IDs, founding charter passives and estate ownership remain intact;
- roster, preview, commission, replace and clear APIs. Quotes include expected state, commissioning charges existing stash/credits atomically, and failed writes restore all affected values. Unknown future duty IDs remain stored but inactive and duplicate-NPC assignments normalize deterministically;
- service-bound modifiers: Kora and Mirel apply 5% queue speed only to their home station; Vex composes with the existing Armory repair discount to a 15% cap; Tark changes the actual Garage field-repair Iron bill from two to one; Orin exposes existing trophy math without changing it;
- departure-manifest snapshots of crew duties and a debrief crew snapshot. Existing Kora/Mirel/Sora yields remain one successful-extraction receipt and are unchanged on KIA/abandon;
- Crew & Endgame Hub surfaces showing all eight residents, charter state, optional duties, exact bills, clear/no-refund action, global trophy record and next home goal for estate milestones, duties, trophies or existing contracts;
- estate-tier forecast and active room report in the same panel; no estate bill or unlock changed;
- focused crew checks and responsive assertions for all eight NPCs, Kora commissioning controls, trophy record, legacy save, import/future IDs, modifiers, rollback, settlement outcomes and retry behavior.

The final integrated run passed **30,641/30,641** mechanics checks, including F9 Home/Raid 38/38 and manufacturing 105/105. The mobile suite passed **117/117**.

## Performance and platform checks

| Check | Result |
|---|---|
| Mechanics | 30,641/30,641; F9 Home/Raid 38/38; manufacturing 105/105 |
| Mobile and responsive UI | 117/117 |
| Headless performance | Home / raid P95 8.423 / 12.658 ms; within 5% of v0.15.1's 8.424 / 12.798 ms |
| Rendered llvmpipe | Home / raid P95 107.505 / 114.240 ms; mobile visuals 52.246 / 54.116 ms |
| Release checks | Parser and `git diff --check` passed; target Early Access v0.16.0 |

Mesa llvmpipe timing is a software-renderer smoke test, not physical phone or desktop performance. The existing ObjectDB shutdown and V-Sync warnings remain environment limits. Real Android station interaction, hardware-controller use, long-session duty economy and future expanded NPC rosters require hands-on or later-release testing.

## Compatibility and roadmap boundary

No current NPC founding passive, station ID, estate tier, room requirement, trophy modifier, gear ID or extraction reward changed. Old schema-v2 saves receive an empty optional duty map and keep the founding charter. Duties are frozen into the existing departure manifest, so home assignments cannot be changed through field commands or leak between profile hydration states. No subagents were used. Sprint 17 remains Onboarding, Tutorials & Accessibility; new NPCs, relationships and large crew expansions remain post-release scope.

Implementation deviation: Tark's proposed 5% garage discount was adapted to the existing two-Iron field repair action and is implemented as a one-Iron bill when the duty is staffed. This was necessary to bind the order to an existing quote and is disclosed so the first public duty's 50% reduction for that single repair action can be reviewed for balance.
