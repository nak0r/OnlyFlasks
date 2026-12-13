# Changelog

All notable changes to OnlyFlasks are listed here, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/).

## [Unreleased]

### Fixed
- **"Ask to reset flask record when joining a raid" is available again with guild sync on.** It was greyed out and the prompt never showed while the character synced with a guild. The prompt only clears your local flask record (like the Reset button on the main window); the guild record isn't touched.

## [1.1.0] - 2026-12-12

### Added
- **Officers can edit the guild flask record by hand**: Options › Guild Sync › Manual edit › **Edit record...**, or `/of sync edit`. Only characters that can edit Guild Information see it. You can change when the record began and each flask's total, month and raid-week counts. A month or week count can't be more than the total.
- **Two confirmations before anything is written**: a review of every change (old → new), with a warning when a number goes down, then a popup saying the change applies to every officer in the guild. When you write, the addon checks that the record is still exactly what the panel opened with. If another officer wrote in the meantime, nothing is written.
- **Edit history**: the record from before each edit is kept automatically (last 20, never pushed out by ordinary writes). **Load** in the edit panel puts an earlier record back in the boxes, and it goes through the same confirmations. `/of sync edits` prints the history.
- **Officer chat line** for each edit, once it shows up in Guild Information. Off by default: turn on **Post manual edits of the record to officer chat** in the Guild Sync options.

### Changed
- **The record line has a new field, `E`**: `E=1` when the write was a manual edit, `E=0` for an automatic write. The line is now up to 134 characters (was 130). Records written before 1.1.0 have no `E` and read as automatic. They aren't rewritten just to add it; the field appears on the next real write. Older versions of the addon still read 1.1.0 records, and their own writes come out without `E`, which reads as automatic.
- The **Last write** status row says "manual edit" in orange when the last write was an edit.
- Unwritten flasks from your account are held back while you edit, so the boxes show exactly what gets written. They're added on top once the edit shows up in Guild Information. If the edit is replaced by another officer's write, or never shows up, a chat line says so.

### Fixed
- **"Shown from" row flickering on the Guild tab**: on a character in the bound guild, the row (and the numbers behind it) briefly switched to the copy saved on the account and back. It happened after loading screens and rank changes, and when Guild Information read as empty because it hadn't loaded yet. The window now keeps showing the last good read of Guild Information until the character really is out of the bound guild.

## [1.0.1] - 2026-12-12

### Fixed
- **Guild averages too low early on**: the week and month the guild record began in were counted as full even when the record only covered part of them (a record started on 30 November counted November as a full month and the week of 24 November as a full week). Averages now count only weeks and months the record covers from their first day. Avg/mo shows "—" until the first full month is over, and the Averages row no longer mentions "0 full months".

### Changed
- **Fallback weekly raid reset is now Wednesday 04:00 server time** (was Wednesday 00:00), the realm's real reset, so weeks are right from the first trade, before any raid lockout is seen. Installs still on the old default are moved to it once.
- **Fallback buttons removed from Options › Guild Sync.** The row is now **Weekly raid reset**; it says whether the time was detected from a raid lockout or is the default, and hovering it explains. `/of sync reset <day> [hour]` still changes the fallback.
- **"Viewing only" notice** on the Guild tab now reads "Trades count locally only until you have sufficient rank."

## [1.0.0] - 2026-12-12

First official release. It brings together everything from the 0.13 development builds listed below, which were test builds and were never released on their own. From here on, releases are bug fixes.

### Highlights since 0.12.1
- **Guild sync**: an optional shared flask record (total, month and raid week) kept at the end of the guild's Guild Information, with automatic roles, queued trades for characters that can't write, a one-time import from local statistics, and protection against lost or doubled counts.
- **Statistics window** with Local and Guild tabs, readable status rows and monthly and weekly averages.
- **Options window with tabs** (Trading, Appearance, Debug, Data, Guild Sync).
- **Module split**: `OnlyFlasks.lua` is now several files (Core, Data, GuildSync, Relay, Trade, UI_Main, UI_Windows, UI_Guild, Events).
- **Defaults**: Modern (Thin Blizzard) borders, auto-place on, and the raid reset prompt off. Installs upgrading from 0.12 are switched once.
- **Guild logo** for <SoulShatter> on the Guild tab (red and white on a dark disc, `Media/Logo64.tga`, `Logo128.tga`, `Logo256.tga`).

Restart the game client completely after installing 1.0.0 (new image files aren't picked up by `/reload`).

## [0.13.1-dev-logo] - development build

### Added
- **Start the record after binding**: binding a guild that has no flask record yet asks a character that can edit its Guild Information whether to start it now (**Start record...** opens the review window, **Not now** leaves it for later on the Guild tab). Asked once, after Guild Information has loaded.
- **Guild logo** for <SoulShatter>: the guild's logo shows in the bottom-right corner of the statistics window, at 96 units (64 when a long Bind to <guild> button row needs the room). Buttons on the right move left of it and the window grows to fit it. Only on the Guild tab, only for characters with guild mode on, and only while the bound guild is <SoulShatter>. Every other guild sees no change. The logo comes in 128 and 256 px versions (`Media/SoulShatter128.tga`, `Media/SoulShatter256.tga`) and the one nearest its size on screen is used, so it stays sharp (restart the game client after installing; `/reload` doesn't pick up new image files).

