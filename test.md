# OnlyFlasks

A World of Warcraft **3.3.5a (WotLK)** addon for raid leaders that speeds up handing out raid flasks via trade and keeps a record of who received what.

Built for guild raids where raiders trade the leader a trinket (placed in the "will not be traded" slot) to signal which flask they want.

## Table of Contents

- [Features](#features)
- [Screenshots](#screenshots)
- [Flasks](#flasks)
- [Installation](#installation)
- [Usage](#usage)
  - [Suggestion logic](#suggestion-logic)
  - [Groups](#groups)
- [Slash commands](#slash-commands)
- [Data](#data)
- [Troubleshooting and debug log](#troubleshooting-and-debug-log)
  - [Log format](#log-format)
  - [Common problems the log helps with](#common-problems-the-log-helps-with)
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
- **Announce to raid**: the **Announce to raid** button in the record window (or `/of announce`) marks you with a raid marker and posts a raid warning asking the raid to trade a trinket to you for flasks, ending with `Thanks <name>!` if you fill in **Thank raider** in the options window. Raid leader or assist only (you get a chat warning otherwise). Pick the marker in the options window or with `/of icon <1-8>` (default skull).
- **One-click loading**: clicking a flask button places the remaining amount (default 2) into your side of the trade. Clicking the same button again takes those flasks back out (the button reads `Remove <item> xN` while they are in the trade).
- **Auto split / combine**: the exact number of flasks (your flasks-per-raider setting) is split off the smallest stack that covers it into its own stack in an empty bag slot, then placed in the trade. The trade slot is checked afterwards and a warning is shown if the count is wrong. Flasks taken back out of the trade are merged into your existing stack, and partial stacks of the same flask are merged after each trade (toggle with `/of combine`).
- **Accurate record**: a trade is logged only when "Trade complete." fires (unless recording is disabled globally or skipped via the trade panel checkbox), so cancelled trades are never counted.
- **Returned flasks**: when a raider hands flasks back in a trade, they are taken out of that raider's record (newest entries first) and subtracted from the statistics. Chat shows a `returned` line, and a note appears if more came back than the record showed.
- **Record window** (`/of`): draggable, lists everyone in your party or raid by group (with collapsible `[+]` / `[-]` group headers, centered group names, and left-justified raider rows with separate name and count columns and hoverable flask icons), filled in automatically when you join a group and as players join or leave. Shows how many flasks each raider has received (yellow = not all received yet, green = the full allotment, red = more than the allotment), total flasks given, how many of each flask you have on hand (with icons), and `-` / `+` buttons to set how many flasks each raider receives (1 to 20, default 2). The title shows the addon version, plus an orange `TEST DATA` tag while test data is loaded.
- **Group-join reset prompt**: when joining a party or raid, optionally prompts to reset the character's flask record while preserving account-wide statistics.
- **Options window** (`Options` button or `/of options`): organized under centered section headers (**Trading**, **Appearance**, **Debug**, **Data**) with the **Show trade panel** scope button (hover it for what it does to the panel, whispers and logging), checkboxes (including the whisper option and a **Merge now** button next to stack merging), the announce marker picker, a **Thank raider** box, flasks per raider, the **Border style** button, background opacity slider, debug settings with a **Test mode** button, paired **Show** / **Clear** buttons for group overrides and trinket mappings, statistics and record resets, and clearing whisper records.
- **Trinket mappings and group overrides lists** (`Show trinket mappings` / `Show group overrides` in the options window, or `/of trinkets` and `/of overrides`): each saved entry in a list with an `x` button to remove it. Hover a trinket for its tooltip.
- **Border styles**: the **Border style** button in the options window (or `/of border [original|modern|flat]`) cycles every window between **Original** (the dialog border), **Modern (Thin Blizzard)** (a thin gold tooltip edge) and **Flat** (a 1 px gray line). Buttons follow the same style: in **Modern** and **Flat** they are drawn as dark buttons with a matching edge, a hover highlight, a darker pressed state and a muted disabled state; **Original** keeps the stock Blizzard buttons. Close buttons, checkboxes and the opacity slider keep their stock art. If a UI replacement such as ElvUI skins the addon's buttons, whichever skin is applied last wins. The choice is saved.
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

## Flasks

| Key | Flask | Item ID |
|-----|-------|---------|
| `rage` | Flask of Endless Rage | 46377 |
| `frost` | Flask of the Frost Wyrm | 46376 |
| `stone` | Flask of Stoneblood | 46379 |

## Installation

1. Download this repository (Code → Download ZIP) or the release zip.
2. Copy the **`OnlyFlasks`** folder into: