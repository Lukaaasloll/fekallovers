"""
SSB - Screen Share Bot for Discord.

Live screen view:
  /screen [monitor]                 one screenshot
  /live [interval] [monitor]        live-updating screenshot message
  /stop                             stop the live view
  /monitors                         list monitors

Notifications (posted in your alert channel with an @mention, or DMs if none is set):
  /watch start [interval] [sensitivity] [changes] [monitor]
                                    alert on screen changes + keywords on screen
  /watch stop
  /keyword add|remove|list          words to look for on your screen
  /notify events on|off             bot online/offline, live start/stop, strangers using commands
  /notify joins on|off              people joining/leaving the server
  /notify channel #channel          toggle alerts for new messages in a channel
  /notify here                      post alerts in this channel
  /notify dm                        send alerts as DMs instead
  /notify status                    show all notification settings
  /notify test                      send a test DM

Astra (Roblox macro) control, through its file bridge:
  /astra status|farm|legit|retry|lobby|start|yes|missions
  "Are you still playing?" alerts with a YES button you tap yourself

Only the owner (OWNER_ID) can use any command.
"""

import asyncio
import io
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path
from typing import Literal
from urllib.parse import parse_qs, urlsplit

import discord
import mss
from discord import app_commands
from dotenv import load_dotenv
from PIL import Image, ImageChops

import cleanlaunch
import robloxwatch
import statmonitor

# ---------------------------------------------------------------- settings
# next to AstraHub.exe when packaged (PyInstaller unpacks the code to a temp folder), else next to bot.py
HERE = Path(sys.executable).resolve().parent if getattr(sys, "frozen", False) else Path(__file__).resolve().parent
load_dotenv(HERE / "settings.txt")
load_dotenv(HERE / ".env")

TOKEN = os.getenv("DISCORD_TOKEN", "").strip()
OWNER_ID = int(os.getenv("OWNER_ID", "0") or 0)
GUILD_ID = os.getenv("GUILD_ID", "").strip()
MAX_WIDTH = int(os.getenv("MAX_WIDTH", "1600"))
JPEG_QUALITY = int(os.getenv("JPEG_QUALITY", "70"))
MAX_LIVE_MINUTES = int(os.getenv("MAX_LIVE_MINUTES", "60"))
CHANGE_COOLDOWN = int(os.getenv("CHANGE_COOLDOWN", "30"))      # seconds between screen-change DMs
CHANNEL_COOLDOWN = int(os.getenv("CHANNEL_COOLDOWN", "15"))    # seconds between DMs per channel
MIN_INTERVAL = 2.0

# Astra bridge folder (Synapse Z workspace). Astra runs every .lua file that appears there.
POLLENIX_BRIDGE = Path(os.path.expandvars(os.getenv(
    "ASTRA_BRIDGE", os.getenv("POLLENIX_BRIDGE", r"%LOCALAPPDATA%\Synapse Z\workspace\Pollenix_bridge"))))

SENSITIVITY = {"high": 0.01, "medium": 0.04, "low": 0.12}  # share of pixels that must change

CONFIG_PATH = HERE / "notify.json"
DEFAULT_CONFIG = {"events": True, "joins": True, "channels": [], "keywords": [], "alert_channel": None,
                  "pollenix_missions": "fails", "watchdog": False, "watchdog_minutes": 4, "private_link": "",
                  "statmonitor": True, "accounts": {}}
# accounts: { "<Roblox name>": { "watch": true, "chrome_profile": "Profile 1", "link": "" } } - per account: alert when
# it stops answering, and rejoin it by opening the private server link in the Chrome profile signed in to it


def load_config() -> dict:
    cfg = dict(DEFAULT_CONFIG)
    try:
        cfg.update(json.loads(CONFIG_PATH.read_text(encoding="utf-8")))
    except FileNotFoundError:
        pass
    except Exception as e:
        print("Couldn't read notify.json, using defaults:", e)
    return cfg


def save_config(cfg: dict) -> None:
    CONFIG_PATH.write_text(json.dumps(cfg, indent=2, ensure_ascii=False), encoding="utf-8")


# ---------------------------------------------------------------- screen capture
_MSS = getattr(mss, "MSS", None) or mss.mss   # newer mss renamed mss.mss -> mss.MSS

def grab_raw(monitor: int = 1) -> Image.Image:
    """Full-resolution capture of one monitor (0 = all monitors)."""
    with _MSS() as sct:
        mons = sct.monitors
        if monitor < 0 or monitor >= len(mons):
            monitor = 1
        shot = sct.grab(mons[monitor])
    return Image.frombytes("RGB", shot.size, shot.bgra, "raw", "BGRX")


def to_jpeg(img: Image.Image) -> io.BytesIO:
    if img.width > MAX_WIDTH:
        img = img.resize((MAX_WIDTH, int(img.height * MAX_WIDTH / img.width)), Image.LANCZOS)
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=JPEG_QUALITY, optimize=True)
    buf.seek(0)
    return buf


def grab_screen(monitor: int = 1) -> io.BytesIO:
    return to_jpeg(grab_raw(monitor))


def list_monitors() -> list[str]:
    with _MSS() as sct:
        return [
            f"`{i}` — {'all monitors' if i == 0 else f'monitor {i}'}: {m['width']}x{m['height']}"
            for i, m in enumerate(sct.monitors)
        ]


def small_gray(img: Image.Image) -> Image.Image:
    return img.convert("L").resize((160, 90))


def changed_fraction(a: Image.Image, b: Image.Image) -> float:
    diff = ImageChops.difference(a, b).point(lambda p: 255 if p > 30 else 0)
    return diff.histogram()[255] / (a.width * a.height)


# ---------------------------------------------------------------- on-screen text (Windows OCR)
try:
    from winrt.windows.graphics.imaging import BitmapPixelFormat, SoftwareBitmap
    from winrt.windows.media.ocr import OcrEngine
    from winrt.windows.storage.streams import DataWriter
    OCR_AVAILABLE = True
except Exception as _e:  # not Windows, or winrt packages missing
    OCR_AVAILABLE = False
    print("On-screen text reading unavailable:", _e)


def read_text(img: Image.Image) -> str:
    """Read all text on the image with the Windows built-in OCR (runs in a worker thread)."""
    max_dim = OcrEngine.max_image_dimension
    if max(img.size) > max_dim:
        scale = max_dim / max(img.size)
        img = img.resize((int(img.width * scale), int(img.height * scale)), Image.LANCZOS)
    rgba = img.convert("RGBA")

    async def run() -> str:
        engine = OcrEngine.try_create_from_user_profile_languages()
        if engine is None:
            raise RuntimeError("No OCR language installed in Windows")
        writer = DataWriter()
        writer.write_bytes(rgba.tobytes())
        bitmap = SoftwareBitmap.create_copy_from_buffer(
            writer.detach_buffer(), BitmapPixelFormat.RGBA8, rgba.width, rgba.height)
        result = await engine.recognize_async(bitmap)
        return " ".join(line.text for line in result.lines)

    return asyncio.run(run())


def norm(text: str) -> str:
    return " ".join(text.casefold().split())


