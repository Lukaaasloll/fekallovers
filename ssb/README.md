# Astra Hub (SSB)

The desktop Hub, mini window and fallback window use the same charcoal panels, lavender accents and star as the in-game Astra menu. Startup shows the star above a bright, gently pulsing Astra name. Skip hides the animation; controls wait for the first account-state response. Reduced-motion settings disable the animations, and hidden windows pause the splash canvas.

## Roblox accounts

Open **Accounts → Add Account**, enter the Roblox username and choose **Save & sign in**.
Sign in and complete any verification on Roblox in Chrome. Check that the signed-in username
matches the card. The Hub cannot verify who signed in. For existing cards, use **⋯ → Sign in to Roblox**.

Each dedicated profile uses a separate Chrome directory under `%LOCALAPPDATA%\Vesper Hub\Chrome`.
You can also assign an existing Chrome profile to one account. Chrome manages the sign-in session.
The Hub stores the username, profile choice, watchdog preference and optional private server link
in `notify.json`. Keep this file private. Hiding a card does not sign out of Chrome.

**Launch** opens the account's private server link, then falls back to the main link if none is set.
Without either link, click **Play** on the Bee Swarm Simulator page. **Launch All** lets you select
offline accounts and opens them three seconds apart. **Stop** cancels the remaining queue.
Opening a page does not guarantee a running game client. Roblox controls simultaneous sessions.
Cards switch to online once Astra reports a heartbeat. Manual launching works with the Discord bot
stopped. Automatic rejoin requires the running bot, watchdog and a private server link.

## Discord and monitoring

`AstraHub.exe` = the bot with a window: Start / Stop, every Roblox account running Astra (online, honey, farm),
per-account watchdog with its own Chrome profile + rejoin, settings and the log. Closing the window keeps it in the
tray. Download: the `ssb-latest` release of this repo. Put `SSB.exe` next to `settings.txt` and `notify.json`
(your old bot folder) - the token stays in `settings.txt` on your PC. The `VesperHub.exe` and `SSB.exe` release assets contain the same build for older updaters.

Multi-account: every account running Astra writes `Pollenix_bridge/heartbeat[_<name>].json` and answers the
bot's fixed commands (`status`, `farm`, `stats`) from `ssb_cmd_<name>.json` - no file bridge needed. In Discord:
`/astra accounts`, `/astra account name:... chrome_profile:... watchdog:...`, and `account:` on status / farm /
stats / rejoin. Rejoin of one account opens the private server link in the Chrome profile signed in to it, so the
other Roblox windows keep running.

StatMonitor samples activity every second and writes ten samples per CSV row. Travel includes the trip to the
hive. Combat includes movement while the combat module controls the character. Other includes idle time,
pauses and unclassified work. Older logs keep their original categories, so use a full hour of new data
before comparing travel percentages. Earnings sum positive changes in the honey balance. Income and spending
within one ten-second interval can offset each other, so these numbers are estimates.
Run `python -m unittest discover` from `ssb/` to test the dashboard and watchdog.

Run from source instead: `pip install -r requirements.txt`, then `python ssb_app.py` (window) or `python bot.py`.
