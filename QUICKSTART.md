# OnlyFlasks Quickstart

## Install

1. Extract the `OnlyFlasks` folder into `World of Warcraft\Interface\AddOns\`.
2. Restart the game client (not `/reload`), and check that OnlyFlasks is enabled on the AddOns screen.

Upgrading: delete the old `OnlyFlasks` folder first. Your saved data carries over.

## Hand out flasks

1. Be raid leader or assistant in a raid, with flasks in your bags.
2. Type `/of` and click **Announce to raid**. Raiders trade you and put their trinket in the "will not be traded" slot.
3. The OnlyFlasks panel opens next to the trade window and loads the right flask for that trinket. If it doesn't, click a flask button.
4. Click **Trade**. The trade is recorded, and flasks handed back are taken off the record.

The default is 2 flasks per raider (`/of limit <n>`). To give more than the limit, Shift-click a flask button.

## Share statistics with your guild (optional)

The guild total, month and raid week are kept in one line at the end of the guild's **Guild Information**.

**Officer (can edit Guild Information):**
1. `/of stats`, open the **Guild** tab, click **Turn on guild mode**, then confirm **Bind**.
2. When asked, click **Start record...**, check the numbers and click **Write to Guild Info**.
3. That's it: your raid trades are written automatically (every 2 minutes at most).

**Other characters on the same account:** turn on guild mode (`/of sync on`). Their trades are queued and written the next time the officer character logs in.

Each account needs one character that can edit Guild Information. Without one, trades only count locally.

## Useful commands

| Command | What it does |
|---|---|
| `/of` | Record window |
| `/of stats` | Statistics |
| `/of options` | Options |
| `/of report raid` | Post the flask report to raid chat |
| `/of sync status` | Guild sync status |
| `/of help` | All commands |

## Something wrong?

Turn on the log with `/of debug on`, reproduce the problem, then open `/of debug` and copy the text into your report.

More detail is in the [README](README.md).