# ---------------------------------------------------------------- bot
class ScreenBot(discord.Client):
    def __init__(self):
        intents = discord.Intents.default()
        intents.members = True            # join/leave alerts
        intents.message_content = True    # message text in channel alerts
        super().__init__(intents=intents)
        self.tree = app_commands.CommandTree(self)
        self.cfg = load_config()
        self.owner_user: discord.User | None = None
        self.announced_online = False

        self.live_task: asyncio.Task | None = None
        self.live_stop = asyncio.Event()
        self.watch_task: asyncio.Task | None = None
        self.watch_stop = asyncio.Event()

        self.channel_last_dm: dict[int, float] = {}
        self.channel_skipped: dict[int, int] = {}

    # --- helpers
    async def setup_hook(self):
        if GUILD_ID:
            guild = discord.Object(id=int(GUILD_ID))
            self.tree.copy_global_to(guild=guild)
            await self.tree.sync(guild=guild)
        else:
            await self.tree.sync()

    async def dm(self, content: str, image: io.BytesIO | None = None, ping: bool = True):
        """Post an alert in the alert channel (pinging the owner), or DM the owner. Never raises."""
        cid = self.cfg.get("alert_channel")
        if cid:
            try:
                channel = self.get_channel(cid) or await self.fetch_channel(cid)
                if image:
                    image.seek(0)
                file = discord.File(image, "screen.jpg") if image else None
                await channel.send(content=(f"<@{OWNER_ID}> {content}" if ping else content)[:2000], file=file,
                                   allowed_mentions=discord.AllowedMentions(users=True, everyone=False, roles=False))
                return
            except Exception as e:
                print("Couldn't post in the alert channel, sending a DM instead:", repr(e))
        try:
            if self.owner_user is None:
                self.owner_user = await self.fetch_user(OWNER_ID)
            if image:
                image.seek(0)
            file = discord.File(image, "screen.jpg") if image else None
            await self.owner_user.send(content=content[:2000], file=file)
        except Exception as e:
            print("Couldn't DM you (are DMs from server members allowed?):", repr(e))

    async def event(self, content: str):
        if self.cfg.get("events", True):
            await self.dm(content)

    def save(self):
        save_config(self.cfg)

    @property
    def is_live(self):
        return self.live_task is not None and not self.live_task.done()

    @property
    def is_watching(self):
        return self.watch_task is not None and not self.watch_task.done()

    # --- lifecycle
    async def on_ready(self):
        print(f"Logged in as {self.user} - ready.")
        if not getattr(self, "pollenix_task", None):
            self.pollenix_task = asyncio.create_task(pollenix_event_loop())
            self.watchdog_task = asyncio.create_task(watchdog_loop())
            self.account_task = asyncio.create_task(account_watch_loop())
            self.roblox_task = asyncio.create_task(roblox_watch_loop())
            self.statmonitor_task = asyncio.create_task(statmonitor_loop())
        if not self.announced_online:
            self.announced_online = True
            await self.event("🟢 **SSB is online.** Use `/watch start` to get screen alerts.")

    async def close(self):
        if self.is_ready():
            try:
                await asyncio.wait_for(self.event("🔴 **SSB is going offline.**"), timeout=3)
            except Exception:
                pass
        await super().close()

    # --- server activity
    async def on_member_join(self, member: discord.Member):
        if self.cfg.get("joins", True) and (not GUILD_ID or member.guild.id == int(GUILD_ID)):
            await self.dm(f"👋 **{member}** joined **{member.guild.name}**.")

    async def on_member_remove(self, member: discord.Member):
        if self.cfg.get("joins", True) and (not GUILD_ID or member.guild.id == int(GUILD_ID)):
            await self.dm(f"🚪 **{member}** left **{member.guild.name}**.")

    async def on_message(self, msg: discord.Message):
        if msg.channel.id not in self.cfg.get("channels", []):
            return
        if msg.author.id in (OWNER_ID, self.user.id):
            return
        cid = msg.channel.id
        now = time.monotonic()
        if now - self.channel_last_dm.get(cid, 0) < CHANNEL_COOLDOWN:
            self.channel_skipped[cid] = self.channel_skipped.get(cid, 0) + 1
            return
        skipped = self.channel_skipped.pop(cid, 0)
        self.channel_last_dm[cid] = now

        parts = []
        if msg.content:
            parts.append(msg.content)
        for e in msg.embeds[:2]:
            bits = [x for x in (e.title, e.description) if x]
            bits += [f"{f.name}: {f.value}" for f in e.fields[:8]]
            if bits:
                parts.append("\n".join(bits))
        if msg.attachments:
            parts.append(f"📎 {len(msg.attachments)} attachment(s)")
        body = "\n".join(parts).strip() or "(no text)"
        extra = f"\n_(+{skipped} more messages there since the last alert)_" if skipped else ""
        await self.dm(f"📨 **{msg.author.display_name}** in **#{msg.channel.name}**:\n"
                      f"{body[:1500]}\n{msg.jump_url}{extra}")

    # --- live view
    async def live_loop(self, message: discord.Message, interval: float, monitor: int):
        deadline = time.monotonic() + MAX_LIVE_MINUTES * 60
        reason = f"time limit ({MAX_LIVE_MINUTES} min) reached"
        try:
            while time.monotonic() < deadline:
                try:
                    await asyncio.wait_for(self.live_stop.wait(), timeout=interval)
                    reason = "stopped with /stop"
                    break
                except asyncio.TimeoutError:
                    pass
                buf = await asyncio.to_thread(grab_screen, monitor)
                now = discord.utils.format_dt(discord.utils.utcnow(), "T")
                await message.edit(content=f"🔴 **LIVE** — last update {now}",
                                   attachments=[discord.File(buf, "screen.jpg")])
        except discord.NotFound:
            reason = "the live message was deleted"
        except Exception as e:
            reason = f"error: {e}"
            print("Live loop error:", repr(e))
        finally:
            try:
                await message.edit(content=f"⏹️ Stream ended ({reason}).")
            except Exception:
                pass
            await self.event(f"⏹️ Live view ended ({reason}).")

    # --- watch mode
    async def watch_loop(self, interval: float, threshold: float, changes: bool, monitor: int):
        prev = None
        last_change_alert = 0.0
        present = {}            # keyword -> currently on screen?
        ocr_failed = False
        try:
            while True:
                try:
                    await asyncio.wait_for(self.watch_stop.wait(), timeout=interval)
                    break
                except asyncio.TimeoutError:
                    pass

                img = await asyncio.to_thread(grab_raw, monitor)

                # 1) big screen changes
                if changes:
                    small = small_gray(img)
                    if prev is not None:
                        frac = changed_fraction(prev, small)
                        now = time.monotonic()
                        if frac >= threshold and now - last_change_alert >= CHANGE_COOLDOWN:
                            last_change_alert = now
                            await self.dm(f"🖥️ **Your screen changed** ({frac:.0%} different).",
                                          await asyncio.to_thread(to_jpeg, img))
                    prev = small

                # 2) keywords on screen
                keywords = self.cfg.get("keywords", [])
                if keywords and OCR_AVAILABLE and not ocr_failed:
                    try:
                        text = norm(await asyncio.to_thread(read_text, img))
                    except Exception as e:
                        ocr_failed = True
                        await self.dm(f"⚠️ Couldn't read text on screen, keyword alerts paused: {e}")
                        continue
                    hits = []
                    for kw in keywords:
                        on_screen = norm(kw) in text
                        if on_screen and not present.get(kw):
                            hits.append(kw)
                        present[kw] = on_screen
                    if hits:
                        words = ", ".join(f"**{h}**" for h in hits)
                        await self.dm(f"🔎 Spotted {words} on your screen.",
                                      await asyncio.to_thread(to_jpeg, img))
        except Exception as e:
            print("Watch loop error:", repr(e))
            await self.dm(f"⚠️ Screen watch stopped because of an error: {e}")


bot = ScreenBot()


# ---------------------------------------------------------------- permissions & errors
def owner_only():
    async def predicate(interaction: discord.Interaction) -> bool:
        return interaction.user.id == OWNER_ID
    return app_commands.check(predicate)


@bot.tree.error
async def on_app_command_error(interaction: discord.Interaction, error):
    if isinstance(error, app_commands.CheckFailure):
        msg = "⛔ Only the bot owner can use this."
        name = interaction.command.qualified_name if interaction.command else "a command"
        where = f"#{interaction.channel.name}" if getattr(interaction.channel, "name", None) else "DMs"
        await bot.event(f"⚠️ **{interaction.user}** tried to use `/{name}` in {where}.")
    else:
        msg = f"⚠️ Something went wrong: {error}"
        print("Command error:", repr(error))
    if interaction.response.is_done():
        await interaction.followup.send(msg, ephemeral=True)
    else:
        await interaction.response.send_message(msg, ephemeral=True)


def on_off(v: bool) -> str:
    return "on ✅" if v else "off ❌"


# ---------------------------------------------------------------- live view commands
@bot.tree.command(name="screen", description="Post one screenshot of my screen")
@app_commands.describe(monitor="Which monitor (1 = main, 0 = all). See /monitors")
@owner_only()
async def screen(interaction: discord.Interaction, monitor: int = 1):
    await interaction.response.defer(thinking=True)
    buf = await asyncio.to_thread(grab_screen, monitor)
    await interaction.followup.send(file=discord.File(buf, "screen.jpg"))


@bot.tree.command(name="live", description="Start a live-updating view of my screen")
@app_commands.describe(interval="Seconds between updates (minimum 2, default 3)",
                       monitor="Which monitor (1 = main, 0 = all). See /monitors")
@owner_only()
async def live(interaction: discord.Interaction, interval: float = 3.0, monitor: int = 1):
    if bot.is_live:
        await interaction.response.send_message("Already live — use /stop first.", ephemeral=True)
        return
    interval = max(MIN_INTERVAL, interval)
    await interaction.response.send_message(
        f"Going live every {interval:g}s on monitor {monitor}. Use /stop to end.", ephemeral=True)
    buf = await asyncio.to_thread(grab_screen, monitor)
    message = await interaction.channel.send("🔴 **LIVE** — starting…", file=discord.File(buf, "screen.jpg"))
    bot.live_stop.clear()
    bot.live_task = asyncio.create_task(bot.live_loop(message, interval, monitor))
    await bot.event(f"🔴 Live view started in **#{getattr(interaction.channel, 'name', '?')}**.")


@bot.tree.command(name="stop", description="Stop the live screen view")
@owner_only()
async def stop(interaction: discord.Interaction):
    if not bot.is_live:
        await interaction.response.send_message("Not live right now.", ephemeral=True)
        return
    bot.live_stop.set()
    await interaction.response.send_message("Stopping…", ephemeral=True)


