# SSB - Screen Share Bot (Discord) for Pollenix

`SSB.exe` = the bot with a window: Start / Stop, every Roblox account running Pollenix (online, honey, farm),
per-account watchdog with its own Chrome profile + rejoin, settings and the log. Closing the window keeps it in the
tray. Download: the `ssb-latest` release of this repo. Put `SSB.exe` next to `settings.txt` and `notify.json`
(your old bot folder) - the token stays in `settings.txt` on your PC.

Multi-account: every account running Pollenix writes `Pollenix_bridge/heartbeat[_<name>].json` and answers the
bot's fixed commands (`status`, `farm`, `stats`) from `ssb_cmd_<name>.json` - no file bridge needed. In Discord:
`/pollenix accounts`, `/pollenix account name:... chrome_profile:... watchdog:...`, and `account:` on status / farm /
stats / rejoin. Rejoin of one account opens the private server link in the Chrome profile signed in to it, so the
other Roblox windows keep running.

StatMonitor samples activity every second and writes ten samples per CSV row. Travel includes the trip to the
hive. Combat includes movement while the combat module controls the character. Other includes idle time,
pauses and unclassified work. Older logs keep their original categories, so use a full hour of new data
before comparing travel percentages. Earnings sum positive changes in the honey balance. Income and spending
within one ten-second interval can offset each other, so these numbers are estimates.
Run `python -m unittest discover` from `ssb/` to test the dashboard and watchdog.

Run from source instead: `pip install -r requirements.txt`, then `python ssb_app.py` (window) or `python bot.py`.
