# Raid, attunement, profession, gearing and gold guides (2.2.0)

SoupEngine's prompt `reports/openxp-prompts/guide-types.md` (written against
2.1.4, 386ac62) asked OpenXP to show and finish five new kinds of guides. This
note says what was built, where, and what differs from the prompt.

## Goals and conditions

`Engine/Goals.lua` defines `boss`, `skill`, `learn`, `rep`, `gear` and
`confirm`, all keeping the `state(goal, marks)` shape. The game is read in
`Engine/Progress.lua` (new, loaded before Goals.lua):

| Goal | Done when | Read from |
|---|---|---|
| `boss` | the kill is saved for this lockout, or the game's saved lockout says so | `ENCOUNTER_END` with success 1 (a wipe doesn't count); `COMBAT_LOG_EVENT_UNFILTERED` `UNIT_DIED` for `npc`; `GetSavedInstanceEncounterInfo` (names) on `UPDATE_INSTANCE_INFO`; `C_RaidLocks.IsEncounterComplete(guide.instance, encounter)` |
| `skill` | rank >= `level` | `GetSkillLineInfo` 4th value; names mapped to the client's language; a collapsed heading uses the rank last seen (list or `CHAT_MSG_SKILL`) |
| `learn` | the spell is known; with `cap` and `skill` (a profession rank), also once the skill's maximum is at least `cap` | `IsSpellKnown`, `IsPlayerSpell`, recipes from `NEW_RECIPE_LEARNED`, `LEARNED_SPELL_IN_TAB` and the profession window (`TRADE_SKILL_SHOW`, `CRAFT_SHOW`), a profession's skill showing up |
| `rep` | standing >= `standing` | `GetFactionInfoByID` (else `C_Reputation.GetFactionDataByID`), by id |
| `gear` | any item owned | `GetItemCount(id, true)`, `IsEquippedItem`, the bank as seen at the last visit |
| `confirm` | the player ticked it | a click on the card line; kept per character |

The skill's maximum is GetSkillLineInfo's 7th value, kept like the rank
(`OXP.char.skillMax`): client-language names, a collapsed heading uses the last
one seen, an unlearned skill forgets it. It is read again on
SKILL_LINES_CHANGED for every skill the loaded guide's `skill` goals, `skill`
conditions and `learn` goals with `cap` name.

Kills are saved as `OXP.char.bossKills[encounter]`, `OXP.char.bossNpcKills[npc]`
and `OXP.char.bossNameKills[name]`, each holding the `time()` the lockout ends
(from `GetSavedInstanceInfo`; 3 days when the game doesn't say), and are
forgotten after that. `true` is also read as "killed".

Step conditions: `{"skill", name = ..., n = ...}` now needs rank >= `n` (>= 1
without `n`, as before), and `{"rep", faction = ..., n = ...}` is new.

Every game function is looked up when it's called; a missing one reads as
"not known yet". `/oxp apicheck` in game lists the functions and events these
goals use that the client lacks.

## Guides

- `Engine/Registry.lua`: `type` must be one of the five. A profession guide's
  name numbers go to `minSkill`/`maxSkill` (no `minLevel`). Data problems for a
  boss goal with neither `encounter` nor `npc`, a gear goal with no items or an
  unknown slot.
- `Engine/Runner.lua`: `loop = true` goes back to step 1 after the last step,
  clearing that round's `reach` and `confirm` marks (and skipped steps); never
  finishes, never loads another guide. If every step is done straight after
  going back it stays on step 1. `Engine.Confirm(pos, goal, untick)`,
  `Engine.Rounds()`.
- `Engine/SmartStart.lua` only picks leveling guides, as before; the "you're
  above this section's level" hint is skipped for these guides.

## UI

- Pick a guide: tabs Raids, Attunements, Professions, Gearing, Gold (the group
  names SoupEngine writes). The tab strip shrinks its padding and font, then
  cuts the labels, so any number of tabs fits. Gearing guides are grouped by
  `spec`. A guide's page shows "Skill 1-300", raid size and release, the
  gearing order ("Our estimate" for `scores`), "Checked on ...", unconfirmed
  lines, income and sources.
- Card: unconfirmed lines in a quieter colour, "(unconfirmed)" once, tooltip
  "Not confirmed on Forever yet."; `confirm` lines get a tick box; `gear` lines
  show the items as icons, best first, the owned one bordered; a gold guide's
  current step shows its income ("about 12g an hour (vendor value only)", and
  the auction house line, never a price); the header says "Skill 1-50" and
  the loop round.
- Settings > Credits lists every source in `OXP.guideCredits` with its licence,
  use and credit, and its address in a box to copy from.

## Credits files

`Guides/GuideCredits.lua` (loaded by the .toc before `Guides.xml`) and
`CREDITS-GUIDES.md` (next to `NOTICE.md`, which mentions it) are placeholders
for SoupEngine to overwrite. A pack that brings its own `GuideCredits.lua` can
also list it in `Guides.xml` before its guides: every such file adds to the
table. Entries may use named fields or the order name, url, licence, use,
credit.

## Tests

- `tests/guide_types_test.lua`: every goal kind (not done, done, after a
  /reload), boss wipe / encounter kill / NPC kill / new lockout / saved
  lockout, a German client and a collapsed heading, the skill condition with
  and without `n`, the rep condition, a two-step crafting guide through a
  /reload, loops, "1-300 Tailoring" not being levels, smart start, the picker
  and credits.
- `tests/playthrough_test.lua` plays every guide of the five groups for every
  race and class that can see it. Until SoupEngine's packs are in `Guides.xml`
  the sample guides in `tests/data/guide_types_samples.lua` stand in.
- `tests/lib/fakewow.lua`: skills, spells, factions, saved lockouts, the bank,
  worn items, `game:SetSkill(name, rank)`, `game:UnitDied(npc)`.

## Different from the prompt

- An NPC boss's death is read from the combat log (`COMBAT_LOG_EVENT_UNFILTERED`,
  subevent `UNIT_DIED`), the way the game sends it, not from an event named
  `UNIT_DIED` (the client has none). SoupEngine's `play.lua` fires
  `UNIT_DIED` directly: use `OXP.Progress.NpcDied(npc)` instead, or fakewow's
  `game:UnitDied(npc)`. NPC deaths only count while the loaded guide has a boss
  goal with that npc id.
- A `confirm` tick set straight in `marks[goal]` works for the session;
  `Engine.Confirm` also keeps it through a /reload.
- The `skill` condition without `n` now maps English names to the client's
  language, so on non-English clients it finds the skill (2.1.4 never did).