@bot.tree.command(name="monitors", description="List my monitors")
@owner_only()
async def monitors(interaction: discord.Interaction):
    lines = await asyncio.to_thread(list_monitors)
    await interaction.response.send_message("\n".join(lines), ephemeral=True)


# ---------------------------------------------------------------- /watch
watch_group = app_commands.Group(name="watch", description="Alert me when my screen changes or a keyword shows up")


@watch_group.command(name="start", description="Start watching my screen and alert me about changes")
@app_commands.describe(
    interval="Seconds between checks (minimum 2, default 3)",
    sensitivity="How big a change triggers an alert (default medium)",
    changes="Alert on screen changes (turn off to only look for keywords)",
    monitor="Which monitor (1 = main, 0 = all)",
)
@owner_only()
async def watch_start(interaction: discord.Interaction, interval: float = 3.0,
                      sensitivity: Literal["low", "medium", "high"] = "medium",
                      changes: bool = True, monitor: int = 1):
    if bot.is_watching:
        await interaction.response.send_message("Already watching — use `/watch stop` first.", ephemeral=True)
        return
    interval = max(MIN_INTERVAL, interval)
    keywords = bot.cfg.get("keywords", [])
    if not changes and not keywords:
        await interaction.response.send_message(
            "Nothing to watch: screen changes are off and there are no keywords. Add one with `/keyword add`.",
            ephemeral=True)
        return
    bot.watch_stop.clear()
    bot.watch_task = asyncio.create_task(
        bot.watch_loop(interval, SENSITIVITY[sensitivity], changes, monitor))
    what = []
    if changes:
        what.append(f"screen changes ({sensitivity} sensitivity)")
    if keywords:
        what.append("keywords: " + ", ".join(f"`{k}`" for k in keywords) +
                    ("" if OCR_AVAILABLE else " ⚠️ text reading isn't available on this PC"))
    await interaction.response.send_message(
        f"👀 Watching monitor {monitor} every {interval:g}s for " + " and ".join(what) +
        ". You'll get alerts. Stop with `/watch stop`.", ephemeral=True)


@watch_group.command(name="stop", description="Stop watching my screen")
@owner_only()
async def watch_stop(interaction: discord.Interaction):
    if not bot.is_watching:
        await interaction.response.send_message("Not watching right now.", ephemeral=True)
        return
    bot.watch_stop.set()
    await interaction.response.send_message("👀 Screen watch stopped.", ephemeral=True)


bot.tree.add_command(watch_group)


# ---------------------------------------------------------------- /keyword
keyword_group = app_commands.Group(name="keyword", description="Words to look for on my screen during /watch")


async def keyword_autocomplete(interaction: discord.Interaction, current: str):
    return [app_commands.Choice(name=k, value=k)
            for k in bot.cfg.get("keywords", []) if current.casefold() in k.casefold()][:25]


@keyword_group.command(name="add", description="Alert me when this text appears on my screen")
@app_commands.describe(text="Text to look for (not case-sensitive)")
@owner_only()
async def keyword_add(interaction: discord.Interaction, text: str):
    text = text.strip()
    kws = bot.cfg.setdefault("keywords", [])
    if any(norm(k) == norm(text) for k in kws):
        await interaction.response.send_message(f"`{text}` is already on the list.", ephemeral=True)
        return
    kws.append(text)
    bot.save()
    note = "" if bot.is_watching else " It's checked while `/watch start` is running."
    if not OCR_AVAILABLE:
        note += " ⚠️ Text reading isn't available on this PC, so keywords won't work."
    await interaction.response.send_message(f"Added `{text}`.{note}", ephemeral=True)


@keyword_group.command(name="remove", description="Stop looking for this text")
@app_commands.autocomplete(text=keyword_autocomplete)
@owner_only()
async def keyword_remove(interaction: discord.Interaction, text: str):
    kws = bot.cfg.get("keywords", [])
    keep = [k for k in kws if norm(k) != norm(text)]
    if len(keep) == len(kws):
        await interaction.response.send_message(f"`{text}` isn't on the list.", ephemeral=True)
        return
    bot.cfg["keywords"] = keep
    bot.save()
    await interaction.response.send_message(f"Removed `{text}`.", ephemeral=True)


@keyword_group.command(name="list", description="Show the words I'm looking for")
@owner_only()
async def keyword_list(interaction: discord.Interaction):
    kws = bot.cfg.get("keywords", [])
    text = "\n".join(f"• `{k}`" for k in kws) if kws else "No keywords yet. Add one with `/keyword add`."
    await interaction.response.send_message(text, ephemeral=True)


bot.tree.add_command(keyword_group)


# ---------------------------------------------------------------- /notify
notify_group = app_commands.Group(name="notify", description="Choose what SSB alerts you about and where")


@notify_group.command(name="events", description="Alert me about bot events (online/offline, live view, strangers using commands)")
@owner_only()
async def notify_events(interaction: discord.Interaction, enabled: bool):
    bot.cfg["events"] = enabled
    bot.save()
    await interaction.response.send_message(f"Bot event alerts: {on_off(enabled)}", ephemeral=True)


@notify_group.command(name="joins", description="Alert me when people join or leave the server")
@owner_only()
async def notify_joins(interaction: discord.Interaction, enabled: bool):
    bot.cfg["joins"] = enabled
    bot.save()
    await interaction.response.send_message(f"Join/leave alerts: {on_off(enabled)}", ephemeral=True)


@notify_group.command(name="channel", description="Turn new-message alerts for a channel on or off")
@app_commands.describe(channel="The channel to toggle")
@owner_only()
async def notify_channel(interaction: discord.Interaction, channel: discord.TextChannel):
    chans = bot.cfg.setdefault("channels", [])
    if channel.id in chans:
        chans.remove(channel.id)
        state = "off ❌"
    else:
        chans.append(channel.id)
        state = "on ✅"
    bot.save()
    await interaction.response.send_message(
        f"New-message alerts for {channel.mention}: {state}\n"
        f"(Busy channels send at most one alert every {CHANNEL_COOLDOWN}s.)", ephemeral=True)


@notify_group.command(name="status", description="Show what SSB alerts me about and where")
@owner_only()
async def notify_status(interaction: discord.Interaction):
    c = bot.cfg
    chans = ", ".join(f"<#{cid}>" for cid in c.get("channels", [])) or "none"
    kws = ", ".join(f"`{k}`" for k in c.get("keywords", [])) or "none"
    await interaction.response.send_message(
        f"**Notification settings**\n"
        f"• Alerts go to: {('<#' + str(c['alert_channel']) + '>') if c.get('alert_channel') else 'your DMs'}\n"
        f"• Bot events: {on_off(c.get('events', True))}\n"
        f"• Joins/leaves: {on_off(c.get('joins', True))}\n"
        f"• Message alerts in: {chans}\n"
        f"• Keywords: {kws}\n"
        f"• Screen watch: {'running 👀' if bot.is_watching else 'off'}\n"
        f"• Live view: {'running 🔴' if bot.is_live else 'off'}",
        ephemeral=True)


@notify_group.command(name="here", description="Post my alerts in this channel")
@owner_only()
async def notify_here(interaction: discord.Interaction):
    bot.cfg["alert_channel"] = interaction.channel.id
    bot.save()
    await interaction.response.send_message(
        f"🔔 Alerts will be posted in {interaction.channel.mention} and @mention you.", ephemeral=True)


@notify_group.command(name="dm", description="Send my alerts as private DMs instead of a channel")
@owner_only()
async def notify_dm(interaction: discord.Interaction):
    bot.cfg["alert_channel"] = None
    bot.save()
    await interaction.response.send_message("🔔 Alerts will be sent to your DMs.", ephemeral=True)


@notify_group.command(name="test", description="Send me a test alert")
@owner_only()
async def notify_test(interaction: discord.Interaction):
    await interaction.response.send_message("Sending a test alert…", ephemeral=True)
    await bot.dm("✅ Test notification from SSB — alerts are working.")


bot.tree.add_command(notify_group)



# ---------------------------------------------------------------- Astra (Roblox macro) control
# The bot never sends code from Discord: every command maps to one fixed job that calls AstraSSB.handle(cmd, arg)
# inside the game, and only you (OWNER_ID) can run them.
JOB_TEMPLATE = """
local HS = game:GetService("HttpService")
local api = getgenv().AstraSSB or getgenv().PollenixSSB
local res
if not api then
    res = {{ ok = false, text = "Astra isn't loaded in this game" }}
else
    local ok, r = pcall(api.handle, "{cmd}", {arg})
    res = ok and r or {{ ok = false, text = "error: " .. tostring(r) }}
    res.game = res.game or api.game
end
writefile("Pollenix_bridge/{result}", HS:JSONEncode(res))
"""


