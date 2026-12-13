# OnlyFlasks

A World of Warcraft **3.3.5a (WotLK)** addon for raid leaders that speeds up flask distribution via trade and tracks who received what.

Built for guild raids where raiders place a trinket in the "will not be traded" slot to signal which flask they want.

## Table of contents

- [Quickstart](QUICKSTART.md)
- [Features](#features)
- [Screenshots](#screenshots)
- [Installation](#installation)
- [Usage](#usage)
  - [Suggestion logic](#suggestion-logic)
  - [Groups](#groups)
- [Guild sync](#guild-sync)
- [Slash commands](#slash-commands)
- [Data](#data)
- [Troubleshooting and debug log](#troubleshooting-and-debug-log)
- [Limitations](#limitations)
- [Repository layout](#repository-layout)
- [License](#license)

## Features

- **Trade panel:** Docks next to the trade window (based on your **Show trade panel** scope) showing the raider's class-colored name, a **Do not record this transaction** toggle, group cycler (`Tanks`, `Melee`, `Range`), received count vs. allotment (`yellow` / `green` / `red`), offered trinket + suggested flask, flask buttons with on-hand counts, and returned flask counts.
- **Trinket hints & whispers:** Reads the first non-flask item on the raider's side (including "will not be traded") to suggest a flask. If a non-trinket is offered first, it can whisper the raider once per raid (unless in **Ungrouped** mode).
- **Auto-place (on by default):** When the raider's first item is a confirmed trinket that maps to a flask (saved mapping or tooltip stats), the right flask is put into the trade window automatically, topped up to the per-raider limit. Changing the trinket swaps the flask; removing a flask by hand keeps it out for that trade. It never clicks **Trade** for you. If a raider who already has the limit offers a trinket, nothing is placed: a warning prints in chat right away (once per trade) and the trade panel shows an **Over limit** warning; Shift-click a flask button to give more anyway. Over-limit warnings only show while you're in a raid group. On by default: turn it off in `/of options` or with `/of autoplace`.
- **One-click loading & bag management:** Clicking a flask button splits the remaining needed flasks (default `2`) from the smallest matching stack into an empty bag slot and places them in the trade; clicking again returns them. Partial stacks merge automatically after trades (toggleable).
- **Accurate tracking & returns:** Logs completed trades only. Returned flasks are subtracted from the raider's record (newest first) and from statistics (and from the guild count, if the trade counted toward the guild that is still bound).
- **Record window (`/of`):** Shows group-collapsible raid roster rows, flask counts, total flasks given, on-hand flask totals, per-raider limits (`1–20`, default `2`), and an optional group-join reset prompt (off by default, with a "Do not show again" checkbox; never shown while guild sync is on; last 10 sessions archived).
- **Raid announcements & reporting:** Marks you with a chosen raid marker and posts a raid warning (leader/assist only), with optional `Thanks <name>!` credit. Reports can be sent to **Raid**, **Self**, **Guild**, **Party**, or **Say**.
- **Customization & stats:** Supports **Original**, **Modern (Thin Blizzard)**, and **Flat** borders, adjustable window opacity (`20–100%`), saved trinket/group mappings, **Test mode**, and an account-wide **Stats** window (`Lifetime`, `Day`, `Week`, `Month`, `Year`).

- **Guild sync (optional):** Keeps a shared flask record (total, month, raid week) at the end of your guild's **Guild Information** tab, so every officer adds to the same numbers. See [Guild sync](#guild-sync).

## Screenshots

| Interface | Reporting |
|:---:|:---:|
| <img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-main1.png" width="30%" /> <img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-trade.png" width="50%" /> <img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-stats1.png" width="50%" /> | <p><img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-report1.png" width="100%" /> <p><img src="https://raw.githubusercontent.com/nak0r/OnlyFlasks/main/screenshots/onlyflasks-report2.png" width="100%" /> |

## Installation

1. Download the repository or release zip and extract **`OnlyFlasks`** into:
   ```
   World of Warcraft\Interface\AddOns\
   ```
   Confirm `Interface\AddOns\OnlyFlasks\OnlyFlasks.toc` exists.
2. Restart the game (a full restart, not `/reload`: the client only picks up new image files on startup), and ensure **OnlyFlasks** is enabled on the AddOns screen.

New to OnlyFlasks? See the [Quickstart](QUICKSTART.md).

**Upgrading:** delete the old `OnlyFlasks` folder before extracting the new one (keep the folder name exactly `OnlyFlasks`), then restart the game. Your saved data carries over; back up the `WTF` folder first if you want to be able to go back. See the changelog for settings that change on the first login.

## Usage

1. A raider trades their trinket to you which populates the "will not be traded" box. The **OnlyFlasks** panel opens next to the trade window (shown in a raid when you are leader or assistant; hidden outside a raid, which switches automatically as you join or leave). The **ON/OFF** tag in the `/of` window title shows whether raid mode is active; hover it for details.
2. Review the suggested flask (highlighted while others are dimmed) based on the offered trinket and raider group.
3. Click the flask button to load flasks (or click again to remove them), then complete the trade. With auto-place on, the suggested flask is already loaded when a trinket maps to one.
4. Click **Announce to raid** in `/of` (leader/assist only) to apply your raid marker and post a raid warning asking for trinkets.
5. Open `/of` anytime to adjust limits, manage groups/trinkets, or report totals via **Raid** or **Self**.

### Suggestion logic

Checks the first non-flask item on the raider's side of the trade (ignoring non-trinkets after optional whisper):

1. **Saved mapping:** Custom mappings from `/of trinket` or `/of learn`.
2. **Tooltip heuristics (in order):**
   - Highest primary stat is **Stamina** → **Flask of Stoneblood**
   - **Armor penetration** in tooltip → **Flask of Endless Rage**
   - Defense, dodge, parry, or block → **Flask of Stoneblood**
   - More attack keywords (attack power, expertise, strength, agility) than spell keywords → **Flask of Endless Rage**
   - More spell keywords (spell power, healing, intellect, spirit, mana regen) than attack keywords → **Flask of the Frost Wyrm**
3. **Group fallback:** Tanks → Stoneblood, Melee → Endless Rage, Range → Frost Wyrm.

### Groups

Because the 3.3.5 client cannot read a raider's spec in a raid, group assignment resolves in this order:

1. **Manual or saved override:** Set via the trade panel or `/of role <name> <group>` (persists across resets; clear with `/of role clear`).
2. **Raid markers:** Players marked **Main Tank** or **Main Assist** (treated as off-tank) map to **Tanks** unless overridden.
3. **Class default:**

| Group | Default classes |
|-------|-----------------|
| Tanks | Main Tank / Main Assist |
| Melee | Warrior, Rogue, Death Knight, Hunter, Paladin |
| Range | Mage, Warlock, Shaman, Priest, Druid |

With `autogroup` enabled (default), trading a trinket that maps to Stoneblood or Endless Rage can also update the raider's group override (except Hunters on Endless Rage).

## Guild sync

Local statistics are account-wide and always count. Guild sync adds a shared record in Guild Information on top of them.

- **Turn it on per character** in the stats window's **Guild** tab or with `/of sync on`. Turning it on the first time asks to bind the account to that character's guild; every character on the account syncs with that one guild. You can only bind to a guild the current character is a member of, and binding, rebinding and unbinding always ask first. Unbinding or rebinding applies to every character on the account, and the confirmation says so. A character outside the bound guild (with guild mode on) queues its raid trades for the bound guild; they're written the next time a character on this account that can edit its Guild Information syncs, and the Guild tab says so.
- **The record** is one line at the end of Guild Information: `[OF:B=<began>;S=<write #>;W=<writer>;E=<manual edit 0|1>;T=<total>;M=<month>:<counts>;K=<week>:<counts>]`, up to 134 characters. `E=1` marks a write that was a manual edit by an officer. Only that line is ever replaced; the rest of the text is left exactly as it was (text that merely looks like a record, such as `[OF:]`, is never touched), and the previous text is backed up (last 10, `/of sync backup`).
- **Manual edit** (officers only): Options › Guild Sync › **Edit record...** or `/of sync edit` lets a character that can edit Guild Information change when the record began and each flask's total, month and week counts. Every change is reviewed and confirmed before it's written, nothing is written if another officer changed the record in the meantime, and the record from before each edit is kept in an edit history (last 20, `/of sync edits`; **Load** puts one back). Posting a line about each edit to officer chat is an option, off by default.
- **Guild Sync options** (`/of sync options`): guild mode for this character; the **Bound guild** row with one button, **Unbind** while a guild is bound or **Bind to <this character's guild>** while none is (to switch guilds, unbind and then bind); the **Weekly raid reset** (hover it to see where the time comes from); sync cooldown; a chat line per write; backups; and below them the same guild record, status rows and notice as the Guild tab.
- **Statistics window:** while a guild is bound it shows only the guild record; the **Local** tab is disabled. Local statistics keep counting and show again after **Unbind**.
- **Guild mode off:** a character with guild mode off shows no guild record or sync information (the Guild tab only offers **Turn on guild mode**, the Guild Sync options show only the checkbox) and can use the **Local** tab even while a guild is bound.
- **Roles** are chosen automatically:
  - **Writer:** can edit Guild Information. Raid trades are added to an unwritten count and written after the cooldown (default 120 s). A write is cleared only once it shows up in Guild Information, which can take a few minutes; one that hasn't shown up after 10 minutes is queued again (and taken back out if it shows up later, so nothing is counted twice). It doesn't matter which character on the account sees the write show up: switching to an alt right after a write is safe. If Guild Information reads as empty although it had text before, nothing is written until it has really loaded. When Guild Information is too full, the chat warning appears once and automatic writes wait until the guild text changes.
  - **Can't write:** in the guild without edit rights, outside the guild, or in no guild. Raid trades are queued and written the next time a character on the same account that can edit Guild Information syncs. If the account has no such character, trades count locally only.
- **Each account needs at least one character that can edit the guild's Guild Information.** That character writes the queue for every other character on the account. A character that leaves the bound guild, loses edit rights or turns guild mode off stops counting as the account's writer; it counts again the next time it syncs with edit rights.
- **Status rows** on the Guild tab and in the Guild Sync options: Problem, Record, Last write, Shown from, Averages, Queued, Space and Access. **Queued** also names the characters outside the bound guild whose trades are waiting. When a character can't edit, **Access** says why (not in a guild, not in the bound guild, or no Guild Information rights) and which character writes for the account.
- **Starting the record:** a writer in a guild with no record gets **Start record...**, which offers local statistics as the starting point (week rebuilt from the trade log) in editable boxes, with a hint of how many flasks were given since the weekly reset. Every flask given counts for the guild: OnlyFlasks is meant for the guild's own raids, so recipients aren't checked against the roster. The record is never started over an existing one (if another officer started it first, nothing is written), and an empty Guild Information is only written to once it has stayed empty for about a minute, in case it hadn't loaded yet; click **Refresh** if the start is refused.
- **Weeks** follow the raid reset, detected from your raid lockouts (until a character on the account is saved to a raid: Wednesday 04:00 server time, change it with `/of sync reset <day> [hour]`). Months use the server date.
- **Problems:** if the record disappears, goes back to an older write, or is edited by hand, writers get a popup (**Restore / Use Guild Info's numbers / Not now**). Writing pauses until it is answered; unwritten flasks keep counting.

## Slash commands

Alias: `/onlyflasks`

| Command | Description |
|---------|-------------|
| `/of` | Toggle the record window |
| `/of report [group\|raid\|party\|guild\|say\|self]` | Post flask report (`group` = raid if leader/assist, else your own chat frame; default = self) |
| `/of reset` | Clear current record (archives the last 10 sessions) |
| `/of limit <1-20>` | Set flasks per raider (default `2`; alias: `/of stack`) |
| `/of combine [now]` | Toggle auto-merging partial flask stacks, or merge immediately with `now` |
| `/of options` | Open options window (alias: `/of config`) |
| `/of trinkets` | Open saved trinket mappings list |
| `/of overrides` | Open group overrides list |
| `/of border [original\|modern\|flat]` | Set or cycle window/button border style |
| `/of opacity <20-100>` | Set window background opacity (%) |
| `/of stats [reset]` | Open statistics window, or prompt to reset stats |
| `/of record` | Toggle recording of completed flask trades |
| `/of autoplace` | Toggle automatically placing the detected flask into the trade window (default on) |
| `/of prefix` | Toggle the `OnlyFlasks: ` prefix on report lines, in raid chat and in your own chat (default off; also Options › Appearance) |
| `/of trademode [group\|ungrouped]` | Set or toggle trade scope (`group` = Raid; `ungrouped` = no panel/whispers/stats; alias: `/of grouponly`) |
| `/of role <name> <tank\|melee\|range>` | Set group override for a player (`heal` also accepted) |
| `/of role clear [name]` | Clear one or all group overrides (also `/of clearroles`) |
| `/of trinket <item link> <rage\|frost\|stone>` | Map a trinket to a flask |
| `/of trinket del <item link>` | Remove a trinket mapping |
| `/of trinket list` | List saved trinket mappings |
| `/of learn` | Toggle auto-saving trinket mappings from completed trades |
| `/of autogroup` | Toggle automatic group updates from trinket hints |
| `/of announce` | Set raid marker and post raid warning (leader/assist only) |
| `/of icon <1-8>` | Set raid marker (`1` star to `8` skull; default `8`) |
| `/of whisper [clear]` | Toggle non-trinket whispers (default on), or clear whispered list |
| `/of test [clear]` | Load or clear a fake 25-player raid in memory for testing |
| `/of debug` | Toggle debug log window |
| `/of debug on\|off` | Enable or disable info/trace logging (errors always log) |
| `/of debug level <error\|info\|trace>` | Set log verbosity |
| `/of debug dump` | Append an environment self-check and open the log window |
| `/of debug clear` | Clear the debug log |
| `/of debug echo` | Toggle echoing log lines to chat |
| `/of sync [status]` | Guild sync status for this character |
| `/of sync on\|off` | Turn guild mode on or off for this character |
| `/of sync bind` / `unbind` | Bind the account to this character's guild, or unbind (asks first) |
| `/of sync now` | Read Guild Information and write the unwritten flasks now (writers only) |
| `/of sync read` | Show the record currently in Guild Information |
| `/of sync import` | Start the guild record from local statistics (alias: `start`) |
| `/of sync options` | Open the Guild Sync options |
| `/of sync cooldown <seconds>` | Seconds between automatic writes (default `120`) |
| `/of sync reset <day> [hour]` | Fallback weekly raid reset in server time, used until a raid lockout is seen, e.g. `/of sync reset wed 4` |
| `/of sync edit` | Edit the guild record by hand (officers only) |
| `/of sync edits` | Print the manual edit history (last 20 kept) |
| `/of sync backup [n]` | Print Guild Information backup `n` (1 = newest, last 10 kept) |
| `/of help` | Show in-game command help |

## Data

Account-wide data is saved on logout or `/reload` to:

```
WTF\Account\<ACCOUNT>\SavedVariables\OnlyFlasks.lua
```

- **`OnlyFlasksCharDB`**: Account-wide record, last 10 archived sessions, overrides, trinket mappings, settings, and debug log (last 500 lines). Non-trade lines found in the record are kept aside in `strayLog`.
- **`OnlyFlasksAccountDB`**: Lifetime and periodic (`Day`/`Week`/`Month`/`Year`) flask statistics (only trades made in a raid), plus the guild sync data under `guild`: bound guild, unwritten flasks, the last confirmed and last synced record, the account's characters that can edit Guild Information, weekly reset settings and the last 10 Guild Information backups.
- **`OnlyFlasksDB`**: Old table name, migrated once automatically if present.

Per character (`WTF\Account\<ACCOUNT>\<Realm>\<Character>\SavedVariables\OnlyFlasks.lua`):

- **`OnlyFlasksPerCharDB`**: guild mode on or off for that character.

## Troubleshooting and debug log

OnlyFlasks keeps a rolling 500-line log in SavedVariables and catches Lua errors with stack traces.

1. Turn on logging with `/of debug on` (and optionally `/of debug level trace`), then reproduce the issue.
2. Open the log with `/of debug` or `/of debug dump` (adds an environment check).
3. Select and copy the log text (`Ctrl+A`, `Ctrl+C`) to share in a bug report.

Key log tags: `INIT`, `TRADE`, `MSG`, `REC`, `PLACE`, `HINT`, `PANEL`, `AUTOPLACE`, `ANNOUNCE`, `WHISPER`, `GROUP`, `LEARN`, `CFG`, `TEST`, `GSYNC` (guild sync), `EVT` (trace), `LUA`, `DUMP`.

- **Flask count stuck at `0`:** Run `/of debug dump` to check for `NAME MISMATCH` or verify flask item IDs on your server.
- **Trades not recorded:** Check `MSG` and `REC` lines for completion text mismatches or missing flask snapshots.
- **No trade panel:** Check `TRADE` lines for trade scope exclusions or raid leader/assist requirements.
- **No trinket hint:** Check `HINT` lines to see what item/slot was detected and how stats scored.

## Limitations

- Built for the **3.3.5a** client; server-specific flask item IDs may need checking in `Core.lua` (`FLASKS` table).
- Trinkets with only on-use/proc text and no matching stats need a manual `/of trinket` mapping.
- You (the leader) are excluded from the roster and missing-flask tracking.
- Over-limit flasks require Shift-click and trigger a chat warning.
- Statistics count only in a raid (parties are treated as ungrouped) and cannot distinguish guild runs from other raids.

## Repository layout

```
OnlyFlasks/
  OnlyFlasks.toc
  Core.lua        shared namespace, constants, helpers, skinning, debug log
  Data.lua        saved variables, defaults and migrations
  GuildSync.lua   guild record: block format, unwritten counts, writes, problems, import
  Relay.lua       alt -> officer relay over addon messages (dormant: RELAY_ENABLED = false)
  Trade.lua       trinket hints, trade snapshots, recording and returns
  UI_Main.lua     trade panel and record window
  UI_Windows.lua  test roster, debug log, statistics, options
  UI_Guild.lua    guild popups, import review, guild sync options, /of sync
  Events.lua      event handler and slash commands
  Media/          guild logo textures
README.md
QUICKSTART.md
CHANGELOG.md
LICENSE
```

## License

MIT, see [LICENSE](LICENSE).
