# Changelog

All notable changes to OnlyFlasks are listed here, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/).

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