# ---------------------------------------------------------------- accounts
# Every account running Astra writes Pollenix_bridge/heartbeat[_<name>].json every 20 s (with its name) and
# answers commands dropped in ssb_cmd_<name>.json (fixed commands only, no code) - no file bridge needed.
def accounts() -> list[dict]:
    """Every account that ever wrote a heartbeat, newest first: name, age (s), honey, farm, disconnected."""
    out = []
    if not POLLENIX_BRIDGE.is_dir():
        return out
    now = time.time()
    for p in POLLENIX_BRIDGE.glob("heartbeat*.json"):
        try:
            hb = json.loads(p.read_text(encoding="utf-8"))
            if not isinstance(hb, dict):
                continue
            hb["age"] = max(0.0, now - float(hb.get("t", 0) or 0))
        except (OSError, ValueError, TypeError, OverflowError):
            continue
        stem = p.stem
        hb["name"] = hb.get("name") or (stem[len("heartbeat_"):] if stem.startswith("heartbeat_") else "main")
        hb["tag"] = stem[len("heartbeat"):]          # "" = main, "_<name>" = its stats files
        out.append(hb)
    out.sort(key=lambda h: h["age"])
    return out


def account_names(max_age: float | None = None) -> list[str]:
    return [a["name"] for a in accounts() if max_age is None or a["age"] <= max_age]


def account_key(name: str) -> str:
    # A name typed before the first heartbeat may have different capitalization.
    return next((key for key in bot.cfg.get("accounts", {}) if key.casefold() == name.casefold()), name)


def account_settings(name: str) -> dict:
    return bot.cfg.get("accounts", {}).get(account_key(name), {})


def account_cfg(name: str) -> dict:
    return bot.cfg.setdefault("accounts", {}).setdefault(account_key(name), {"watch": True, "chrome_profile": "", "link": ""})


