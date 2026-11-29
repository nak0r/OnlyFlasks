# OnlyFlasks

A World of Warcraft **3.3.5a (WotLK)** addon for raid leaders that speeds up handing out raid flasks via trade and keeps a record of who received what.

**Raiders trade the leader a trinket (placed in the "will not be traded" slot) to signal which flask they want.**

## Features

- **Trade panel** that docks beside the trade window and shows:
  - the raider's name in class color
  - their group (Tanks, Melee, Range/Heal), with a click-to-cycle button
  - flasks received so far (e.g. `1/2`)
  - the trinket in the "will not be traded" slot, with icon, tooltip, and the flask it suggests
  - one button per flask showing the exact item link and how many you carry; the suggested flask keeps its normal color and the others are grayed out
- **One-click loading**: clicking a flask button places the remaining amount (default 2) into your side of the trade. Clicking the same button again takes those flasks back out (the button reads "Remove ... in trade" while they are in the trade). You still press Accept yourself.
- **Auto split / combine**: the exact number of flasks (your flasks-per-raider setting) is split off the smallest stack that covers it into its own stack in an empty bag slot, then placed in the trade. The trade slot is checked afterwards and a warning is shown if the count is wrong. Flasks taken back out of the trade are merged into your existing stack, and partial stacks of the same flask are merged after each trade (toggle with `/of combine`).
- **Accurate record**: a trade is logged only when "Trade complete." fires, so cancelled trades are never counted.
<<<<<<< Updated upstream
- **Record window** (`/of`): draggable, lists every raider by group, color-coded green (complete), yellow (partial), red (none), with totals.
- **Reporting** to yourself, raid, party, guild or say, including a "still missing" list.
=======
- **Record window** (`/of`): draggable, lists every raider by group, color-coded green (complete), yellow (partial), red (none), with totals. It also shows how many of each flask you have on hand (with icons, labelled Attack Power, Spell Power and Stamina), and has `-` / `+` buttons to set how many flasks each raider receives (1 to 20, default 2).
- **Group-only**: the addon ignores trades with anyone who is not in your party or raid (toggle with `/of grouponly`).
- **Reporting** with one click: raid chat if you are the raid leader or an assistant, party chat otherwise. You can also print to yourself or post to say or guild. Reports include a "still missing" list.
>>>>>>> Stashed changes
- **Reset with archive**: clearing the record keeps the last 10 sessions in the saved variables.

### Flasks

| Key | Flask | Item ID | Label in the record window |
|-----|-------|---------|-----------------------------|
| `rage` | Flask of Endless Rage | 46377 | Attack Power |
| `frost` | Flask of the Frost Wyrm | 46376 | Spell Power |
| `stone` | Flask of Stoneblood | 46379 | Stamina |

## Installation

1. Download this repository (Code → Download ZIP) or the release zip.
2. Copy the **`OnlyFlasks`** folder into:
   ```
   World of Warcraft\Interface\AddOns\
   ```
   You should end up with `Interface\AddOns\OnlyFlasks\OnlyFlasks.toc`.
3. Restart the game (or reload the UI) and make sure the addon is enabled on the character select AddOns screen.

## Usage

1. Open a trade with a raider. The OnlyFlasks panel appears next to the trade window.
2. Check the suggested flask (marked `*`), based on the trinket they offered and their group.
<<<<<<< Updated upstream
3. Click the flask button to load their flasks, then press **Accept**.
4. Open the record window any time with `/of`, and use **Report** (Shift+Report posts to raid chat).
=======
3. Click the flask button to load their flasks (click it again to remove them), then press **Accept**.
4. Open the record window any time with `/of`, and use **Report** (posts to raid chat if you are leader or assist, otherwise party chat) or **Print** (your chat frame only).
>>>>>>> Stashed changes

### Suggestion logic

Priority order:

