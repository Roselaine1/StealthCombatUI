# Camp Button Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A button that appears at a campfire with room, opening a ring of the camp items in your bags.

**Architecture:** A new module `Camp` (`StealthCombatUI/Camp.lua`), loaded after `Lure.lua`. It is
built on the `Campfire Nearby` aura, bag scans, item cooldowns, `UI_ERROR_MESSAGE` and
`UNIT_SPELLCAST_SUCCEEDED`. The ring is made of secure macro buttons (`/use <name>`), changed
only out of combat.

**Tech Stack:** WoW: Forever Lua (interface 16001). Tests run through `tests/run.py` (lupa +
`tests/mocks.lua`).

**Spec:** `docs/superpowers/specs/2026-12-07-camp-button-design.md`

## Global Constraints

- The aura is `Campfire Nearby`, spell ID **1283391**. There's no camping API.
- Use items by **name**: `/use <name>`.
- Secure buttons: `RegisterForClicks("AnyUp", "AnyDown")`, as in Lure, Lockpick and ClassKit.
  Add `RegisterAttributeDriver(b, "type", "[combat] none; macro")`. Never Show, Hide or
  SetAttribute in combat.
- A full error counts if `UI_ERROR_MESSAGE` contains "full" and either "camp" or comes
  within **3 s** of a ring click.
- Leaving a fire: the per-fire state resets when the aura returns after at least **10 s**
  away.
- Camp items are known by name and need an item ID of at least **200000**.
- Keep files LF.
- Commits end with the two attribution lines.
- Fetch and rebase before pushing.

## Review Focus

- Reloading while already at a fire, where no `UNIT_AURA` fires: it must check on
  `PLAYER_ENTERING_WORLD`. (Task 1 test)
- A fight starting while the ring is open: it hides on `PLAYER_REGEN_DISABLED` and updates
  nothing in combat. (Task 2 test)
- An aura blip of under 10 s must not clear "full". (Task 3 test)
- A "full" error for something unrelated, like full bags, far from a ring click and without
  "camp", must be ignored. (Task 3 test)
- Two tiers of one profession in the bags: the ring shows both, highest first.
  (Task 2 test)

---

### Task 1: Module, detection and button visibility

**Files:**
- Create: `StealthCombatUI/Camp.lua`
- Modify:
  - `Core.lua`: defaults `camp = { enabled = true, point = nil }`; MODULE_INFO
    `{ key = "Camp", cat = "social", label = "Camp button", setting = "camp.enabled" }`;
    SEGMENT_LABELS `camp = "Camp button"`; add `camp` to SEGMENT_ORDER.
  - `Options.lua`: the `camp.enabled` entry, PATH_MODULE `camp = "Camp"`, SEGMENT_MODULE
    `camp = "Camp"`.
  - Both TOCs: `Camp.lua` after `Lure.lua`.
- Test: `tests/tests.lua`, block "-- the camp button"

**Interfaces:**
- Produces:
  - `ns.CampItems() -> { {name, itemID, count, icon, ready}... }`, in CAMP_ITEMS order
  - `ns.CampNear() -> bool`
  - `ns.CampUpdate()`
  - frames `SCUI_CampButton` and `SCUI_CampRing`

- [ ] **Step 1: Write the failing tests:**
  - not near a fire: `SCUI_CampButton` is hidden
  - near, carrying a Camp Tent off cooldown: shown
  - near with no camp item: hidden
  - near, item on a 3600 s cooldown: hidden
  - `PLAYER_ENTERING_WORLD` while near, with no `UNIT_AURA`: shown
- [ ] **Step 2:** Run `python3 tests/run.py StealthCombatUI`. Expected: FAIL.
- [ ] **Step 3:** Implement CAMP_ITEMS (35 names in profession order, tier 3 first, plus Cozy
  Sleeping Bag). Then implement:
  - aura check: `C_UnitAuras.GetPlayerAuraBySpellID`, falling back to scanning by index
  - bag scan of bags 0–5, by link name with id ≥ 200000
  - readiness: `C_Container.GetItemCooldown`, where `remaining <= 1.5` counts as ready
  - the round button, with `ns.Scalable(holder, "camp", save)`, Shift-drag and the saved point
- [ ] **Step 4:** Run the tests. Expected: PASS for ROGUE, WARRIOR and MAGE, and the
  modules smoke test.
- [ ] **Step 5:** Commit.

### Task 2: The ring

**Files:** `StealthCombatUI/Camp.lua`, `tests/tests.lua`

**Interfaces:** Consumes `ns.CampItems()`. Produces `ns.CampOpenRing()` and `ns.CampCloseRing()`.

- [ ] **Step 1: Failing tests:**
  - a click on the button shows `SCUI_CampRing`
  - ring button 1's `macrotext == "/use Sewing Machine"` and button 2's is
    `"/use Camp Tent"` when both are carried
  - a click on a ring item closes the ring
  - `PLAYER_REGEN_DISABLED` hides the ring and the button
  - the attribute driver is set to `"[combat] none; macro"`
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement up to 12 secure buttons on a circle, radius `size + 22`, starting at
  the top and going clockwise. Each gets an icon, a count, a tooltip and a PostClick that
  records `clickAt` and closes the ring. A `GLOBAL_MOUSE_DOWN` outside closes the ring.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit.

### Task 3: Per-fire state, errors and the status command

**Files:** `StealthCombatUI/Camp.lua`, `tests/tests.lua`, `README.md`, the spec (note the
AnyUp+AnyDown change)

- [ ] **Step 1: Failing tests:**
  - after a ring click, `UI_ERROR_MESSAGE` "That camp is full." hides the button
  - away for 5 s and back: still hidden
  - away for 15 s and back: shown
  - "Inventory is full." with no recent click: no effect
  - after a ring click, `UNIT_SPELLCAST_SUCCEEDED` for the player hides it for this fire
  - a right-click on the button hides it for this fire
  - `/stealthui camp` prints near, items and state
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement fullHere, placedHere, dismissedHere and lostAt, the
  error/spellcast handlers and the command (status, `reset` for the position).
- [ ] **Step 4:** Run all suites. Expected: PASS.
- [ ] **Step 5:** README bullet, commit, fetch, rebase, push.