def fmt_num(n) -> str:
    try:
        n = float(n)
    except (TypeError, ValueError):
        return "?"
    for v, u in ((1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")):
        if n >= v:
            return f"{n / v:.2f}{u}"
    return str(int(n))


def fmt_age(sec: float) -> str:
    sec = int(sec)
    if sec < 90:
        return f"{sec}s"
    if sec < 5400:
        return f"{sec // 60} min"
    if sec < 172800:
        return f"{sec // 3600} h"
    return f"{sec // 86400} d"


def account_call_sync(name: str, cmd: str, arg: bool | None = None, timeout: float = 8) -> dict:
    """Ask one account's Astra (blocking; the GUI uses it from its own thread)."""
    job_id = f"{int(time.time() * 1000)}"
    res = POLLENIX_BRIDGE / f"ssb_res_{job_id}.json"
    (POLLENIX_BRIDGE / f"ssb_cmd_{name}.json").write_text(json.dumps({"id": job_id, "cmd": cmd, "arg": arg}), encoding="utf-8")
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        time.sleep(0.3)
        if res.exists():
            time.sleep(0.1)
            try:
                data = json.loads(res.read_text(encoding="utf-8"))
            except Exception as e:
                data = {"ok": False, "text": f"bad answer: {e}"}
            try:
                res.unlink()
            except OSError:
                pass
            return data
    try:
        (POLLENIX_BRIDGE / f"ssb_cmd_{name}.json").unlink()
    except OSError:
        pass
    return {"ok": False, "text": f"No answer from {name} - is its Roblox open with a current Astra?"}


async def account_call(name: str | None, cmd: str, arg: bool | None = None) -> dict:
    """One account by name; no name: the only account that is running, else the file bridge (older Astra)."""
    if not name:
        live = account_names(max_age=120)
        if len(live) == 1:
            name = live[0]
    if name:
        res = await asyncio.to_thread(account_call_sync, name, cmd, arg)
        if res.get("ok") or res.get("lines") or "No answer" not in str(res.get("text", "")):
            return res
    return await pollenix_call(cmd, arg)


async def pollenix_call(cmd: str, arg: bool | None = None, timeout: float = 12) -> dict:
    """Drop a job into the bridge folder and wait for Astra's answer."""
    if not POLLENIX_BRIDGE.is_dir():
        return {"ok": False, "text": f"Bridge folder not found: {POLLENIX_BRIDGE} (set POLLENIX_BRIDGE in settings.txt)"}
    job_id = f"{int(time.time() * 1000)}"
    job = POLLENIX_BRIDGE / f"ssb_{cmd}_{job_id}.lua"
    result = POLLENIX_BRIDGE / f"ssb_res_{job_id}.json"
    lua_arg = "nil" if arg is None else ("true" if arg else "false")
    job.write_text(JOB_TEMPLATE.format(cmd=cmd, arg=lua_arg, result=result.name), encoding="utf-8")
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        await asyncio.sleep(0.3)
        if result.exists():
            await asyncio.sleep(0.1)
            try:
                data = json.loads(result.read_text(encoding="utf-8"))
            except Exception as e:
                data = {"ok": False, "text": f"bad answer: {e}"}
            try:
                result.unlink()
            except OSError:
                pass
            return data
    # nobody picked it up: remove the job so it can't run by surprise later
    try:
        job.unlink()
    except OSError:
        pass
    return {"ok": False, "text": "No answer from Astra - is Roblox open with Astra running?"}


async def alert_with_view(content: str, image: io.BytesIO | None, view: discord.ui.View) -> discord.Message | None:
    """Like bot.dm(), but with buttons, and returns the message."""
    cid = bot.cfg.get("alert_channel")
    file = discord.File(image, "screen.jpg") if image else None
    try:
        if cid:
            channel = bot.get_channel(cid) or await bot.fetch_channel(cid)
            return await channel.send(content=f"<@{OWNER_ID}> {content}"[:2000], file=file, view=view,
                                      allowed_mentions=discord.AllowedMentions(users=True, everyone=False, roles=False))
        if bot.owner_user is None:
            bot.owner_user = await bot.fetch_user(OWNER_ID)
        return await bot.owner_user.send(content=content[:2000], file=file, view=view)
    except Exception as e:
        print("Couldn't send the Astra alert:", repr(e))
        return None


class StillPlayingView(discord.ui.View):
    """The game asks 'Are you still playing?' - you answer it from Discord with one tap."""

    def __init__(self, seconds: float):
        super().__init__(timeout=max(5.0, seconds))
        self.message: discord.Message | None = None

    async def interaction_check(self, interaction: discord.Interaction) -> bool:
        if interaction.user.id != OWNER_ID:
            await interaction.response.send_message("⛔ Only the bot owner can use this.", ephemeral=True)
            return False
        return True

    @discord.ui.button(label="Click YES", style=discord.ButtonStyle.success, emoji="✅")
    async def yes(self, interaction: discord.Interaction, button: discord.ui.Button):
        await interaction.response.defer()
        res = await pollenix_call("yes", timeout=8)
        button.disabled = True
        self.stop()
        mark = "✅" if res.get("ok") else "⚠️"
        await interaction.edit_original_response(
            content=f"{mark} Still-playing check: {res.get('text', '?')}", view=self)

    async def on_timeout(self):
        for item in self.children:
            item.disabled = True
        if self.message:
            try:
                await self.message.edit(content="⌛ Still-playing check expired (the game waits 20 s).", view=self)
            except Exception:
                pass


async def pollenix_event_loop():
    """Tail Pollenix_bridge/ssb_events.txt and turn the events into alerts."""
    path = POLLENIX_BRIDGE / "ssb_events.txt"
    pos = path.stat().st_size if path.exists() else 0   # skip events from before the bot started
    while True:
        await asyncio.sleep(1)
        try:
            if not path.exists():
                pos = 0
                continue
            size = path.stat().st_size
            if size < pos:
                pos = 0
            if size == pos:
                continue
            with path.open("r", encoding="utf-8", errors="replace") as f:
                f.seek(pos)
                chunk = f.read()
                pos = f.tell()
            for line in chunk.splitlines():
                line = line.strip()
                if not line:
                    continue
                try:
                    ev = json.loads(line)
                except ValueError:
                    continue
                await handle_pollenix_event(ev)
        except Exception as e:
            print("Astra event loop error:", repr(e))


async def handle_pollenix_event(ev: dict):
    kind, game = ev.get("type"), ev.get("game", "Roblox")
    if kind == "prompt":
        left = max(0, int(ev.get("expires", time.time() + 15) - time.time()))
        if left < 2:
            return
        img = await asyncio.to_thread(grab_screen, 1)
        view = StillPlayingView(left)
        view.message = await alert_with_view(
            f"⏰ **{game} asks if you are still playing** - tap the button within {left}s or the run stops.", img, view)
    elif kind == "mission":
        mode = bot.cfg.get("pollenix_missions", "fails")
        state = str(ev.get("state", ""))
        failed = "FAIL" in state.upper()
        if mode == "all" or (mode == "fails" and failed):
            icon = "❌" if failed else "✅"
            await bot.dm(f"{icon} **{game}**: {state.title() or 'mission ended'} - {ev.get('map', '?')} "
                         f"{ev.get('difficulty') or ''}, {ev.get('kills', '?')} kills")
    elif kind == "error":
        await bot.dm(f"⚠️ **{game}**: {ev.get('text', 'error')}")
    elif kind == "stats":
        body = "\n".join(f"• {l}" for l in ev.get("lines", []))
        await bot.dm(f"📊 **{game} stats**\n{body}", ping=False)
    elif kind == "statmonitor":
        # Astra just sent its Honey Update: post the StatMonitor image of the same period right after it
        if bot.cfg.get("statmonitor", True):
            global LAST_SM_EVENT
            try:
                hours = max(0.5, min(24.0, float(ev.get("hours", 1.0))))
            except (TypeError, ValueError):
                hours = 1.0
            if await post_statmonitor(hours, ev.get("message_id")):
                LAST_SM_EVENT = time.time()


# ---------------------------------------------------------------- Roblox watchdog
# Astra writes Pollenix_bridge/heartbeat.json every 20 s while Bee Swarm runs. If Roblox is closed,
# frozen (no heartbeat) or stuck on the "Disconnected" screen, the watchdog restarts Roblox and opens
# your private server link. Synapse Z then has to attach and run Astra (auto-attach + autoexec).
ROBLOX_EXE = "RobloxPlayerBeta.exe"
BSS_PLACE = 1537690962
NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)
CHROME_PATHS = [r"%ProgramFiles%\Google\Chrome\Application\chrome.exe",
                r"%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe",
                r"%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe"]


def roblox_running() -> bool:
    try:
        out = subprocess.run(["tasklist", "/FI", f"IMAGENAME eq {ROBLOX_EXE}", "/NH"], capture_output=True,
                             text=True, timeout=15, creationflags=NO_WINDOW).stdout
        return ROBLOX_EXE.lower() in out.lower()
    except Exception:
        return True   # can't tell: don't act


def launch_url(link: str) -> str | None:
    """Private server link (share link or ?privateServerLinkCode=) -> roblox:// URL that opens it directly."""
    link = (link or "").strip()
    if link.startswith("roblox://"):
        return link
    if not server_link(link):
        return None
    m = re.search(r"[?&]code=([^&\s]+)", link)
    if m and "share" in link:
        return f"roblox://navigation/share_links?code={m.group(1)}&type=Server"
    m = re.search(r"privateServerLinkCode=([^&\s]+)", link)
    if m:
        pm = re.search(r"/games/(\d+)", link)
        return f"roblox://placeId={pm.group(1) if pm else BSS_PLACE}&linkCode={m.group(1)}"
    return None


def read_json(name: str) -> dict | None:
    try:
        return json.loads((POLLENIX_BRIDGE / name).read_text(encoding="utf-8"))
    except Exception:
        return None


def account_alive(account: dict, limit: int) -> bool:
    return account["age"] <= limit and not account.get("disconnected")


def in_other_game() -> bool:
    """The bridge's status.txt names the game it last started in; newer than the heartbeat = you switched games."""
    try:
        st = POLLENIX_BRIDGE / "status.txt"
        hbs = list(POLLENIX_BRIDGE.glob("heartbeat*.json"))
        if not st.exists():
            return False
        m = re.search(r"PlaceId (\d+)", st.read_text(encoding="utf-8", errors="replace"))
        newer = (not hbs) or st.stat().st_mtime > max(h.stat().st_mtime for h in hbs)
        return bool(m and int(m.group(1)) != BSS_PLACE and newer)
    except Exception:
        return False


async def rejoin(reason: str) -> bool:
    url = launch_url(bot.cfg.get("private_link", ""))
    if not url:
        await bot.dm(f"⚠️ **Watchdog:** {reason}, but there is no private server link. "
                     "Set it with `/astra watchdog enabled:True link:<your private server link>`.")
        return False
    await bot.dm(f"🔄 **Watchdog:** {reason} - restarting Roblox and joining your private server.")
    await asyncio.to_thread(subprocess.run, ["taskkill", "/F", "/IM", ROBLOX_EXE],
                            capture_output=True, creationflags=NO_WINDOW)
    await asyncio.sleep(5)
    # Open the https link in Chrome (signed in to Roblox): the site launches the same Roblox the Play button
    # does - the one Synapse Z attaches to. A roblox:// deep link started a different Roblox build without a
    # window (verified), so that is only the fallback when Chrome isn't found.
    web = bot.cfg.get("private_link", "").strip()
    chrome = next((c for c in CHROME_PATHS if os.path.isfile(os.path.expandvars(c))), None)
    try:
        if web.startswith("http") and chrome:
            cleanlaunch.launch([os.path.expandvars(chrome), web])
        elif web.startswith("http"):
            os.startfile(web)
        else:
            os.startfile(url)
    except Exception as e:
        await bot.dm(f"⚠️ **Watchdog:** couldn't open the link: {e}")
        return False
    # the other accounts that have their own Chrome profile come back too, one after another
    others = [n for n, c in bot.cfg.get("accounts", {}).items()
              if c.get("chrome_profile") and c.get("chrome_profile") != "Default" and c.get("watch", True)]
    async def later():
        for n in others:
            await asyncio.sleep(45)
            await rejoin_account(n, "Roblox restarted", announce=False)
    if others:
        asyncio.create_task(later())
    return True


def chrome_exe() -> str | None:
    return next((os.path.expandvars(c) for c in CHROME_PATHS if os.path.isfile(os.path.expandvars(c))), None)


DEDICATED = "Astra"
LEGACY_DEDICATED = "Vesper"
LEGACY_PROFILE_ROOT = Path(os.path.expandvars(r"%LOCALAPPDATA%\Vesper Hub\Chrome"))
PROFILE_ROOT = LEGACY_PROFILE_ROOT if LEGACY_PROFILE_ROOT.exists() else Path(os.path.expandvars(r"%LOCALAPPDATA%\Astra Hub\Chrome"))
CHROME_DATA = Path(os.path.expandvars(r"%LOCALAPPDATA%\Google\Chrome\User Data"))


def server_link(link: str) -> bool:
    """Only hand HTTPS Roblox server pages to a signed-in browser."""
    try:
        u = urlsplit(link)
        if u.scheme != "https" or u.netloc.lower() not in ("www.roblox.com", "roblox.com"):
            return False
        query = parse_qs(u.query)
        if u.path.rstrip("/") == "/share":
            return bool(query.get("code")) and query.get("type", ["Server"]) == ["Server"]
        return bool(re.match(r"^/games/\d+(?:/|$)", u.path) and query.get("privateServerLinkCode"))
    except ValueError:
        return False


def profile_problem(name: str, profile: str) -> str:
    if profile in (DEDICATED, LEGACY_DEDICATED):
        if not re.fullmatch(r"[a-zA-Z0-9_]{3,20}", name):
            return "Use the Roblox username, not the display name."
        return ""
    if not re.fullmatch(r"Default|Profile [0-9]+", profile):
        return "Choose a Chrome profile in account settings."
    for key, cfg in bot.cfg.get("accounts", {}).items():
        if key.casefold() != name.casefold() and cfg.get("chrome_profile") == profile:
            return f"{profile} is already assigned to {key}. Choose a separate profile."
    return ""


def open_roblox(name: str, action: str) -> tuple[bool, str]:
    """Use Chrome's own session. Never import cookies or send credentials to the Hub."""
    c = account_settings(name)
    prof = (c.get("chrome_profile") or "").strip()
    # Keep the existing default Chrome fallback only for legacy Rejoin.
    if prof or action != "rejoin":
        problem = profile_problem(name, prof)
        if problem:
            return False, problem
    chrome = chrome_exe()
    if not chrome:
        return False, "Chrome not found."
    args = [chrome]
    if prof in (DEDICATED, LEGACY_DEDICATED):
        directory = PROFILE_ROOT / ("user-" + name.lower())
        args += [f"--user-data-dir={directory}", "--no-first-run", "--no-default-browser-check"]
    elif prof:
        if not (CHROME_DATA / prof).is_dir():
            return False, "Chrome profile missing. Choose another profile in account settings."
        args.append(f"--profile-directory={prof}")
    link = (c.get("link") or bot.cfg.get("private_link", "")).strip()
    if action == "login":
        url, page = "https://www.roblox.com/login", "Roblox sign-in"
    elif action not in ("launch", "rejoin"):
        return False, "Unknown account action."
    elif link and server_link(link):
        url, page = link, "Private server link"
    elif link:
        return False, "Save an HTTPS Roblox private server link first."
    elif action == "launch":
        url, page = f"https://www.roblox.com/games/{BSS_PLACE}", "Game page"
    else:
        return False, "No private server link saved."
    try:
        how = cleanlaunch.launch([*args, url])
        print(f"Chrome for {name} started ({how}).")
    except OSError:
        return False, "Couldn't start Chrome."
    if prof in (DEDICATED, LEGACY_DEDICATED) and action in ("launch", "rejoin"):
        CHROME_OPENED[name.casefold()] = (time.time(), str(directory))   # closed once this account is in game
    return True, f"{page} opened for {name}." + (" Click Play in Chrome." if page == "Game page" else "")


async def rejoin_account(name: str, reason: str, announce: bool = True) -> tuple[bool, str]:
    ok, msg = open_roblox(name, "rejoin")
    if not ok:
        return False, msg
    if announce:
        await bot.dm(f"🔄 **Watchdog:** {name} {reason} - {msg}")
    return True, msg


# ---------------------------------------------------------------- Roblox reader (no Astra needed)
# Reads every Roblox window itself (robloxwatch.py): its account from the game's log, "not responding" from
# Windows, "lost connection" from the log. One account in trouble -> close that Roblox and open the private
# server link in the Chrome profile signed in to it. When the reader runs it replaces the heartbeat watchdogs.
READER = robloxwatch.Reader()
WATCH = robloxwatch.Watch()
USER_NAMES: dict[str, str] = {}      # Roblox user id -> username (heartbeats, then Roblox's public users API)
ROBLOX_STATE: dict[str, dict] = {}   # last snapshot per account (casefolded name), for the app
CHROME_OPENED: dict[str, tuple[float, str]] = {}   # account -> (when, user-data-dir) of the Astra Chrome window we opened


def profile_chrome(directory: str) -> list:
    """Chrome processes running with exactly this --user-data-dir (a Astra profile, never your own Chrome)."""
    if robloxwatch.psutil is None:
        return []
    want = os.path.normcase(os.path.abspath(directory))
    found = []
    for p in robloxwatch.psutil.process_iter(["pid", "name", "cmdline"]):
        try:
            if (p.info.get("name") or "").lower() != "chrome.exe":
                continue
            for a in p.info.get("cmdline") or []:
                if a.startswith("--user-data-dir=") and \
                        os.path.normcase(os.path.abspath(a.split("=", 1)[1].strip('"'))) == want:
                    found.append(p)
                    break
        except Exception:
            continue
    return found


def close_profile_chrome(directory: str) -> int:
    """Ask the windows of that Chrome profile to close (like clicking X)."""
    procs = profile_chrome(directory)
    if not procs or sys.platform != "win32":
        return len(procs)
    import ctypes
    user32 = ctypes.windll.user32
    pids = {p.pid for p in procs}
    cbtype = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)

    def cb(hwnd, _):
        pid = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        if pid.value in pids and user32.IsWindowVisible(hwnd):
            user32.PostMessageW(hwnd, 0x0010, 0, 0)     # WM_CLOSE
        return True

    user32.EnumWindows(cbtype(cb), 0)
    return len(procs)