<<<<<<< Updated upstream
1. **Saved trinket mapping** you created with `/of trinket`.
2. **Trinket tooltip text**:
=======
1. **Saved trinket mapping** you created with `/of trinket` (or learned with `/of learn`).
2. **Trinket tooltip text**, checked in this order:
   - **Stamina is the highest primary stat** (compared against the other "+N Strength / Agility / Intellect / Spirit" lines on the item) → Flask of Stoneblood
   - **Armor penetration** anywhere in the tooltip → Flask of Endless Rage
>>>>>>> Stashed changes
   - defense, dodge, parry or block → Flask of Stoneblood
   - more attack-power keywords (attack power, expertise, strength, agility) than spell keywords → Flask of Endless Rage
   - more spell keywords (spell power, healing, intellect, spirit, mana regen) than attack keywords → Flask of the Frost Wyrm
3. **Group default**: Tanks → Stoneblood, Melee → Endless Rage, Range/Heal → Frost Wyrm.

### Groups

There are three groups: **Tanks**, **Melee** (includes Hunters) and **Range/Heal**. The 3.3.5 client cannot read a raider's spec in a raid, so the addon checks these in order and uses the first match:

1. **Manual or saved override.** Set it with the group button in the trade panel or `/of role <name> <group>`. Overrides are saved by name across sessions and are not cleared by Reset. Clear them with `/of role clear` (all) or `/of role clear <name>` (one), or `/of clearroles`.
2. **Main Tank or Main Assist.** A raider marked Main Tank or Main Assist in the raid roster goes to Tanks. Main Assist is treated as the off-tank, so have the raid leader or an assistant mark your off-tanks as Main Assist. A saved override still wins over this, so if a Main Tank or Main Assist is not showing as a tank, check `/of debug dump` (it lists detected tanks and overrides) and use `/of role clear <name>`.
3. **Class default:**

| Group | Default classes |
|-------|-----------------|
| Tanks | anyone marked Main Tank or Main Assist |
| Melee | Warrior, Rogue, Death Knight, Hunter |
| Range/Heal | Mage, Warlock, Shaman, Priest, Paladin, Druid |

<<<<<<< Updated upstream
Fix exceptions with the group button in the trade panel or `/of role <name> <group>`. With `autogroup` on (default), giving Stoneblood or Endless Rage from a trinket hint moves that raider to Tanks or Melee automatically (hunters stay in Melee).
=======
With `autogroup` on (default), giving Stoneblood from a trinket hint moves that raider to Tanks, and giving Endless Rage moves a non-hunter to Melee. Both write an override, so `/of role clear` removes them too.
>>>>>>> Stashed changes

## Slash commands

| Command | Description |
|---------|-------------|
| `/of` | Toggle the record window |
<<<<<<< Updated upstream
| `/of report [raid\|party\|guild\|say\|self]` | Post the report (default: your chat frame) |
| `/of reset` | Clear the record (the old one is archived) |
| `/of limit <n>` | Flasks per raider (default 2) |
| `/of role <name> <tank\|heal\|melee\|range>` | Force a raider into a group |
=======
| `/of report [group\|raid\|party\|guild\|say\|self]` | Post the report. `group` = raid chat if you are leader or assist, otherwise party chat. Default: your chat frame |
| `/of reset` | Clear the record (the old one is archived) |
| `/of limit <1-20>` | Flasks each raider receives (default 2). Also settable with the `-` / `+` buttons in the record window. Alias: `/of stack` |
| `/of combine [now]` | Toggle auto-combining of partial flask stacks (default on). `now` merges them once |
| `/of grouponly` | Toggle "only handle trades with party/raid members" (default on) |
| `/of role <name> <tank\|melee\|range>` | Force a raider into a group (`range` = Range/Heal; `heal` is accepted too) |
| `/of role clear [name]` | Clear one raider's group override, or all overrides if no name is given |
| `/of clearroles` | Same as `/of role clear` (accepts an optional name) |
>>>>>>> Stashed changes
| `/of trinket <item link> <rage\|frost\|stone>` | Map a trinket to a flask |
| `/of trinket del <item link>` | Remove a mapping |
| `/of trinket list` | List saved mappings |
| `/of learn` | Toggle auto-saving trinket → flask from completed trades |
| `/of autogroup` | Toggle auto-grouping from trinket hints |
| `/of debug` | Open or close the debug log window |
| `/of debug on\|off` | Turn info/trace logging on or off (errors are always recorded) |
| `/of debug level <error\|info\|trace>` | Set how much detail is logged |
| `/of debug dump` | Write an environment self-check into the log and open it |
| `/of debug clear` | Empty the log |
| `/of debug echo` | Toggle printing log lines to the chat frame as they happen |
| `/of help` | Show command help |

