---
name: gameplay-polish-plan
description: Plan a game systems overhaul or a sequence of polish sprints. Audit real player journeys, connect mechanics, draw original lessons from reference games, and turn design proposals into testable decisions before implementation.
---

# Plan a gameplay polish sprint

Use this when a player or developer wants to make an existing game coherent. Scale the depth to the request. If asked to pause for review, deliver the proposal and stop before editing the game. After approval, carry the accepted decisions into implementation and verification without reopening settled questions.

## Default depth for Riftbound sprint proposals

For this project, “use the skill,” a new sprint request, or a request to plan/audit a subsystem means a **full evidence-backed proposal by default**, at the depth of the Sprint 7 planning/audit work. Do not reduce it to a short recommendation and a few bullet points unless the user explicitly asks for a brief version.

Before requesting approval, inspect the live project and produce a decision-ready packet containing:

1. The player promise and a concrete before/after journey.
2. Authoritative project/platform constraints, protected behavior/data, and the verified current test baseline.
3. A source-by-source audit of the actual journey, with findings labeled as reproduced, code-inspected, assumed, or proposed. Follow data and actions through definitions, UI/input, validation, costs, inventory/state ownership, runtime use, interruption, loss/settlement, and save/reload as applicable.
4. An evidence table with **observed behavior, source/reproduction, player consequence, proposed rule, and verification**. Count live content and trace its reachable sources/uses when economy or progression is in scope.
5. Worked stock/cost/state accounting when resources are involved, plus boundary and abuse cases.
6. A context matrix for home, field, interrupted, and settling (or the actual relevant contexts), defining legal actions, costs, destination, owner, and failure behavior.
7. An original local adaptation of relevant design principles, including one explicit trade-off.
8. A thin end-to-end journey, dependency-ordered implementation stages, measurable acceptance criteria, and platform-specific verification limits.
9. Clear scope, deferred work, consequential defaults, and a short example of the proposed player experience.

Use Sprint 7’s proposal/audit as a depth benchmark: inspect coupled construction/power/estate paths, surface reproduced defects and exact transaction boundaries, and state how each guarantee is tested. Sprint 6’s bill and reachability accounting is the benchmark for economy-facing work. Never imply source inspection is playtesting, and never claim a test result that was not run. Present the packet and wait for approval before implementation when the sprint is a new overhaul.

## 1. Establish the player promise

Write one sentence describing the new decision the player should be able to make. Give a concrete before-and-after example. Record the authoritative project, platform constraints, art direction, save compatibility, protected items and previous test baseline. Identify what must remain fun and fast even on a fresh save.

## 2. Follow one item all the way through

Read the definitions, then trace the actual entry points: physical interaction, shortcut, UI state, validation, payment, inventory, use, loss, save and reload. Compare the displayed numbers with what gameplay consumes. Follow an item in reverse, too: what else uses it? Which sources can a player actually reach? Check for orphan outputs, circular unlocks, duplicated logic, cheaper bypasses, global state masquerading as per-instance state and actions the UI advertises but cannot perform.

Keep an evidence table: **observed behavior · source or reproduction · consequence for the player · proposed rule · verification**. Label assumptions and proposed numbers. Distinguish code inspection from playtesting. Count content from the live definitions, then check whether players can reach it.

## 3. Borrow a principle, give it a local job

For each relevant reference, name the decision it makes interesting, the feedback that teaches it, and the friction that makes sense in its original setting. Adapt only the parts that suit this game's session length, inputs, economy and tone. Preserve the project's identity. Explain one trade-off. Example: track missing parts on loot, retaining the tension of extracting them safely. Leave long offline timers out of a short-session game.

## 4. Design the rules before the screens

- Make a compact table of contexts (home, field, interrupted, settling) against legal actions, costs, destinations and failure behavior. Define the owner of each state change and a single calculation shared by preview and execution.
- Give each facility or subsystem one clear job. Draw the dependency chain. Each intermediate item needs a use, each required input a reachable source, each upgrade a way to afford it at the previous tier.
- Use real starting inventory and one worked bill of materials. Account for shared inputs once, batch yields, already queued items, scarce fuel, protected stock, time, capacity after consumption, and rival uses such as selling. Try to profit by repeating a buy/craft/salvage cycle.
- Protect the basics. Place deeper choices in specialization and preparation. State the smallest content additions needed and list deferred expansions separately.
- Sketch the common interaction, then the exceptions. Show the exact reason for a blocked action and the next useful step. Include physical feedback, sound, accessible cues, small screens, and ways to reduce repeated clicks.

## 5. Sequence by dependency and prove it

If a roadmap is requested, order sprints by what later work needs. For each give the player outcome, dependency and a playable exit criterion. Go deep on the immediate sprint. Start with one thin journey that crosses the riskiest boundaries; expand to sibling systems after it works.

Example: pin a salvage drone → gather the missing ore → extract → refine → assemble → pack → deploy. Repeat with a lost raid, a full bag, two machines, a stale selection, a failed save and a legacy queue. Check exact quantities, ownership and effects at every boundary, including after reload. Pair deterministic regression tests with real input and rendered inspection. State which platforms still need hands-on validation.

## 6. Write for a decision

Lead with the recommendation. Follow with concrete findings, the playable loop, a compact diagram or UI sketch when useful, specialist behavior, implementation stages and measurable acceptance checks. End with consequential defaults the user can change and one short example of a session after the overhaul. Never imply a design is already shipped. Once implemented, report actual evidence, deviations, remaining risks and the location of the playable build.