async def close_chrome_later(name: str, directory: str) -> None:
    if await asyncio.to_thread(close_profile_chrome, directory):
        print(f"Roblox reader: {name} is in game - closing its Chrome window.")
        await asyncio.sleep(10)
        for p in await asyncio.to_thread(profile_chrome, directory):   # still open after 10 s: end it
            try:
                p.terminate()
            except Exception:
                pass


BSS_UNIVERSE = 601130232
TDS_UNIVERSE = 1176784616
TDS_LOBBY = 3260590327
PLACE_GAMES: dict[str, dict] = {}    # place id -> {"universe": id, "name": game name} (Roblox's public APIs)


def lookup_game(place: str) -> dict | None:
    import urllib.request
    try:
        with urllib.request.urlopen(f"https://apis.roblox.com/universes/v1/places/{int(place)}/universe", timeout=10) as r:
            uni = int(json.loads(r.read().decode("utf-8"))["universeId"])
        name = None
        try:
            with urllib.request.urlopen(f"https://games.roblox.com/v1/games?universeIds={uni}", timeout=10) as r:
                data = json.loads(r.read().decode("utf-8")).get("data") or []
                name = data[0].get("name") if data else None
        except Exception:
            pass
        return {"universe": uni, "name": name or ("Bee Swarm Simulator" if uni == BSS_UNIVERSE else f"Place {place}")}
    except Exception:
        return None


def lookup_username(uid: str) -> str | None:
    import urllib.request
    try:
        with urllib.request.urlopen(f"https://users.roblox.com/v1/users/{int(uid)}", timeout=10) as r:
            return json.loads(r.read().decode("utf-8")).get("name")
    except Exception:
        return None


def link_launched_accounts(snap: list[dict]) -> list[tuple[str, str, str]]:
    """A Hub account named differently from its Roblox user (KryStof = krystof_29) is linked to the Roblox user
    that starts right after the Hub launched that account's Chrome. Saved as user_id / roblox_name."""
    linked = []
    accs = bot.cfg.get("accounts", {})
    known = {n.casefold() for n in accs} | {a["name"].casefold() for a in accounts()}
    for key, (when, _directory) in list(CHROME_OPENED.items()):
        name = account_key(key)
        st = accs.get(name)
        if st is None or st.get("user_id") or any(n.casefold() == key for n in USER_NAMES.values()):
            continue
        new = [i for i in snap if float(i.get("started") or 0) >= when - 5 and str(i.get("user") or "")
               and USER_NAMES.get(str(i["user"]), "").casefold() not in known]
        if len(new) == 1:
            uid = str(new[0]["user"])
            roblox = USER_NAMES.get(uid) or ""
            USER_NAMES[uid] = name
            st["user_id"] = uid
            if roblox:
                st["roblox_name"] = roblox
            linked.append((name, uid, roblox))
    if linked:
        save_config(bot.cfg)
    return linked


async def watched_names(snap: list[dict]) -> dict[str, str]:
    for a in accounts():
        if a.get("user"):
            USER_NAMES[str(a["user"])] = a["name"]
    hub = {}
    for name, st in bot.cfg.get("accounts", {}).items():
        hub[name.casefold()] = name
        if st.get("roblox_name"):
            hub[str(st["roblox_name"]).casefold()] = name
        if st.get("user_id"):
            USER_NAMES[str(st["user_id"])] = name
    for inst in snap:
        uid = str(inst.get("user") or "")
        if uid and uid not in USER_NAMES:
            name = await asyncio.to_thread(lookup_username, uid)
            if name:
                USER_NAMES[uid] = hub.get(name.casefold(), name)
    for name, uid, roblox in link_launched_accounts(snap):
        print(f"{name} runs as Roblox user {roblox or uid} - linked, so its card, watchdog and rejoin follow it.")
    return {uid: n for uid, n in USER_NAMES.items() if account_settings(n).get("watch", True)}


async def roblox_watch_loop():
    if not READER.available:
        print("Roblox reader not available (needs Windows + psutil): heartbeat watchdog only.")
        return
    print("Roblox reader on: watching every Roblox window.")
    while True:
        await asyncio.sleep(15)
        try:
            snap = await asyncio.to_thread(READER.snapshot)
            if snap is None:
                continue
            names = await watched_names(snap)
            global ROBLOX_STATE
            for inst in snap:
                place = str(inst.get("place") or "")
                if place and place not in PLACE_GAMES:
                    g = await asyncio.to_thread(lookup_game, place)
                    if g:
                        PLACE_GAMES[place] = g
            fresh = {}
            for inst in snap:
                n = USER_NAMES.get(str(inst.get("user") or ""))
                if n:
                    place = str(inst.get("place") or "")
                    g = PLACE_GAMES.get(place)
                    bss = (g["universe"] == BSS_UNIVERSE) if g else place == str(BSS_PLACE)
                    fresh[n.casefold()] = {"pid": inst["pid"], "hung": inst["hung"], "lost": bool(inst.get("lost_at")),
                                           "started": float(inst.get("started") or 0),
                                           "user": str(inst.get("user")), "bss": bss,
                                           "tds": bool(g and g["universe"] == TDS_UNIVERSE) or place == str(TDS_LOBBY),
                                           "game": (g or {}).get("name") or ("Bee Swarm Simulator" if bss else "")}
            ROBLOX_STATE = fresh
            # the Chrome window we opened for an account is done once that account's NEW Roblox is in game
            for key in list(CHROME_OPENED):
                when, directory = CHROME_OPENED[key]
                st = fresh.get(key)
                if time.time() - when > 900:
                    CHROME_OPENED.pop(key, None)
                elif st and not st["hung"] and not st["lost"] and st["started"] >= when - 5:
                    CHROME_OPENED.pop(key, None)
                    asyncio.create_task(close_chrome_later(key, directory))
            for act in WATCH.step(snap, time.time(), names):
                kind = act[0]
                if kind == "all_closed":
                    print("Roblox reader: every Roblox window closed at once - taken as closed by you, no rejoin.")
                elif kind == "ok":
                    await bot.dm(f"✅ **{act[1]}** is running again.", ping=False)
                elif kind == "wrong_account":
                    prof = account_settings(act[1]).get("chrome_profile") or "?"
                    await bot.dm(f"⚠️ **{act[1]}**: the rejoin started Roblox as **{act[2]}** - Chrome profile "
                                 f"{prof} is signed in to the wrong Roblox account. Sign it in to {act[1]} "
                                 f"(Login in Astra Hub). No more automatic rejoins for {act[1]} until it runs again.")
                elif kind == "gave_up":
                    await bot.dm(f"❌ **{act[1]}**: {act[2]} - gave up after {robloxwatch.MAX_TRIES} rejoins.")
                elif kind == "rejoin":
                    _, name, pid, reason = act
                    c = account_settings(name)
                    print(f"Roblox reader: {name} {reason}")
                    if not bot.cfg.get("watchdog") or not c.get("chrome_profile"):
                        need = "turn on the watchdog" if not bot.cfg.get("watchdog") else "set its Chrome profile"
                        await bot.dm(f"⚠️ **{name}**: {reason}. To rejoin it automatically, {need} in Astra Hub.")
                        continue
                    if pid:
                        await asyncio.to_thread(subprocess.run, ["taskkill", "/F", "/PID", str(pid)],
                                                capture_output=True, creationflags=NO_WINDOW)
                        await asyncio.sleep(5)
                    ok, msg = await rejoin_account(name, reason)
                    if not ok:
                        await bot.dm(f"⚠️ **{name}**: {reason}, but the rejoin failed: {msg}")
        except Exception as e:
            print("Roblox reader error:", repr(e))