### Changed
- **Start record hint**: every flask given counts for the guild, since OnlyFlasks is meant for the guild's own raids. The hint no longer checks recipients against the guild roster (and no longer turns on Show Offline Members while the window is open); it says how many flasks were given since the weekly reset and when that was. The note about alts in other guilds is gone.
- **Modern (Thin Blizzard) is the default border style.** Installs upgrading from 0.13.0 or earlier that still had **Original** are switched once; switch back in Options › Appearance or with `/of border original`.

### Fixed
- **Flasks counted twice after switching characters**: when another character on the same account read the guild record after a write (an officer's alt, with or without edit rights), it took the write for another officer's and queued its flasks again, so the next write added them a second time. A write is now matched to the character that made it, not the one reading it.
- **The import could replace an existing record**: starting the record while another officer had already started it (for example with the import window left open) wrote over their record. The import now refuses when Guild Information already holds a record.
- **First bind and an empty Guild Information**: on an account that had never seen the guild's text, an empty read (text not loaded yet) was trusted, so starting the record could replace the whole guild text. The start-record prompt and the import now wait until Guild Information has loaded or has stayed empty for a minute.
- **Returns after changing the bound guild**: handing back flasks that counted toward a previously bound guild took them out of the new guild's count. Log entries now record which guild the trade counted toward, and returns only come out of that guild.
- The officer's **Queued** row named every character on the account that can't write; it now names only characters outside the bound guild, as intended.
- After a completed trade, the raider could get a false over-limit warning ("already has 1/1 flasks") for the flasks they had just received. The trade complete message can arrive before the trade window closes, and the bag update that follows re-read the trinket still showing in their slot as a new request. A completed trade is no longer re-checked: no warning, auto-place or whisper runs for it after it completes.
- Characters outside the bound guild showed the guild's statistics only after the officer's latest write had shown up in Guild Information, which can take up to 10 minutes. An officer who wrote and then switched to such an alt straight away saw older numbers there, or dashes after the very first write. These characters now show the newest copy of the bound guild's record on the account, and the **Shown from** row says when it hasn't been seen in Guild Information yet.

## [0.13.0] - development build

### Added
- **Guild sync**: an optional shared flask record (total, month, raid week) at the end of the Guild Information tab. Per-character guild mode, one bound guild per account, automatic roles (writer, or queued for a writer on the same account), unwritten counts that are cleared only after a write shows up, and protection against two officers writing at once.
- **Statistics window tabs**: **Local** (unchanged numbers) and **Guild <name>**. While a guild is bound, only the Guild tab is shown and **Local** is disabled (local statistics still count; Reset statistics is in Options › Data), with status lines, a notice for the current state and buttons that fit it (Sync now, Refresh, Start record).
- **Last synced record**: characters outside the bound guild still see the bound guild's statistics on the Guild tab, kept per account from the last successful sync by a character in the bound guild, with when and by whom it was synced.
- **Queued trades from characters that can't write**: raid trades by characters with guild mode on that can't edit Guild Information (in the guild without edit rights, outside it, or in no guild) are queued and written by the next character on this account that can. Each account needs at least one such character; without one, trades count locally only. The Guild tab, the officer's status lines and a one-time chat line say they are queued, and by whom.
- **One-time import** to start a guild record from local statistics, with editable numbers and a guild-member hint. When Guild Information is too full, a large warning says how many characters to remove and **Write to Guild Info** is disabled. Binding a guild for the first time opens the statistics on the Guild tab.
- **Popups** when the guild record goes missing, goes back to an older write or is edited by hand: Restore / Use Guild Info's numbers / Not now.
- **Relay (dormant)**: code for alts on accounts without an editing character to send counts to an online officer. Switched off (`RELAY_ENABLED = false` in Relay.lua): it sends and answers nothing and has no options page, commands or status lines.
- **Bound guild** control in the guild sync options: one button, **Unbind** while bound and **Bind to <this character's guild>** while not (to switch guilds, unbind first). Binding is limited to the guild the current character is a member of. Every bind, rebind and unbind asks first (including the first bind when guild mode is turned on); unwritten flasks for the old guild are set aside. Also `/of sync bind` and `/of sync unbind`.
- **Readable status rows** on the Guild tab and in the Guild Sync options: labelled rows (Problem, Record, Last write, Shown from, Averages, Queued, Space, Access) with plain dates and times; problems sit at the top in red. When a character can't edit, the Access row says why: not in a guild, not in the bound guild (and which guild it is in), or no Guild Information rights.
- **Averages**: Avg/mo and Avg/wk columns and per-month/per-week totals on the Guild tab, over completed months and raid weeks only, in whole numbers, worked out locally from the record.
- **Guild record in the Guild Sync tab**: everything on the statistics window's Guild tab except Group/Self (numbers, averages, status lines, notice and its buttons), under the settings. The options window resizes to fit the open tab.
- **Windows come to the front** when clicked or opened; all OnlyFlasks windows share one layer (the main record window moved up to it).
- **Options window with tabs** (Trading, Appearance, Debug, Data, Guild Sync). The Guild Sync tab holds the guild sync settings (`/of sync options`), `/of sync ...` commands, and backups of the last 10 Guild Information texts.
- Log entries now record the giving character, their guild and whether the trade counted toward the guild.

### Fixed
- Text in Guild Information that only looked like a flask record, such as `[OF]`, `[OF:]` or `[OF:anything]`, could be taken for the record and replaced by it in the middle of the guild text. Only a complete record (begin date and totals) is recognised now; anything else is left exactly as written.
- **Guild Information that reads as empty is never written over** when this guild had text before (a backup or an earlier record): every write, including the import, **Sync now** and Restore, waits until the text has loaded or has stayed empty for a minute. An empty read in that window no longer raises the "record is missing" popup. Writes before Guild Information has loaded at all are refused even when started by hand.
- A write that took longer than 2 minutes to show up in Guild Information was queued again, and if it then showed up, the next write counted those flasks twice. The wait is now 10 minutes, and a write that shows up after that has its flasks taken back out of the queue.
- With Guild Information too full, a writer retried every few seconds and printed "Not enough room" each time. It now warns once and waits until the guild text changes (**Sync now** still tries and reports).
- A character that left the bound guild, lost edit rights or turned guild mode off was still named as the account's writer ("<name> writes for this account"). It now drops itself from the account's writers once it can no longer write, and is added back the next time it syncs with edit rights.
- The flask record ignores entries that aren't trades (e.g. a message written by another build sharing the same saved variables) instead of erroring with "table index is nil"; such entries are moved to `strayLog` on login.

### Changed
- Guild Sync options: the **Bound guild** row has one button, **Unbind** while a guild is bound and **Bind to <guild>** (this character's guild) while none is; the separate Change guild row is gone. The line under it matches the state, and the guild record section no longer repeats the bind button. **Bind to <guild>** buttons are sized to fit a typical 24-character guild name and grow only if the name needs more room.
- **Prefix report lines with 'OnlyFlasks: '** moved to the top of Options › Appearance (border and opacity below it, spaced out), and now also applies to reports printed in your own chat (Self): with it off (the default) those lines are plain; with it on they carry the OnlyFlasks tag. The lifetime statistics report now reads "Lifetime flask statistics (…)" and follows the same setting.
- `OnlyFlasks.lua` is split into modules (Core, Data, Trade, UI_Main, UI_Windows, Events) sharing one namespace. No behavior change from the split itself.
- New per-character saved variable `OnlyFlasksPerCharDB` (guild mode switch).
- **Ask to reset flask record when joining a raid** is now off by default. Installs upgrading from 0.12 have it turned off once; turn it back on in Options › Trading.
- The reset prompt has a **Do not show again** checkbox (turns the option off; turn it back on in Options › Trading).
- The reset prompt never shows while this character has guild mode on with a guild bound; the option is greyed out ("off while guild sync is on") and comes back when guild mode is off or the guild is unbound.
- **Auto-place is on by default.** Installs upgrading from 0.12 have it turned on once; turn it off in Options › Trading or with `/of autoplace`.
- **Over-limit warnings only show in a raid group**: the trade panel's **Over limit** line and the chat warnings (auto-place trinket offer, "is now over the limit") are skipped outside a raid. Clicking a flask button for someone at the limit still explains why nothing was placed.
- **Unbind and rebind confirmations** now show an orange warning that the change applies to every character on the account.
- **Guild mode off hides the guild record**: on a character with guild mode off, the Guild tab shows only the "Guild mode is off" notice with **Turn on guild mode** (no numbers, averages or status rows), the Guild Sync options tab shows only the guild mode checkbox, `/of sync status` says guild mode is off, and the Guild report is not sent. The **Local** tab is available on that character even while a guild is bound.
- A record written by the 0.11 test build is read and upgraded on the next write (its total and began date carry over; month and week start fresh).

## [0.12.1]

### Added
- **Over-limit warning with auto-place**: when auto-place is on and a raider who already has the per-raider limit offers a trinket, a warning prints in chat as soon as the trinket goes in (once per trade), for example `Warning: Tanky already has 2/2 flasks. Shift-click a flask button to give another.` Before, auto-place skipped silently and the warning only appeared when you clicked a flask button.
- **Over limit warning in the trade panel**: in the same case the panel shows `Over limit: already received 2/2.` with `Shift-click a flask to give more.` on a second line at the bottom. The panel grows to fit the text (about 310 px instead of 278) while it is shown, so the warning stays inside the border.

### Changed
- Clicking a flask button for a raider at the limit now uses the same wording and shows their actual count (`2/2`).

### Fixed
- **Trade panel position**: the panel was pinned 30 px inside the trade window's right edge, so it covered part of the trade window and its close button. It now docks 4 px to the right of the trade window's visible edge each time a trade opens: the stock art edge or the close button, whichever is further right, or the skin's backdrop when a UI skin such as ElvUI redraws the trade window. Its top lines up with the trade window's border, and the offset follows the trade window's scale.

## [0.12.0]

### Added
- **Auto-place**: when the raider's first trade item is a confirmed trinket that maps to a flask (saved mapping or tooltip heuristic, no group fallback), that flask is placed into the trade window automatically, topped up to the per-raider limit after counting what they already received and any other flasks in the trade. If the trinket changes to one that maps to a different flask, the old flask is taken back first. A flask you remove by hand is not put back for the rest of that trade. It never clicks **Trade**. Off by default: **Automatically place detected flask into trade window** in the options window, or `/of autoplace`. Logged under the `AUTOPLACE` tag.
- **ON/OFF status** in the record window title, showing whether raid mode is active. Hovering it shows the mode, whether the trade panel is enabled and whether statistics are recorded.
- Flask buttons read **Remove Flask (n)** while flasks are being placed or sit in the trade.
- **Tooltip** on the **Record completed flask transactions** checkbox explains what it does. Hovering the label works as well as the box, and clicking the label toggles it.

### Changed
- **Raid only**: party support was removed. The roster, report channel, group detection and trade panel only act in a raid; a party is treated as ungrouped. The trade scope switches to **Raid** when you join a raid and back to **Ungrouped** when you leave.
- **Statistics** now count only in a raid, rather than following the trade scope setting.
- Flasks a raider hands back are ignored if that raider has not received any flasks from you.
- The per-trade `received` / `returned` chat line was removed; the details stay in the debug log (`REC`).
- **Options window**: the **Show trade panel** button and the **Flasks per raider** control were removed (the scope follows the group automatically; the limit lives in the record window). The options window is 724 px tall.
- **Record window**: the Options, Stats and Debug buttons are narrower, and an empty roster says **Join a raid group.**
- Placement code now reports how many flasks actually landed, so the panel stays in sync.

### Fixed
- **Record window title flicker**: refreshing the window reset the title to plain text for a moment, because the status updater was used before it was declared.
- **Record completed flask transactions** (`/of record`) works again; while it is off, completed trades are not recorded.
- Outside a raid the trade panel stays off even if an older trade scope was saved.
- Removed leftover text that still mentioned party chat in the report button tooltip, the no-channel message and `/of help`.

## [0.11.0]

### Added
- **Border styles**: a **Border style** button in the options window (also `/of border [original|modern|flat]`) cycles the look of every window between **Original** (the dialog border), **Modern (Thin Blizzard)** (a thin gold tooltip edge) and **Flat** (a 1 px gray line). The choice is saved.
- **Matching button styles**: in the **Flat** style the stock button art is hidden and buttons are drawn dark with a 1 px gray edge, a light hover highlight, a darker look while pressed, and a muted look when disabled. **Original** and **Modern (Thin Blizzard)** keep the stock Blizzard buttons and their normal colors, so Modern changes only the window borders. The grayed-out flask buttons in the trade panel stay muted in every style. Close buttons, checkboxes and the opacity slider keep their stock art.
- **Announce marker dropdown in the roster window**: a raid marker dropdown sits to the left of the **Announce to raid** button, on the same row, and shows each marker's icon and name. It replaces the marker picker in the options window. `/of icon <1-8>` keeps it in sync.
- **Flasks provided by in the roster window**: a **Flasks provided by** label and text box below the **Announce to raid** button. Hovering the label shows `Send a thank you to the flask supplier`. It replaces the box in the options window. The raid warning is unchanged and still ends with `Thanks <name>!` when the box is filled in.
- **Footer credit**: small grey text centered at the bottom of the roster window reads `Made for <SoulShatter> on Warmane: Icecrown.`
- **Whisper line in the trade panel tooltip**: the **Show trade panel** tooltip says whether whispers are sent (sent to raiders who offer a non-trinket, off in options, or not sent).
- **Automatic trade scope**: joining a party or raid switches the scope to **Party & Raid**, and leaving the group switches it back to **Ungrouped**. A chat line says when it changes. You can still change it by hand afterward.

### Changed
- **Trade panel modes**: the three modes were reduced to two.
  - **Party & Raid** replaces **Raid Lead / Assist** and the old **Party & Raid**. In a party it activates on any member. In a raid it activates only when you are Raid Leader or assistant. Panel, whispers, records and statistics all follow this rule.
  - **Ungrouped** replaces **Everyone**. The trade panel is hidden and no whispers are sent. Completed flask trades are still added to the record, but **statistics are not counted**.
- **Roster window layout**: the window is 40 px taller (544 px) to fit the marker dropdown, the **Flasks provided by** box and the footer. The **Report** / **Reset** row moved up 12 px.
- **Options window**: the window title is now **OnlyFlasks Options**. **Record completed flask transactions** moved to the top, directly under the **Show trade panel** button. The announce marker picker and the thank-you box were removed (they live in the roster window now), the sections below moved up, and the window is 60 px shorter (756 px).
- **Account-wide data**: all saved data is account-wide (every variable is listed under `SavedVariables`, so everything is stored in `WTF\Account\<ACCOUNT>\SavedVariables\OnlyFlasks.lua`). The record, settings and statistics are shared by every character. `OnlyFlasksCharDB` keeps its old name so existing data carries over. The group-join reset prompt no longer says "this character's", and the README's Data section describes the real file and tables.
- **Default mode** is now **Ungrouped** (it used to be Raid Lead / Assist).
- **Trade panel tooltip** is now split into a **Trade Panel** section (what activates it, and whether whispers are sent) and a **Logging** section (what is recorded and counted), and warns in red when recording is turned off.
- `/of trademode [group|ungrouped]` now sets or cycles between the two modes. The old arguments (`raid`, `party`, `everyone`, `all`, `always`) are still accepted and map to the new modes. `/of grouponly` is still an alias.

### Fixed
- **`CanHandleTrade` error**: opening a trade raised `attempt to call global 'CanHandleTrade' (a nil value)` because the function was local to the trade panel block. It is now declared before that block. The "accept update ... arrived with no trade state" log lines that followed the error no longer appear.

### Migration
- Saved trade modes are converted on first load: `raid`, `raid_lead` and `group` become `group`, `everyone` becomes `ungrouped`, and `always` becomes `ungrouped` if `groupOnly` was off, otherwise `group`. Anything unknown becomes `ungrouped`.
- Record entries made in **Ungrouped** mode carry a no-statistics flag, so handing flasks back later does not subtract from statistics that never counted them. Older entries are unaffected.

## [0.10.9]

### Added
- **Returned flasks**: when a raider hands flasks back in a trade, the addon now notices and takes them out of that raider's record (newest log entries first) and out of the lifetime and day/week/month/year statistics. The trade panel shows a **Returning:** line with icons and counts while it happens, and chat prints a `returned` line (for example `Name returned 1x Flask of Stoneblood  (2 -> 1/2)`). If more came back than the record showed, an orange note says so.
- **Test mode**: `/of test` loads a fake 25-player raid with fake flask counts (in memory only, never saved, gone on `/reload`), and `/of test clear` removes it. A **Test mode** button in the options window does the same. The roster window title shows an orange `TEST DATA` tag while it is loaded, and `/of debug dump` reports it. The Raid button and `/of report raid` would post the fake names to real group chat, so use **Self** while testing.
- **Thank raider option**: a **Thank raider** text box in the options window. When it is filled in, the announce message ends with ` Thanks <name>!`.
- **Debug window toggle**: a **Logging: ON/OFF** button in the debug window.
- **`/of trademode` argument**: `/of trademode [raid|group|everyone]` sets a mode directly. With no argument it still cycles. `/of grouponly` is now an alias for it.

### Changed
- **Trinket hint detection**: the hint is now the first non-empty box on the raider's side of the trade (slots 1-7) instead of only the "will not be traded" slot. A box holding one of your flasks is skipped, because that is a flask being returned. The whisper text, panel text, options label and debug dump were reworded to match. The whisper now reads `Please clear the trade window and put a trinket into the "will not be traded" box to receive your flasks`.
- **Whispers follow the trade scope**: because the trade scope is now checked as soon as a trade opens, raiders are only whispered on trades the **Show trade panel** scope handles. Whisper records are cleared quietly (log only, no chat message) when you join or leave a group.
- **Report format**: reports now post one line per flask, for example `Flask of Endless Rage: Name(2), Name(1)`. When nothing has been handed out yet, that message is printed to you only and is no longer sent to the channel.
- **Backgrounds**: every window now has its own solid black background frame, so UI replacements such as ElvUI can no longer make a window transparent. Windows use the `WHITE8X8` texture instead of the dialog texture, and the opacity slider now sets the alpha of black (it previously set white).
- **Announce message**: the closing `!` after "for your flasks" is now a `.` (a `Thanks <name>!` follows when set).
- **Trade message logging**: only the client's own trade messages (`ERR_TRADE*`) are logged, instead of any system text containing "trade".
- **Roster window**: raider name and count are now separate columns.
- **Options window layout**: the window is 4 px taller (784 px). **Merge now** moved next to the merge checkbox. The saved-override and saved-trinket counts now sit directly above the buttons that open their lists.
- **New-install defaults**: **Prefix report lines with 'OnlyFlasks: '** and **Debug logging** now default to off. Existing saved settings are not affected.
- Reduced raid roster flask icon size (`UI.ROSTER_ICON`) from `22` to `18` in the record window.
- Tightened vertical row spacing in the raid roster section by introducing `UI.ROW_PAD = 2` (down from `+ 4`) across row sizing and vertical layout stepping.
- Nudged the `Flasks per raider` `-`/`+` selector buttons down by `1px` (`y = -190`) to align vertically with the `Flasks per raider:` label (`y = -193`).
- Reduced the main record/roster window width (`logFrame`) from `384` to `324` (`UI.ROW_WIDTH` from `338` to `278`) to eliminate dead space on the right side.
- Tightened horizontal spacing between roster flask icons from `50px` to `44px` so up to 3 flask types fit cleanly without overlapping the scrollbar.
- Re-aligned the top bar buttons (`Options`, `Stats`, `Debug`), widened `On hand` rows to `280px`, and shifted the bottom `Reset` button to `x = 232` to match the narrower window layout.
- Merged the `Trade panel mode` button and `Only handle trades with party/raid members` checkbox into a single 3-state `Show trade panel` button (`Raid Lead / Assist`, `Party & Raid`, `Everyone`) with a descriptive hover tooltip and unified trade logging eligibility.

### Removed
- The **Merge stacks now**, **Open statistics**, **Post report to group** and **Print report to me** buttons from the options window. Use **Merge now**, the **Stats** button, the roster window's report buttons or `/of report` instead.

### Migration
- The old `tradeMode` (`raid` / `always`) and `groupOnly` settings are converted to the new 3-state `tradeMode` on first load, and `groupOnly` is removed. `raid` becomes `raid_lead`. `always` becomes `everyone` if `groupOnly` was off, otherwise `group`.

## [0.10.8]

### Added
- **Announce to raid**: a new **Announce to raid** button at the bottom of the roster window (also `/of announce`) marks you with a raid marker and posts a raid warning asking the raid to trade a trinket to you for flasks (`{marker} Trade a trinket to {marker} <your name> {marker} for your flasks!`).
- **Announce marker option**: an **Announce marker** row in the options window with the 8 raid marker icons to choose from (default skull), also set with `/of icon <1-8>`.
- Announcing is only available to the raid leader or an assistant. If you are not in a raid, or not leader/assist, a warning is printed in your chat frame and nothing is sent.
- **Report prefix option**: a **Prefix report lines with 'OnlyFlasks: '** checkbox in the options window (default on, so reports look the same as before), also toggled with `/of prefix`. When off, the flask report lines are posted without the `OnlyFlasks: ` prefix.

### Changed
- **Window layouts**: the roster window is 28 px taller to fit the new button, and the options window is 30 px taller (754 px) to fit the marker row. The options window is a further 26 px taller (780 px) to fit the report prefix checkbox.

## [0.10.7]

### Added
- **Trinket-only hints**: only a trinket in the "will not be traded" box counts as a flask hint. Any other item is ignored: the trade panel shows "not a trinket, ignored" and the suggestion falls back to the raider's group default. Items with a saved trinket mapping are always accepted.
- **Whisper raiders who offer a non-trinket**: as soon as a non-trinket item is detected in the "will not be traded" box, the raider is whispered `Please put a trinket into the "will not be traded" box to receive your flasks`. It is sent once per raider per raid (the list resets when you join or leave a group) and does not depend on the trade panel mode. An empty box does not trigger a whisper, and if the item is not cached yet the check retries on the next trade update (with the Trade click as a final fallback).
- **Whisper option**: a **Whisper raiders who have no trinket in the 'do not trade' box** checkbox in the options window (default on), also toggled with `/of whisper`. Trades with players outside your group are still ignored while **Only handle trades with party/raid members** is on.
- **Clear whisper records**: a **Clear whisper records** button in the options window and `/of whisper clear` let every raider be whispered again (useful for testing).

### Changed
- **Options window layout**: added a row for the whisper checkbox, so the sections below it moved down and the window is taller (724 px instead of 672 px).

## [0.10.6]

### Added
- **Statistics table**: the statistics window now displays a structured table with dedicated column headers (**Flask**, **Lifetime**, **Day**, **Week**, **Month**, **Year**) and right-aligned counts for each flask type, plus **Group** and **Self** buttons to report lifetime statistics.
- **Trade panel controls**: added a **Do not record this transaction** checkbox on the trade panel and a **Trade panel mode** toggle (`Raid mode` for raid leader/assistants only vs. `Always show`, also via `/of trademode`).
- **Transaction recording & group-join reset options**: added options to toggle global transaction recording (`/of record`) and prompt to reset the character's flask record when joining a party or raid.
- **Collapsible roster groups & icon tooltips**: group headers on the record window can be clicked to collapse/expand (`[-]` / `[+]`), and each raider's received flasks display as individual icons with quantity labels and hover tooltips.

### Changed
- **Options window layout**:
  - Centered all section headers (**Trading**, **Appearance**, **Debug**, **Data**).
  - Moved the **Trade panel mode** button directly underneath the **Trading** header.
  - Placed **Clear group overrides** to the right of **Show group overrides**, and **Clear trinket mappings** to the right of **Show trinket mappings**.
  - Fixed vertical spacing so the **Debug** and **Data** sections no longer overlap.
- **Roster window alignment**: kept group headers centered while left-justifying group member names and counts so they no longer overlap the flask icons.
- **Trade panel layout & count coloring**: moved the **Do not record this transaction** checkbox above the **Group** button, and matched the `Received: X/Y` count colors to the roster window (yellow below limit, green at limit, red over limit).
- **Per-character vs. account-wide storage**: split per-character records, overrides, mappings, and settings (`OnlyFlasksCharDB`) from account-wide statistics (`OnlyFlasksAccountDB`), with automatic one-time migration from `0.10.4` and earlier.

### Removed
- Removed the slash-command help block from the bottom of the options window (available via `/of help`).

## [0.10.4]

### Fixed
- In the roster rows, the flask icons and their counts overlapped each other. Each flask now gets more room (48 px instead of 38 px), and the name column is a little narrower to make space.

## [0.10.3]

### Changed
- The flask icons in the roster rows are larger again (22 px), and they are now real icons that show the flask's tooltip when you hover them (plus how many that raider received). The count sits next to each icon as `x2`.
- The roster list is built from separate rows instead of one block of text. It looks the same apart from the icons.

## [0.10.2]

### Changed
- The flask icons in the main window's roster rows are larger (18 px instead of 14 px).

### Fixed
- The hint line at the top of the list windows was cut off with "..." instead of wrapping. Each hint is now split over two lines so the full text shows.

## [0.10.1]

### Changed
- Each raider's row in the main window now shows the flasks they received as icons with a count (for example the Endless Rage icon and `x2`) instead of the flask names. The chat report still uses the names.

### Fixed
- The hint line at the top of the list windows (saved trinket mappings, group overrides) ran past the right edge of the window. It now wraps inside the window, and the list starts a little lower to make room.

## [0.10.0]

### Added
- Two list windows, opened with `Show trinket mappings` and `Show group overrides` in the options window (or `/of trinkets` and `/of overrides`). Each saved entry is a row with an `x` button to remove it. Trinket rows show the flask each trinket maps to and a tooltip on hover. Override rows show the raider in class color and their group.

### Changed
- The reporting buttons at the bottom of the main window now sit to the right of a "Report" label. The Report button is renamed **Raid** and the Print button is renamed **Self**. Reset stays at the right.
- The Options, Stats and Debug buttons in the main window are wider.

### Removed
- The Opacity button on the main window and its popup. The opacity slider remains in the options window (and `/of opacity <20-100>`).

## [0.9.0]

### Added
- Options window (`Options` button in the main window, or `/of options`) with every configurable setting: only-group trades, group updates from trinkets, auto-combine stacks, learning trinket choices, flasks per raider, background opacity, debug logging, debug level and echo. It also has buttons to clear group overrides, merge stacks, open the statistics and debug windows, reset the record or statistics, post or print the report, and clear saved trinket mappings.
- Background opacity: an `Opacity` button in the main window opens a popup with a slider, the same slider is in the options window, and `/of opacity <20-100>` sets it. It applies to the roster, trade panel, statistics, debug, options and opacity windows, and is saved.
- When a trinket is placed in the "will not be traded" box, the raider's group on the roster updates right away to match the flask it points to (Stoneblood = Tanks, Endless Rage = Melee, Frost Wyrm = Range). Uses the `/of autogroup` setting.

### Changed
- Paladins now default to Melee instead of Range.
- The "Complete: x/x" text was removed from the main window. "Flasks given" stays.
- The main window's buttons moved into a row under the title (Options, Stats, Debug, Opacity), and the window is a little taller.

## [0.8.0]

### Removed
- Auto-accept (the addon clicking Trade for you) and `/of autoaccept`. The game blocks the call, so the feature, and the 0.7.1 retry logic added to fix it, were rolled back. You press Trade yourself again. The log still records any call the game blocks for the addon, under the `BLOCKED` tag.

### Added
- Statistics window (`Stats` button in the main window, or `/of stats`): lifetime totals of flasks given by type, a grand total, and the date counting started. Existing records are counted when you first load this version.
- The record's Reset button does not clear the statistics. They are reset with the `Reset statistics` button in the statistics window or `/of stats reset` (both ask for confirmation).
- The main window title shows the addon version.

### Changed
- The flasks in the main window's On hand section are named Endless Rage, Frost Wyrm and Stoneblood.
- Flask counts in the roster list are colored yellow when the raider has not received the full allotment (including none), green when they have exactly the allotment, and red when they have more than it.
- A second click on a flask button removes the flasks (it still cancels your own accept first, if you had clicked Trade).

## [0.7.1]

### Fixed
- Auto-accept did not take effect: the accept was sent about 0.15 s after the flasks went into the trade, before the server had registered the change, so it was ignored. The first attempt now waits 0.6 s, each attempt is checked for a confirmation from the client, and it retries up to 5 times before telling you to click Trade yourself.

### Added
- The log now records any call the game blocks for the addon (`ADDON_ACTION_BLOCKED` / `ADDON_ACTION_FORBIDDEN`) under the `BLOCKED` tag, and each auto-accept attempt and its outcome under `TRADE`.

## [0.7.0]

### Added
- Auto-accept: after the flasks are loaded into the trade, the addon clicks the trade button for you. It only does this when your side holds exactly the intended flasks, with no other items and no gold. Toggle with `/of autoaccept` (default on).
- Clicking a flask button a second time now unconfirms the trade and then removes the flasks.

### Changed
- The main window lists everyone in your party or raid again (including raiders with no flasks yet), and keeps people who took flasks and have since left. This replaces the 0.6.0 behavior of listing only raiders who had taken flasks. The chat report still lists only raiders who have taken flasks.
- The window refreshes whenever it is opened, and the log notes roster changes.

### Fixed
- The roster did not appear until the first flask was given. It now fills in when you join a group and as players join or leave.

## [0.6.0]

### Added
- A Debug button in the main window's title bar opens the debug log window.

### Changed
- The record window and the chat report list only raiders who have taken flasks. The "still missing" list and the "Everyone has their flasks" line were removed. Group headings show how many raiders took flasks, and the summary reads Raiders / Complete / Flasks given.
- The group "Range/Heal" was renamed "Range" (it still includes Healers).
- Flask names in the chat report and in each raider's row of the main window are now Endless Rage, Frost Wyrm and Stoneblood (they were Rage, Frost and Stone).
- The flask icons in the On hand section are larger (24 px), with larger labels. The main window is wider and taller to fit.

## [0.5.0]

### Changed
- Record window, "On hand": the flasks are now listed vertically, each with its icon and the label Attack Power (Endless Rage), Spell Power (Frost Wyrm) or Stamina (Stoneblood). Hovering a row shows the flask tooltip.
- Group names were shortened: "Melee DPS + Hunters" is now "Melee" (Hunters are still in this group) and "Range DPS + Healers" is now "Range/Heal".
- Trade panel: the flask buttons and the hint line show the exact item link instead of Rage / Frost / Stone.
- Trade panel: the flask that is not selected (not the suggestion and not already in the trade) is grayed out. The `*` marker was removed.

### Fixed
- Trade panel: text and buttons overflowed the panel. The panel is larger and the rows have fixed spacing and sizes.

## [0.4.0]

### Added
- Group-only mode: trades with anyone outside your party or raid are ignored. Toggle with `/of grouponly` (default on).
- The record window shows how many of each flask you have on hand.
- The record window has `-` / `+` buttons for flasks per raider (1 to 20). `/of limit <n>` still works, and `/of stack <n>` is a new alias.
- Report button posts to raid chat if you are the raid leader or an assistant, otherwise to party chat. `/of report group` does the same.
- Print button shows the report in your own chat frame only.
- Trinket detection: stamina as the highest primary stat suggests Flask of Stoneblood, and armor penetration suggests Flask of Endless Rage. These rules run before the older keyword rules.
- Flask buttons now toggle. The first click loads the flasks into the trade window, and a second click takes them back out. While flasks are in the trade, the button reads "Remove ... (xN in trade)".
- Auto-combine: flasks removed from the trade are merged into an existing partial stack, and partial stacks of the same flask are merged after each handled trade. `/of combine` toggles it and `/of combine now` runs it once.

### Changed
- The project was renamed from FlaskTrader335 to OnlyFlasks. The slash commands are now `/of` and `/onlyflasks`, and the saved variable is `OnlyFlasksDB`, so the record and settings from earlier builds do not carry over.
- Shift+Report was removed in favor of the separate Report and Print buttons.
- Stacks that are locked (for example already in the trade) are skipped when placing flasks.
- If the trade already holds a full allotment of one flask, clicking a different flask button shows a message asking you to remove the first.

### Fixed
- Stacks were not being split to the flasks-per-raider size. A partial stack is now split into its own stack in an empty bag slot first, the addon waits for that stack to exist, and only then moves it into the trade. The trade slot is verified afterwards and a warning is shown if the count is wrong. If no bag slot is free, it falls back to splitting straight onto the cursor.
- Clicking a flask button is ignored while the previous click is still being processed.

## [0.3.0]

### Added
- Main Assist is treated as the off-tank and placed in the Tanks group.
- `/of role clear [name]` and `/of clearroles` clear saved group overrides (all, or one raider).
- `/of debug dump` lists the detected Main Tank and Main Assist raiders and any saved group overrides.

### Changed
- Healers and Ranged DPS were merged into one group, "Range DPS + Healers". There are now three groups: Tanks, Melee DPS + Hunters, and Range DPS + Healers.
- Saved overrides from the old layout are migrated automatically. `heal` and `range` are both accepted by `/of role` and map to the new group.

### Fixed
- Main Tank and Main Assist were never detected, because the client returns the role in capital letters and the addon compared against lowercase. Roles are now normalized.

## [0.2.0]

### Added
- Debug logging: a rolling 500-line log kept in the saved variables, with a log window (`/of debug`), levels (error, info, trace), live updates, and a copy-friendly text box.
- `/of debug dump` writes an environment self-check (client build, trade message text, flask item IDs against client names, missing APIs, settings, trade slot contents).
- Lua errors in event handlers, slash commands and flask buttons are caught and logged with a stack trace.

## [0.1.0]

### Added
- Initial release (originally named Flask Dealer, then FlaskTrader335).
- Trade panel beside the trade window showing the raider's name, group, flasks received, the item in the "will not be traded" slot, and one button per flask.
- Flask suggestion from a saved trinket mapping, then the trinket's tooltip text, then the group default.
- Record window with per-group listings, color-coded progress, and totals.
- Reporting to self, raid, party, guild or say, with a "still missing" list.
- A trade is recorded only when "Trade complete." fires, so cancelled trades are not counted.
- Reset archives the previous record (last 10 sessions kept).
- Slash commands: `/of report`, `/of reset`, `/of limit`, `/of role`, `/of trinket`, `/of learn`, `/of autogroup`.
