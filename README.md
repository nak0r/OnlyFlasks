# Flask Trader 335

A World of Warcraft **3.3.5a (WotLK)** addon for raid leaders that speeds up handing out raid flasks via trade and keeps a record of who received what.

Built for Warmane-style raids, where raiders trade the leader a trinket (placed in the "will not be traded" slot) to signal which flask they want.

## Features

- **Trade panel** that docks beside the trade window and shows:
  - the raider's name in class color
  - their group (Tanks, Healers, Melee DPS + Hunters, Ranged DPS), with a click-to-cycle button
  - flasks received so far (e.g. `1/2`)
  - the trinket in the "will not be traded" slot, with icon, tooltip, and the flask it suggests
  - one button per flask showing how many you carry; the suggested flask is marked `*`
- **One-click loading**: clicking a flask button places the remaining amount (default 2) into your side of the trade, splitting stacks if needed. You still press Accept yourself.
- **Accurate record**: a trade is logged only when "Trade complete." fires, so cancelled trades are never counted.
- **Record window** (`/ft`): draggable, lists every raider by group, color-coded green (complete), yellow (partial), red (none), with totals.
- **Reporting** to yourself, raid, party, guild or say, including a "still missing" list.
- **Reset with archive**: clearing the record keeps the last 10 sessions in the saved variables.

### Flasks

| Key | Flask | Item ID |
|-----|-------|---------|
| `rage` | Flask of Endless Rage | 46377 |
| `frost` | Flask of the Frost Wyrm | 46376 |
| `stone` | Flask of Stoneblood | 46379 |

## Installation

1. Download this repository (Code → Download ZIP) or the release zip.
2. Copy the **`FlaskTrader335`** folder into:
   ```
   World of Warcraft\Interface\AddOns\
   ```
   You should end up with `Interface\AddOns\FlaskTrader335\FlaskTrader335.toc`.
3. Restart the game (or reload the UI) and make sure the addon is enabled on the character select AddOns screen.

## Usage

1. Open a trade with a raider. The Flask Trader 335 panel appears next to the trade window.
2. Check the suggested flask (marked `*`), based on the trinket they offered and their group.
3. Click the flask button to load their flasks, then press **Accept**.
4. Open the record window any time with `/ft`, and use **Report** (Shift+Report posts to raid chat).

### Suggestion logic

Priority order:

1. **Saved trinket mapping** you created with `/ft trinket`.
2. **Trinket tooltip text**:
   - defense, dodge, parry or block → Flask of Stoneblood
   - attack power, armor penetration, expertise, strength or agility → Flask of Endless Rage
   - spell power, healing, intellect, spirit or mana regen → Flask of the Frost Wyrm
3. **Group default**: Tanks → Stoneblood, Healers → Frost Wyrm, Melee + Hunters → Endless Rage, Ranged → Frost Wyrm.

### Groups

The 3.3.5 client cannot read a raider's spec in a raid, so groups start from class defaults:

| Group | Default classes |
|-------|-----------------|
| Tanks | anyone assigned Main Tank |
| Healers | Priest, Paladin, Druid |
| Melee DPS + Hunters | Warrior, Rogue, Death Knight, Hunter |
| Ranged DPS | Mage, Warlock, Shaman |

Fix exceptions with the group button in the trade panel or `/ft role <name> <group>`. With `autogroup` on (default), giving Stoneblood or Endless Rage from a trinket hint moves that raider to Tanks or Melee automatically (hunters stay in Melee).

## Slash commands

| Command | Description |
|---------|-------------|
| `/ft` | Toggle the record window |
| `/ft report [raid\|party\|guild\|say\|self]` | Post the report (default: your chat frame) |
| `/ft reset` | Clear the record (the old one is archived) |
| `/ft limit <n>` | Flasks per raider (default 2) |
| `/ft role <name> <tank\|heal\|melee\|range>` | Force a raider into a group |
| `/ft trinket <item link> <rage\|frost\|stone>` | Map a trinket to a flask |
| `/ft trinket del <item link>` | Remove a mapping |
| `/ft trinket list` | List saved mappings |
| `/ft learn` | Toggle auto-saving trinket → flask from completed trades |
| `/ft autogroup` | Toggle auto-grouping from trinket hints |
| `/ft debug` | Open or close the debug log window |
| `/ft debug on\|off` | Turn info/trace logging on or off (errors are always recorded) |
| `/ft debug level <error\|info\|trace>` | Set how much detail is logged |
| `/ft debug dump` | Write an environment self-check into the log and open it |
| `/ft debug clear` | Empty the log |
| `/ft debug echo` | Toggle printing log lines to the chat frame as they happen |
| `/ft help` | Show command help |

Alias: `/flasktrader`.

## Data

Saved per account in `WTF\Account\<ACCOUNT>\SavedVariables\FlaskTrader335DB.lua`: record log, archived sessions (last 10), role overrides, trinket mappings, settings and the debug log (last 500 lines).

## Troubleshooting and debug log

Flask Trader 335 keeps a rolling log (last 500 lines) in its saved variables, so it survives `/reload` and logout. Logging is on at `info` level by default.

**When something doesn't work**

1. Reproduce the problem (open a trade, give a flask, and so on).
2. Type `/ft debug dump` to open the log window with an environment self-check appended.
3. Click inside the log text, press **Ctrl+A** then **Ctrl+C**, and paste it into your bug report.

The window also has **Refresh**, **Dump**, **Clear** and **Level** buttons, and it updates live while open. For a play-by-play of every trade event, switch to `trace` with `/ft debug level trace`. Lua errors are caught, logged with a stack trace, and reported once in chat.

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

- Flask buttons always show `0`: run `/ft debug dump` and check the `flask ... NAME MISMATCH` line. The item IDs may differ on your server.
- Trades are not recorded: look for `MSG` lines. If the completion text doesn't match `ERR_TRADE_COMPLETE`, or `REC` says there was no flask snapshot, the log shows which step failed.
- No trinket hint: the `HINT` line shows which item was seen in slot 7 and the stat scores it received.

## Limitations

- Not tested on a live Warmane realm; written against the 3.3.5a API. If a flask button always shows `0`, verify the item IDs above against your server.
- Trinkets with only on-use or proc text and no matching stats won't produce a hint; map them once with `/ft trinket`.
- You (the leader) are excluded from the roster and the "missing" list.
- Over-limit flasks are allowed with Shift-click and flagged with a chat warning.

## Repository layout

```
FlaskTrader335/
  FlaskTrader335.toc
  FlaskTrader335.lua
README.md
LICENSE
```

## License

MIT, see [LICENSE](LICENSE).