async def account_watch_loop():
    """Per account: alert when one account stops answering while others run, rejoin it if it has a Chrome profile.
    All accounts silent at once = Roblox itself is gone: watchdog_loop restarts everything.
    Only when the Roblox reader can't run (it watches the windows themselves)."""
    state: dict[str, dict] = {}
    if READER.available:
        return
    while True:
        await asyncio.sleep(30)
        try:
            limit = max(2, int(bot.cfg.get("watchdog_minutes", 4))) * 60
            accs = accounts()
            if not accs:
                continue
            any_alive = any(account_alive(a, limit) for a in accs)
            for a in accs:
                name = a["name"]
                c = account_settings(name)
                st = state.setdefault(name, {"alive": False, "alerted": False, "tries": 0, "last": 0.0})
                if account_alive(a, limit):
                    if st["alerted"]:
                        await bot.dm(f"✅ **{name}** is running again.", ping=False)
                    st.update(alive=True, alerted=False, tries=0)
                    continue
                if not st["alive"] or not c.get("watch", True) or not any_alive:
                    continue        # never seen running in this session / switched off / everything down
                if not st["alerted"]:
                    st["alerted"] = True
                    why = "disconnected" if a.get("disconnected") else f"no heartbeat for {fmt_age(a['age'])}"
                    await bot.dm(f"⚠️ **{name}** stopped answering ({why}).")
                if bot.cfg.get("watchdog") and c.get("chrome_profile") and st["tries"] < 3 and time.time() - st["last"] > 600:
                    st["tries"] += 1
                    st["last"] = time.time()
                    await rejoin_account(name, "stopped answering")
        except Exception as e:
            print("Account watch error:", repr(e))


async def watchdog_loop():
    last_action, bad_since, tries = 0.0, None, 0
    while True:
        await asyncio.sleep(30)
        try:
            trig = POLLENIX_BRIDGE / "ssb_rejoin_now.txt"     # manual trigger (also used for testing)
            if trig.exists():
                trig.unlink()
                await rejoin("rejoin asked")
                last_action, bad_since = time.time(), None
                continue
            if READER.available:
                continue        # the Roblox reader watches every window itself, one account at a time
            if not bot.cfg.get("watchdog"):
                bad_since, tries = None, 0
                continue
            now = time.time()
            limit = max(2, int(bot.cfg.get("watchdog_minutes", 4))) * 60
            accs = accounts()
            problem = None
            # A disconnected client can still write the newest heartbeat. A global
            # restart would also kill healthy clients, even ones with watch disabled.
            if not any(account_alive(a, limit) for a in accs) and not in_other_game():
                if not await asyncio.to_thread(roblox_running):
                    problem = "Roblox is closed"
                elif not accs:
                    problem = "No Astra heartbeats"
                elif accs[0]["age"] > limit:
                    problem = f"Astra stopped answering ({int(accs[0]['age'] // 60)} min)"
                else:
                    problem = "disconnected (" + str(accs[0]["disconnected"])[:80] + ")"
            if not problem:
                if tries and bad_since:
                    await bot.dm("✅ **Watchdog:** Astra is running again.", ping=False)
                bad_since, tries = None, 0
                continue
            bad_since = bad_since or now
            if now - bad_since < 120:          # give the game's own reconnect two minutes first
                continue
            if now - last_action < 600:        # Roblox + Synapse need time: one try per 10 min
                continue
            tries += 1
            if tries > 6:
                if tries == 7:
                    await bot.dm("❌ **Watchdog:** gave up after 6 tries. Turn it on again with `/astra watchdog`.")
                continue
            last_action = now
            await rejoin(problem)
        except Exception as e:
            print("Watchdog error:", repr(e))


# ---------------------------------------------------------------- StatMonitor (Natro-style dashboard)
# Astra logs a line every 10 s (Pollenix_bridge/stats_log.csv); every full hour the bot draws the
# dashboard (statmonitor.py) and posts it to the Astra webhook (Webhook tab URL), or to #ssb without one.
def pollenix_webhook() -> str | None:
    # Astra saves settings per account (Astra_acct_<name>.json; the old Astra_default.json is no
    # longer written): take the newest one that has a webhook URL
    files = sorted(POLLENIX_BRIDGE.parent.glob("Astra_acct_*.json"), key=lambda p: p.stat().st_mtime, reverse=True)
    files += sorted(POLLENIX_BRIDGE.parent.glob("KittySense_acct_*.json"), key=lambda p: p.stat().st_mtime, reverse=True)
    files.append(POLLENIX_BRIDGE.parent / "Astra_default.json")
    files.append(POLLENIX_BRIDGE.parent / "KittySense_default.json")
    for f in files:
        try:
            cfg = json.loads(f.read_text(encoding="utf-8"))
            url = (cfg.get("flags") or {}).get("wh_url") or ""
            if url.startswith("https://discord.com/api/webhooks/"):
                return url
        except Exception:
            pass
    return None


async def post_statmonitor(hours: float = 1.0, message_id: str | None = None) -> bool:
    png = await asyncio.to_thread(statmonitor.render, POLLENIX_BRIDGE, hours)
    if not png:
        return False
    url = pollenix_webhook()
    if url:
        import aiohttp
        try:
            async with aiohttp.ClientSession() as session:
                wh = discord.Webhook.from_url(url, session=session)
                if message_id:
                    # Astra keeps ONE live message: swap the image in it instead of posting a new one
                    try:
                        await wh.edit_message(int(message_id), attachments=[discord.File(io.BytesIO(png), "statmonitor.png")])
                        return True
                    except discord.NotFound:
                        pass        # the message was deleted: post the image on its own below
                await wh.send(username="Astra", file=discord.File(io.BytesIO(png), "statmonitor.png"))
            return True
        except Exception as e:
            print("StatMonitor webhook failed, posting in the channel:", repr(e))
    await bot.dm("\U0001F4CA **Astra StatMonitor**", image=io.BytesIO(png), ping=False)
    return True


LAST_SM_EVENT = 0.0   # last StatMonitor posted together with a Astra Honey Update


async def statmonitor_loop():
    while True:
        now = time.time()
        await asyncio.sleep(3600 - now % 3600 + 5)          # right after every full hour
        try:
            if not bot.cfg.get("statmonitor", True):
                continue
            # Astra asks for it together with its webhook report: the hourly one is only a fallback
            # (old Astra / webhook reports switched off)
            if time.time() - LAST_SM_EVENT < 2 * 3600:
                continue
            hb = read_json("heartbeat.json")
            if not hb or time.time() - float(hb.get("t", 0)) > 900:   # Bee Swarm not running: nothing to report
                continue
            await post_statmonitor(1.0)
        except Exception as e:
            print("StatMonitor error:", repr(e))


async def pollenix_reply(interaction: discord.Interaction, cmd: str, arg: bool | None = None, account: str | None = None):
    await interaction.response.defer(ephemeral=True, thinking=True)
    res = await account_call(account, cmd, arg)
    who = f" · {res['account']}" if res.get("account") else ""
    if res.get("lines"):
        body = "\n".join(f"• {l}" for l in res["lines"])
        text = f"**{res.get('game', 'Astra')}{who}**\n{body}"
    else:
        text = ("✅ " if res.get("ok") else "⚠️ ") + str(res.get("text", "?"))
    await interaction.followup.send(text[:2000], ephemeral=True)


pollenix_group = app_commands.Group(name="astra", description="Control the Astra macro in Roblox")


async def account_autocomplete(interaction: discord.Interaction, current: str):
    return [app_commands.Choice(name=f"{a['name']} ({'online' if a['age'] < 120 else 'last seen ' + fmt_age(a['age']) + ' ago'})",
                                value=a["name"])
            for a in accounts() if current.lower() in a["name"].lower()][:25]