Alias: `/onlyflasks`.

## Data

Saved per account in `WTF\Account\<ACCOUNT>\SavedVariables\OnlyFlasksDB.lua`: record log, archived sessions (last 10), role overrides, trinket mappings, settings and the debug log (last 500 lines).

## Troubleshooting and debug log

OnlyFlasks keeps a rolling log (last 500 lines) in its saved variables, so it survives `/reload` and logout. Logging is on at `info` level by default.

**When something doesn't work**

1. Reproduce the problem (open a trade, give a flask, and so on).
2. Type `/of debug dump` to open the log window with an environment self-check appended.
3. Click inside the log text, press **Ctrl+A** then **Ctrl+C**, and paste it into your bug report.

The window also has **Refresh**, **Dump**, **Clear** and **Level** buttons, and it updates live while open. For a play-by-play of every trade event, switch to `trace` with `/of debug level trace`. Lua errors are caught, logged with a stack trace, and reported once in chat.

**Log format**

```
21:04:17.532 [I][REC] recorded for Thorgrim: 2x Flask of Stoneblood (total 0 -> 2, limit 2)
```

Level tags are `E` (error), `I` (info), `T` (trace) and `D` (dump).

| Tag | What it covers |
|-----|----------------|
| `INIT` | Addon load and session start |
| `TRADE` | Trade opened, accept updates, snapshot of what you gave, trade closed |
| `MSG` | System messages containing "trade", and whether they matched the completion text |
| `REC` | Trades recorded, or why a completed trade was not recorded |
| `PLACE` | Flask buttons: bags scanned, stacks split, trade slots used, cursor problems |
| `HINT` | Item in the "will not be traded" slot and the flask it maps to |
| `PANEL` | Group and suggested flask for the current trade partner |
| `GROUP`, `LEARN` | Automatic group changes and learned trinket mappings |
| `EVT` | Raw trade and roster events (trace level only) |
| `LUA` | Caught Lua errors with stack traces |
| `DUMP` | Environment self-check |

**Common problems the log helps with**

- Flask buttons always show `0`: run `/of debug dump` and check the `flask ... NAME MISMATCH` line. The item IDs may differ on your server.
- Trades are not recorded: look for `MSG` lines. If the completion text doesn't match `ERR_TRADE_COMPLETE`, or `REC` says there was no flask snapshot, the log shows which step failed.
- No trinket hint: the `HINT` line shows which item was seen in slot 7 and the stat scores it received.

## Limitations
<<<<<<< Updated upstream
- Over-limit flasks are allowed with Shift-click and flagged with a chat warning.
- Trinkets with only on-use or proc text and no matching stats won't produce a hint; map them once with `/of trinket`.
- You (the leader) are excluded from the roster and the "missing" list.
=======

- Not tested on a live Warmane realm; written against the 3.3.5a API. If a flask button always shows `0`, verify the item IDs above against your server.
- Trinkets with only on-use or proc text and no matching stats won't produce a hint; map them once with `/of trinket`.
- You (the leader) are excluded from the roster and the "missing" list.
- Over-limit flasks are allowed with Shift-click and flagged with a chat warning.

## Repository layout

```
OnlyFlasks/
  OnlyFlasks.toc
  OnlyFlasks.lua
README.md
CHANGELOG.md
LICENSE
```

## License

MIT, see [LICENSE](LICENSE).
>>>>>>> Stashed changes
