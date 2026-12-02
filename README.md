# OnlyFlasks

A World of Warcraft **3.3.5a (WotLK)** addon for raid leaders that speeds up handing out raid flasks via trade and keeps a record of who received what.

Built for guild raids where raiders trade the leader a trinket (placed in the "will not be traded" slot) to signal which flask they want.

## Table of contents

- [Features](#features)
- [Screenshots](#screenshots)
- [Installation](#installation)
- [Usage](#usage)
  - [Suggestion logic](#suggestion-logic)
  - [Groups](#groups)
- [Slash commands](#slash-commands)
- [Data](#data)
- [Troubleshooting and debug log](#troubleshooting-and-debug-log)
- [Limitations](#limitations)
- [Repository layout](#repository-layout)
- [License](#license)

## Features

- **Trade panel** that docks beside the trade window and shows:
  - the raider's name in class color
  - a **Do not record this transaction** checkbox for one-off or test trades
  - their group (Tanks, Melee, Range), with a click-to-cycle button
  - flasks received so far (e.g. `1/2`), color-coded yellow below the allotment, green at the allotment, and red over the allotment
  - the trinket in the "will not be traded" slot, with icon, tooltip, and the flask it suggests
  - one button per flask showing the exact item link and how many you carry; the suggested flask keeps its normal color and the others are grayed out
  - a **Returning:** line with icons and counts when the raider hands flasks back in the same trade
  - **Show trade panel** scope (`Party & Raid` or `Ungrouped`, switched automatically when you join or leave a group; also set in the options window or with `/of trademode`)
- **Trinket-only hints**: the hint is the first non-empty box on the raider's side of the trade (all seven slots are checked, including "will not be traded"). A box holding one of your flasks is skipped, because that is a flask being returned. Only a trinket counts as a hint. Any other item is ignored (the panel shows "not a trinket, ignored" and uses the group default flask).
- **Whisper for non-trinkets**: as soon as a non-trinket item is seen as the raider's first trade item, the raider is whispered `Please clear the trade window and put a trinket into the "will not be traded" box to receive your flasks`. Sent once per raider per raid (the list is cleared quietly when you join or leave a group), and only on trades your **Show trade panel** scope handles (never in **Ungrouped** mode). Turn it off in the options window or with `/of whisper`; clear the sent list with the **Clear whisper records** button or `/of whisper clear`.
- **Announce to raid**: the **Announce to raid** button in the record window (or `/of announce`) marks you with a raid marker and posts a raid warning asking the raid to trade a trinket to you for flasks, ending with `Thanks <name>!` if you fill in **Flasks provided by** in the record window. Raid leader or assist only (you get a chat warning otherwise). Pick the marker with the dropdown to the left of the button in the record window or with `/of icon <1-8>` (default skull). The **Flasks provided by** box below the button holds the name for the `Thanks <name>!` ending (hover its label for a tooltip).
- **One-click loading**: clicking a flask button places the remaining amount (default 2) into your side of the trade. Clicking the same button again takes those flasks back out (the button reads `Remove <item> xN` while they are in the trade).
- **Auto split / combine**: the exact number of flasks (your flasks-per-raider setting) is split off the smallest stack that covers it into its own stack in an empty bag slot, then placed in the trade. The trade slot is checked afterwards and a warning is shown if the count is wrong. Flasks taken back out of the trade are merged into your existing stack, and partial stacks of the same flask are merged after each trade (toggle with `/of combine`).
- **Accurate record**: a trade is logged only when "Trade complete." fires (unless recording is disabled globally or skipped via the trade panel checkbox), so cancelled trades are never counted.
- **Returned flasks**: when a raider hands flasks back in a trade, they are taken out of that raider's record (newest entries first) and subtracted from the statistics. Chat shows a `returned` line, and a note appears if more came back than the record showed.
- **Record window** (`/of`): draggable, lists everyone in your party or raid by group (with collapsible `[+]` / `[-]` group headers, centered group names, and left-justified raider rows with separate name and count columns and hoverable flask icons), filled in automatically when you join a group and as players join or leave. Shows how many flasks each raider has received (yellow = not all received yet, green = the full allotment, red = more than the allotment), total flasks given, how many of each flask you have on hand (with icons), and `-` / `+` buttons to set how many flasks each raider receives (1 to 20, default 2). The title shows the addon version, plus an orange `TEST DATA` tag while test data is loaded. A small grey credit line, `Made for <SoulShatter> on Warmane: Icecrown.`, sits at the bottom.
- **Group-join reset prompt**: when joining a party or raid, optionally prompts to reset the flask record while preserving the lifetime statistics.
- **Options window** (`Options` button or `/of options`): organized under centered section headers (**Trading**, **Appearance**, **Debug**, **Data**) with the **Show trade panel** scope button (hover it for what it does to the panel, whispers and logging), checkboxes (starting with **Record completed flask transactions** right under the scope button, and including the whisper option and a **Merge now** button next to stack merging), flasks per raider, the **Border style** button, background opacity slider, debug settings with a **Test mode** button, paired **Show** / **Clear** buttons for group overrides and trinket mappings, statistics and record resets, and clearing whisper records.
- **Trinket mappings and group overrides lists** (`Show trinket mappings` / `Show group overrides` in the options window, or `/of trinkets` and `/of overrides`): each saved entry in a list with an `x` button to remove it. Hover a trinket for its tooltip.
- **Border styles**: the **Border style** button in the options window (or `/of border [original|modern|flat]`) cycles every window between **Original** (the dialog border), **Modern (Thin Blizzard)** (a thin gold tooltip edge) and **Flat** (a 1 px gray line). Buttons follow the style only in **Flat**, where they are drawn as dark buttons with a matching edge, a hover highlight, a darker pressed state and a muted disabled state; **Original** and **Modern** keep the stock Blizzard buttons with their normal colors. Close buttons, checkboxes and the opacity slider keep their stock art. If a UI replacement such as ElvUI skins the addon's buttons, whichever skin is applied last wins. The choice is saved.
- **Background opacity**: a slider in the options window (or `/of opacity <20-100>`). It applies to all addon windows and is saved. Every window has its own solid black background, so UI replacements such as ElvUI cannot make it transparent.
- **Groups follow the trinket**: when a trinket is placed in the "will not be traded" box, the raider's group on the roster is updated to match the flask it points to (Stoneblood = Tanks, Endless Rage = Melee, Frost Wyrm = Range). Turn off with `/of autogroup`.
- **Statistics window** (`Stats` button or `/of stats`): account-wide totals displayed in a table with columns for **Flask**, **Lifetime**, **Day**, **Week**, **Month**, and **Year**, plus buttons to report statistics to group or self. The record's Reset button does not clear them; use `Reset statistics` in that window or `/of stats reset`. Flasks that raiders hand back are subtracted from the totals. Trades made in **Ungrouped** mode are never counted in the statistics.
- **Trade scope**: chooses which trades the addon handles (panel, whispers, recording and statistics). **Party & Raid** handles trades with party or raid members: in a party any member, in a raid only while you are raid leader or assistant. **Ungrouped** shows no panel and sends no whispers, but still adds completed trades to the record (without counting statistics). The scope switches automatically: joining a party or raid selects **Party & Raid**, leaving the group selects **Ungrouped**. You can change it by hand afterward with the **Show trade panel** button or `/of trademode`; `/of grouponly` is an alias. Settings from the older trade panel modes are converted automatically.
- **Reporting** with one click: raid chat if you are the raid leader or an assistant, party chat otherwise. You can also print to yourself or post to say or guild. Reports list only the raiders who have taken flasks, one line per flask in the form `Flask of Endless Rage: Name(2), Name(1)`. If nothing has been handed out yet, the message is shown only to you. Add an `OnlyFlasks: ` prefix to each line with `/of prefix` (default off).
- **Reset with archive**: clearing the record keeps the last 10 sessions in the saved variables.
- **Test mode** (`/of test`, or the **Test mode** button in the options window): loads a fake 25-player raid with fake flask counts so you can try the roster and reports without a real raid. It lives in memory only and is gone on `/reload` or `/of test clear`. The **Raid** button and `/of report raid` would post the fake names to real chat, so use **Self**.

## Screenshots

| Interface | Reporting |
|:---:|:---:|
| <img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-main1.png" width="30%" /> <img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-trade.png" width="50%" /> <img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-stats1.png" width="50%" /> | <p><img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-report1.png" width="100%" /> <p><img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-report2.png" width="100%" /> |

## Installation

1. Download this repository (Code → Download ZIP) or the release zip.
2. Copy the **`OnlyFlasks`** folder into:
   ```
   World of Warcraft\Interface\AddOns\
   ```
   You should end up with `Interface\AddOns\OnlyFlasks\OnlyFlasks.toc`.
3. Restart the game (or reload the UI) and make sure the addon is enabled on the character select AddOns screen.

## Usage

1. Open a trade with a raider. The OnlyFlasks panel appears next to the trade window (on the trades your **Show trade panel** scope covers; in **Ungrouped** mode there is no panel).
2. Check the suggested flask (highlighted in normal button color while non-suggested flasks are grayed out), based on the trinket they offered and their group.
3. Click the flask button to load their flasks (click it again to remove them), then press **Trade** yourself; the raider accepts on their side.
4. To ask the raid to come to you, click **Announce to raid** in the record window (raid leader or assist): you are marked with the raid marker picked in the dropdown beside the button and a raid warning tells everyone to trade you a trinket for flasks.
5. Open the record window any time with `/of`, and use the buttons next to the **Report** label: **Raid** (posts to raid chat if you are leader or assist, otherwise party chat) or **Self** (your chat frame only).

### Suggestion logic

Only a trinket is considered: the first item on the raider's side of the trade that is not one of your flasks (other items are ignored, and the raider is whispered if the whisper option is on). Priority order:

1. **Saved trinket mapping** you created with `/of trinket` (or learned with `/of learn`).
2. **Trinket tooltip text**, checked in this order:
   - **Stamina is the highest primary stat** (compared against the other "+N Strength / Agility / Intellect / Spirit" lines on the item) → Flask of Stoneblood
   - **Armor penetration** anywhere in the tooltip → Flask of Endless Rage
   - defense, dodge, parry or block → Flask of Stoneblood
   - more attack-power keywords (attack power, expertise, strength, agility) than spell keywords → Flask of Endless Rage
   - more spell keywords (spell power, healing, intellect, spirit, mana regen) than attack keywords → Flask of the Frost Wyrm
3. **Group default**: Tanks → Stoneblood, Melee → Endless Rage, Range → Frost Wyrm.

### Groups

There are three groups: **Tanks**, **Melee** (includes Hunters) and **Range** (includes Healers). Paladins default to Melee; Holy Paladins can be moved with the group button. The 3.3.5 client cannot read a raider's spec in a raid, so the addon checks these in order and uses the first match:

1. **Manual or saved override.** Set it with the group button in the trade panel or `/of role <name> <group>`. Overrides are saved by name across sessions and are not cleared by Reset. Clear them with `/of role clear` (all) or `/of role clear <name>` (one), or `/of clearroles`.
2. **Main Tank or Main Assist.** A raider marked Main Tank or Main Assist in the raid roster goes to Tanks. Main Assist is treated as the off-tank, so have the raid leader or an assistant mark your off-tanks as Main Assist. A saved override still wins over this, so if a Main Tank or Main Assist is not showing as a tank, check `/of debug dump` (it lists detected tanks and overrides) and use `/of role clear <name>`.
3. **Class default:**

| Group | Default classes |
|-------|-----------------|
| Tanks | anyone marked Main Tank or Main Assist |
| Melee | Warrior, Rogue, Death Knight, Hunter, Paladin |
| Range | Mage, Warlock, Shaman, Priest, Druid |

With `autogroup` on (default), giving Stoneblood from a trinket hint moves that raider to Tanks, and giving Endless Rage moves a non-hunter to Melee. Both write an override, so `/of role clear` removes them too.

## Slash commands

| Command | Description |
|---------|-------------|
| `/of` | Toggle the record window |
| `/of report [group\|raid\|party\|guild\|say\|self]` | Post the report. `group` = raid chat if you are leader or assist, otherwise party chat. Default: your chat frame |
| `/of reset` | Clear the record (the old one is archived) |
| `/of limit <1-20>` | Flasks each raider receives (default 2). Also settable with the `-` / `+` buttons in the record window. Alias: `/of stack` |
| `/of combine [now]` | Toggle auto-combining of partial flask stacks (default on). `now` merges them once |
| `/of options` | Open the options window (alias: `/of config`) |
| `/of trinkets` | Open the list of saved trinket mappings (remove entries with the `x` button) |
| `/of overrides` | Open the list of group overrides (remove entries with the `x` button) |
| `/of border [original\|modern\|flat]` | Set the border style of all windows and buttons, or cycle through them with no argument |
| `/of opacity <20-100>` | Set the background opacity of all addon windows (percent) |
| `/of stats [reset]` | Open the statistics window; `reset` asks to clear the statistics (the record Reset never does) |
| `/of record` | Toggle recording of completed flask transactions (default on) |
| `/of prefix` | Toggle the `OnlyFlasks: ` prefix on report lines (default off) |
| `/of trademode [group\|ungrouped]` | Set which trades the addon handles (`group` = Party & Raid, `ungrouped` = no panel or whispers and no statistics), or switch between them with no argument. Joining a group selects `group` and leaving it selects `ungrouped`. The older words `raid`, `party` and `everyone` are still accepted. Alias: `/of grouponly` |
| `/of role <name> <tank\|melee\|range>` | Force a raider into a group (`range` = Range; `heal` is accepted too) |
| `/of role clear [name]` | Clear one raider's group override, or all overrides if no name is given |
| `/of clearroles` | Same as `/of role clear` (accepts an optional name) |
| `/of trinket <item link> <rage\|frost\|stone>` | Map a trinket to a flask |
| `/of trinket del <item link>` | Remove a mapping |
| `/of trinket list` | List saved mappings |
| `/of learn` | Toggle auto-saving trinket → flask from completed trades |
| `/of autogroup` | Toggle auto-grouping from trinket hints |
| `/of announce` | Mark yourself with the announce marker and post a raid warning asking raiders to trade you a trinket (raid leader or assist only) |
| `/of icon <1-8>` | Set the announce marker: 1 star, 2 circle, 3 diamond, 4 triangle, 5 moon, 6 square, 7 cross, 8 skull (default 8) |
| `/of whisper [clear]` | Toggle whispering raiders who put a non-trinket in the "will not be traded" box (default on). `clear` forgets who was already whispered |
| `/of test [clear]` | Load a fake 25-player raid with fake flask counts for testing reports (in memory only); `clear` removes it |
| `/of debug` | Open or close the debug log window |
| `/of debug on\|off` | Turn info/trace logging on or off (errors are always recorded) |
| `/of debug level <error\|info\|trace>` | Set how much detail is logged |
| `/of debug dump` | Write an environment self-check into the log and open it |
| `/of debug clear` | Empty the log |
| `/of debug echo` | Toggle printing log lines to the chat frame as they happen |
| `/of help` | Show command help |

Alias: `/onlyflasks`.

## Data

All saved data is account-wide and lives in one file, named after the addon:

```
WTF\Account\<ACCOUNT>\SavedVariables\OnlyFlasks.lua
```

It is written when you log out or `/reload`, and holds three tables (all three are listed under `SavedVariables` in the `.toc`, so they share this file):
- **`OnlyFlasksCharDB`**: record log, archived sessions (last 10), role overrides, trinket mappings, settings (including the trade scope and border style), and the debug log (last 500 lines). The name is historical; it is account-wide like everything else, so all your characters share one record and one set of settings.
- **`OnlyFlasksAccountDB`**: lifetime and periodic (day/week/month/year) flask statistics.
- **`OnlyFlasksDB`**: the old table from versions before 0.10.5. It is only read once to migrate old data into the two tables above.

## Troubleshooting and debug log

OnlyFlasks keeps a rolling log (last 500 lines) in its saved variables, so it survives `/reload` and logout. Info and trace logging are off by default on new installs (errors are always recorded); turn them on with `/of debug on` or the **Logging** button in the debug window. The default level is `info`.

**When something doesn't work**

1. Turn logging on with `/of debug on`, then reproduce the problem (open a trade, give a flask, and so on).
2. Click the **Debug** button in the record window to open the log window, or type `/of debug dump` to open it with an environment self-check appended.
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
| `TRADE` | Trade opened (or ignored by the trade scope), accept updates, snapshots of what you gave and what was returned, trade closed |
| `MSG` | The client's own trade messages (`ERR_TRADE*`), and whether they matched the completion text |
| `REC` | Trades recorded, or why a completed trade was not recorded (including when statistics were skipped in Ungrouped mode) |
| `PLACE` | Flask buttons: bags scanned, stacks split, trade slots used, cursor problems |
| `HINT` | First non-flask item in the trade (and its slot) and the flask it maps to |
| `PANEL` | Group and suggested flask for the current trade partner |
| `ANNOUNCE` | Raid announcements sent, or refused because you are not leader/assist |
| `WHISPER` | Whispers sent for non-trinket items, and whisper records cleared |
| `GROUP`, `LEARN` | Automatic group changes and learned trinket mappings |
| `CFG` | Settings changed in the options window, and automatic trade scope changes when you join or leave a group |
| `TEST` | Test raid loaded or cleared |
| `EVT` | Raw trade and roster events (trace level only) |
| `LUA` | Caught Lua errors with stack traces |
| `DUMP` | Environment self-check |

**Common problems the log helps with**

- Flask buttons always show `0`: run `/of debug dump` and check the `flask ... NAME MISMATCH` line. The item IDs may differ on your server.
- Trades are not recorded: look for `MSG` lines. If the completion text doesn't match `ERR_TRADE_COMPLETE`, or `REC` says there was no flask snapshot, the log shows which step failed.
- No trade panel: the `TRADE` line says when a trade was ignored by the trade scope. In **Party & Raid** mode inside a raid you must be raid leader or assistant; in **Ungrouped** mode the panel is never shown.
- No trinket hint: the `HINT` line shows which item and slot was seen and the stat scores it received.

## Limitations

- Written against the 3.3.5a API. If a flask button always shows `0`, verify the flask item IDs in the `FLASKS` table at the top of `OnlyFlasks.lua` against your server.
- Trinkets with only on-use or proc text and no matching stats won't produce a hint; map them once with `/of trinket`.
- You (the leader) are excluded from the roster and the "missing" list.
- Over-limit flasks are allowed with Shift-click and flagged with a chat warning.
- Statistics are counted in **Party & Raid** mode, including plain 5-man parties. The addon cannot tell a guild raid from any other group.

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