@pollenix_group.command(name="accounts", description="Every Roblox account running Astra: online, honey, farm")
@owner_only()
async def pollenix_accounts(interaction: discord.Interaction):
    accs = accounts()
    if not accs:
        await interaction.response.send_message("No account has run Astra on this PC yet.", ephemeral=True)
        return
    lines = []
    for a in accs:
        state = "🟢 online" if a["age"] < 120 and not a.get("disconnected") else (
            "🟠 disconnected" if a.get("disconnected") else f"⚫ last seen {fmt_age(a['age'])} ago")
        c = account_settings(a["name"])
        lines.append(f"**{a['name']}** — {state} · honey {fmt_num(a.get('honey'))} · farm {'on' if a.get('farm') else 'off'}"
                     f" · watchdog {'on' if c.get('watch', True) else 'off'}"
                     f"{' · Chrome ' + c['chrome_profile'] if c.get('chrome_profile') else ''}")
    await interaction.response.send_message("\n".join(lines)[:2000], ephemeral=True)


@pollenix_group.command(name="account", description="Per account: watchdog on/off, the Chrome profile signed in to it, its private server link")
@app_commands.describe(name="Roblox account name", watchdog="Alert / rejoin when this account stops answering",
                       chrome_profile="Chrome profile folder signed in to this account on roblox.com, e.g. Default or Profile 1",
                       link="Private server link for this account (empty = the main one)")
@app_commands.autocomplete(name=account_autocomplete)
@owner_only()
async def pollenix_account(interaction: discord.Interaction, name: str, watchdog: bool | None = None,
                           chrome_profile: str | None = None, link: str | None = None):
    c = account_cfg(name)
    if watchdog is not None:
        c["watch"] = watchdog
    if chrome_profile is not None:
        c["chrome_profile"] = chrome_profile.strip()
    if link is not None:
        if link.strip() and not server_link(link):
            await interaction.response.send_message("⚠️ That doesn't look like a private server link.", ephemeral=True)
            return
        c["link"] = link.strip()
    bot.save()
    await interaction.response.send_message(
        f"**{name}**: watchdog {on_off(c.get('watch', True))} · Chrome profile: **{c.get('chrome_profile') or 'default'}** · "
        f"link: **{'own' if c.get('link') else 'main'}**", ephemeral=True)


@pollenix_group.command(name="status", description="What Astra is doing right now")
@app_commands.describe(account="Which account (empty: the only one running)")
@app_commands.autocomplete(account=account_autocomplete)
@owner_only()
async def pollenix_status(interaction: discord.Interaction, account: str | None = None):
    await pollenix_reply(interaction, "status", account=account)


@pollenix_group.command(name="farm", description="Turn the farm on or off")
@app_commands.describe(account="Which account (empty: the only one running)")
@app_commands.autocomplete(account=account_autocomplete)
@owner_only()
async def pollenix_farm(interaction: discord.Interaction, enabled: bool, account: str | None = None):
    await pollenix_reply(interaction, "farm", enabled, account=account)


@pollenix_group.command(name="legit", description="AoTR: Legit Mode for the farm on or off")
@owner_only()
async def pollenix_legit(interaction: discord.Interaction, enabled: bool):
    await pollenix_reply(interaction, "legit", enabled)


@pollenix_group.command(name="retry", description="AoTR: vote to retry the mission")
@owner_only()
async def pollenix_retry(interaction: discord.Interaction):
    await pollenix_reply(interaction, "retry")


@pollenix_group.command(name="lobby", description="AoTR: leave the mission and go to the lobby")
@owner_only()
async def pollenix_lobby(interaction: discord.Interaction):
    await pollenix_reply(interaction, "lobby")


@pollenix_group.command(name="start", description="AoTR: start a mission from the lobby (your map and difficulty)")
@owner_only()
async def pollenix_start(interaction: discord.Interaction):
    await pollenix_reply(interaction, "start")


@pollenix_group.command(name="yes", description="AoTR: answer YES to 'Are you still playing?'")
@owner_only()
async def pollenix_yes(interaction: discord.Interaction):
    await pollenix_reply(interaction, "yes")


@pollenix_group.command(name="missions", description="Which finished missions to report")
@owner_only()
async def pollenix_missions(interaction: discord.Interaction, report: Literal["off", "fails", "all"]):
    bot.cfg["pollenix_missions"] = report
    bot.save()
    await interaction.response.send_message(f"Mission reports: **{report}**", ephemeral=True)


@pollenix_group.command(name="stats", description="Bee Swarm: honey this session, honey/hour, best fields")
@app_commands.describe(account="Which account (empty: the only one running)")
@app_commands.autocomplete(account=account_autocomplete)
@owner_only()
async def pollenix_stats(interaction: discord.Interaction, account: str | None = None):
    await pollenix_reply(interaction, "stats", account=account)


@pollenix_group.command(name="watchdog", description="Rejoin your private server when Roblox crashes, freezes or disconnects")
@app_commands.describe(enabled="Watchdog on or off",
                       link="Your private server link (Servers tab > your server > Copy link); saved only on this PC",
                       minutes="Minutes without a heartbeat before it rejoins (default 4)")
@owner_only()
async def pollenix_watchdog(interaction: discord.Interaction, enabled: bool, link: str | None = None,
                            minutes: app_commands.Range[int, 2, 60] | None = None):
    if link is not None:
        if not launch_url(link):
            await interaction.response.send_message(
                "⚠️ That doesn't look like a private server link (it should contain `share?code=` or "
                "`privateServerLinkCode=`).", ephemeral=True)
            return
        bot.cfg["private_link"] = link.strip()
    if minutes is not None:
        bot.cfg["watchdog_minutes"] = int(minutes)
    bot.cfg["watchdog"] = enabled
    bot.save()
    has_link = bool(launch_url(bot.cfg.get("private_link", "")))
    await interaction.response.send_message(
        f"Watchdog: **{on_off(enabled)}** · private server link: **{'saved' if has_link else 'missing'}** · "
        f"rejoin after **{bot.cfg.get('watchdog_minutes', 4)} min** without a heartbeat.", ephemeral=True)


@pollenix_group.command(name="rejoin", description="Join your private server again: one account (its Chrome profile) or restart all")
@app_commands.describe(account="Only this account (needs its Chrome profile: /astra account). Empty: restart Roblox for all")
@app_commands.autocomplete(account=account_autocomplete)
@owner_only()
async def pollenix_rejoin(interaction: discord.Interaction, account: str | None = None):
    await interaction.response.defer(ephemeral=True, thinking=True)
    if account:
        ok, why = await rejoin_account(account, "rejoin asked")
        await interaction.followup.send(("✅ " if ok else "⚠️ ") + why, ephemeral=True)
        return
    ok = await rejoin("rejoin asked")
    await interaction.followup.send("✅ Rejoining..." if ok else "⚠️ No private server link saved yet.", ephemeral=True)


def account_tag(name: str | None) -> str:
    for a in accounts():
        if a["name"] == name:
            return a.get("tag", "")
    return ""


@pollenix_group.command(name="report", description="Bee Swarm StatMonitor: honey/sec, backpack, nectars, session (image)")
@app_commands.describe(hours="How many hours back (default 1)", account="Which account (empty: the main one)")
@app_commands.autocomplete(account=account_autocomplete)
@owner_only()
async def pollenix_report(interaction: discord.Interaction, hours: app_commands.Range[int, 1, 24] = 1,
                          account: str | None = None):
    await interaction.response.defer(thinking=True)
    png = await asyncio.to_thread(statmonitor.render, POLLENIX_BRIDGE, float(hours), account_tag(account))
    if not png:
        await interaction.followup.send("No Astra stats yet (Bee Swarm with Astra has to run a few minutes).")
        return
    await interaction.followup.send(file=discord.File(io.BytesIO(png), "statmonitor.png"))


@pollenix_group.command(name="statmonitor", description="Hourly StatMonitor image on/off")
@owner_only()
async def pollenix_statmonitor(interaction: discord.Interaction, enabled: bool):
    bot.cfg["statmonitor"] = enabled
    bot.save()
    await interaction.response.send_message(f"Hourly StatMonitor: **{on_off(enabled)}** "
                                            f"({'to the Astra webhook' if pollenix_webhook() else 'in this channel'}).", ephemeral=True)


bot.tree.add_command(pollenix_group)


# ---------------------------------------------------------------- start
if __name__ == "__main__":
    if not TOKEN or not OWNER_ID:
        raise SystemExit("Open settings.txt and paste your bot token after DISCORD_TOKEN= first.")
    try:
        bot.run(TOKEN)
    except discord.PrivilegedIntentsRequired:
        raise SystemExit(
            "Turn on 'Server Members Intent' and 'Message Content Intent' on the Bot page of "
            "https://discord.com/developers/applications, save, then run start.bat again.")
