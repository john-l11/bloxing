# Bloxing

A 1v1 Roblox boxing game built on frame data, like a fighting game. Rojo project, Luau `--!strict`.

Goal: Tekken-like controls that feel good on a fightstick, and work on keyboard, controller, console and phone.

## Running it

- `aftman install`, then `rojo serve`, then open `Bloxing.rbxl` in Studio and click Connect in the Rojo plugin.
- Files in `src/` are the source of truth. `Bloxing.rbxl` is an older snapshot, so connect Rojo before pressing Play.
- `rojo build -o <somewhere temporary>.rbxl` checks that the project builds. It does not check that scripts run, so playtest too.

## Where things are

- `src/shared`: `Boxers` (characters and frame data), `Gear` (gloves and shoes), `Config` (all tuning numbers, rewards, coin packs), `Difficulty` (CPU levels), `Types`.
- `src/server`: `MatchService` and `Combat` run fights, `FighterAI` is the CPU, `DifficultyLock` holds its level, `Director` handles the queue, invites and matches, `Profiles` saves, `Purchases` handles Robux, `Lobby`, `Arena` and `Ring` build the world.
- `src/client`: `Input` (every control), `HUD`, `TrainingHUD`, `SelectScreen`, `LobbyUI` (shop, friend list, fight offers), `FighterController` (movement and camera), `FighterAnimator`, `UI` (shared helpers).

The server decides everything in a fight at 60 fps and sends snapshots 20 times a second. Clients only predict steps.

## Decisions to keep

- **Stamina:** main stamina drains when punching or being hit, and recovers over time. Grey stamina is the cap it can recover to. Being hit with no main stamina left is a knockdown. Getting up costs grey stamina and refills main stamina to the new cap.
- **CPU difficulty:** Easy, Medium (the default) and Hard are picked on the boxer select screen, only for CPU fights. How each plays is in `src/shared/Difficulty.luau`. A level never changes damage, stamina, speed or any boxer number, never reacts faster than 12 frames (0.2 seconds) and never defends perfectly. The training CPU is always Medium.
- **No switching mid fight:** `src/server/DifficultyLock.luau` holds a match's level and closes when the fight begins. The CPU, the snapshot and the coins all read the level from it. Don't check levels anywhere else.
- **Fight coins:** CPU rewards are multiplied by 0.75 on Easy, 1 on Medium and 2 on Hard. Queue and CPU fights then add a flat 10 per counter hit and 5 per punish landed, at most 3 of each, win or lose. Friendly fights pay no bonus, so trading wins with a friend stays slow (`hitBonus` in `Config.REWARDS`). Training pays nothing.
- **Training is free:** every boxer and all gear can be used there. Everywhere else they must be bought with coins.
- **Iron Guard** (1000 coins) is weak for its price on purpose. Don't buff it.
- **Quick Hands** stays at 10%. At 15%, Buzzsaw got an endless combo.
- **Two guards:** the high guard is automatic. Anyone free to act (standing or walking) blocks jab, cross and hook without pressing anything, at full walking speed and stamina recovery. The low guard is held, replaces the high one, and stops low punches. The wrong guard stops nothing, and no guard may stop everything.
- **Counter hit and punish:** a clean hit on a punch in its startup or active frames is a counter hit. In its recovery it is a punish. Steps count as neither. Both add damage and stun. A counter with a jab, cross or hook also guarantees the attacker's own jab (`Combat.resolve`), which lands as a normal hit so it can't loop. Lows and trades don't get that.
- **Low punches** (`lowJab`, `lowCross`) are pokes that wear down stamina. They can empty the bar but never cause a knockdown. They start slower, reach shorter and do much less damage than the normal punch, never cancel into or out of another one, and have negative advantage on hit and on block. Keep all of that.
- **Fight camera:** it stays the current over-the-shoulder view. No other angles.
- **Badges** work with any boxer and are picked at character select, next to gloves and shoes. They are placeholders for now and must not be selectable.
- **Purchases:** saves merge changes instead of overwriting, so a Robux receipt is paid exactly once. Keep that when touching `Profiles` or `Purchases`.

## Controls

- Change buttons in the tables at the top of `src/client/Input.luau`. The fight hints, get-up prompt and training labels read from them. D-pad walking is bound separately, in `startDpad`.
- Controller A is the low cross in a fight and the get-up button when down. Only one of the two contexts is on at a time.
- The D-pad walks, and double-tapping it dashes in a fight. The dash is the normal step move.
- Shift, C, LB and LT all hold the low guard. There is no button for the high guard.
- An `InputContext` ignores keys that were already down when it was turned on. The low guard sits in `GuardContext`, which is always on, so holding it through the bell or a get-up works. Attacks stay in `FightContext`, so a held punch key doesn't fire.
- Training shortcuts are LT + D-pad, because the plain D-pad walks. LT also raises the low guard there. Outside training, the D-pad still walks while LT is held.
- Every menu must work on a controller: use `UI.focus` after the menu is visible, `UI.trapFocus` to keep the selection inside, and `UI.backButton` for B.

## Still to do

- Test with a real controller or fightstick: menus, punches, blocking, D-pad walking and dashing, LT shortcuts, getting up. So far only keyboard stand-ins were tested, and double-tap timing (`DOUBLE_TAP`) needs a feel check.
- Tekken feel, not decided yet: remapped directions (up currently moves toward the opponent), hold back to block, and double-tap dash on the thumbstick for sticks in that mode.
- Badge ideas: each should be a signature improvement that any boxer can wear.
- Robux coin packs: the owner has to publish the game, create three developer products and turn on Studio API access. Their IDs then go in `COIN_PACKS` in `Config.luau`. A `productId` of 0 shows as "COMING SOON".
- Never tested for real: Robux purchases, saving to live data stores, and gear in a live two-player match.
- `arena-and-boxer-select` still needs a pull request into `master`.

## Testing in Studio

- Studio's tools send controller buttons as keyboard keys, which don't trigger `InputBinding`s. To test an action, add a temporary keyboard binding to it during a playtest.
- Opening Studio's Controller Emulator makes the game detect a gamepad, which is enough to check focus and button names.
- Without published data stores, coins and purchases reset every session. To test with more coins, raise `STARTING_COINS` in Studio only, never in the file.
- Put back any device simulator setting you change.

## Working with the owner

- Commit or push only when asked. The owner writes the commit messages, so ask for one and use it word for word.
- If several agents work at once, give each its own files. Two agents must not edit the same file at the same time.
