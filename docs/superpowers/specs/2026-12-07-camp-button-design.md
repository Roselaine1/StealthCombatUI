# Camp button — short design

## Why
In WoW: Forever's Camping system each player can place one camp item (Camp Tent, Camp Chair,
First Aid Kit...) at a campfire, once an hour. Rose wants a button that shows up only when it's
worth using: she's at a fire that still has room, and she has something to put down.

## What it does
- A round button appears when all of these are true:
  - the **Campfire Nearby** aura (1283391) is on you
  - you're out of combat
  - you carry at least one camp item
  - your one-hour camp item cooldown is over
  - the game hasn't told you this fire is full
- Clicking it opens a **ring** of the camp items in your bags, around the button. Each kind
  appears once, highest tier first. Clicking one places it, and the ring closes.
- **Full camp:** when the game's own error says the camp is full, the button hides for that
  fire. It comes back after you've left the fire's range (the aura goes away) and you reach
  a fire again. Only errors that arrive just after you clicked a camp item, with "full" in
  them, count.
- After you place something, the cooldown starts and the button hides by itself.

## Approaches considered
1. **Simple (picked):** use the game's "camp is full" error, the aura, and the cooldown. It
   is reliable, but at a full camp the first click is how you find out.
2. Also count items from the Camp Benefits tooltip and the fire's tier. Dropped: that list
   only appears after sitting a minute, usually after you've already placed yours, so it
   adds little for the cost.
3. Share camp state with other addon users (as Firekeeper does). Dropped: it only works when
   others run it.

## Constraints
- There's no camping API. The game reports `Campfire Nearby` by aura only, and not through
  `UNIT_AURA` at login if you're already in range, so it's also checked at login and on
  reload.
- Using an item is protected. The ring is made of secure macro buttons (`/use <item name>`;
  `item:<id>` doesn't work in Forever), set up only out of combat, and doing nothing in combat.
- Clicks: "AnyUp" and "AnyDown", like the addon's other secure buttons (Lure, Lockpick, the class tools), which work in game. Another addon noted both edges can fire twice in Forever. That's harmless here, because putting one down or a full error both hide the button.

## The builder's calls
- Camp items are found by name, from the 36 known objects plus the Cozy Sleeping Bag. Their
  icons come from the item, and campfire kits are left out (you're already at a fire).
- Position: default above the action bars. Shift-drag moves it and Ctrl-scroll sizes it, like
  the other panels. It's its own module, "Camp", in the Leatrix-style menu.
- The exact error text isn't known yet. Match "full" in a `UI_ERROR_MESSAGE` that arrives within
  2 seconds of a ring click. Tighten it if Rose gives the exact wording.
