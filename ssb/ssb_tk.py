"""
Fallback window (plain Tk) for AstraHub.exe when the WebView2 window can't start - the SSB Discord bot with a window: start/stop, every Roblox account running Astra, per-account
watchdog / Chrome profile / rejoin, settings and the log. Closing the window keeps it in the tray.

Files live next to AstraHub.exe: settings.txt (bot token, owner id), notify.json (everything else).
"""
import asyncio
import json
import os
import queue
import subprocess
import sys
import threading
import time
import tkinter as tk
from pathlib import Path
from tkinter import messagebox, ttk

# ---------------------------------------------------------------- log into the window
LOG_Q: "queue.Queue[str]" = queue.Queue()


class _Tee:
    def __init__(self, orig):
        self.orig = orig

    def write(self, s):
        if s:
            LOG_Q.put(s)
        try:
            if self.orig:
                self.orig.write(s)
        except Exception:
            pass

    def flush(self):
        try:
            if self.orig:
                self.orig.flush()
        except Exception:
            pass


sys.stdout = _Tee(sys.stdout)
sys.stderr = _Tee(sys.stderr)

import bot as ssb  # noqa: E402  (after the log redirect: its import prints)

APP_DIR = ssb.HERE
RES_DIR = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent))
SETTINGS = APP_DIR / "settings.txt"
CHROME_DATA = Path(os.path.expandvars(r"%LOCALAPPDATA%\Google\Chrome\User Data"))


def chrome_profiles() -> list[tuple[str, str]]:
    """(folder, shown name) of every Chrome profile on this PC."""
    out = []
    try:
        for d in sorted(CHROME_DATA.iterdir()):
            if d.is_dir() and (d.name == "Default" or d.name.startswith("Profile ")):
                name = d.name
                try:
                    prefs = json.loads((d / "Preferences").read_text(encoding="utf-8", errors="replace"))
                    name = prefs.get("profile", {}).get("name") or name
                except Exception:
                    pass
                out.append((d.name, name))
    except Exception:
        pass
    return out


# ---------------------------------------------------------------- the bot in a background thread
class Runner:
    def __init__(self):
        self.loop: asyncio.AbstractEventLoop | None = None
        self.thread: threading.Thread | None = None
        self.state = "stopped"
        self.used = False          # a discord client can't start again after close: restart the app instead

    def start(self):
        if self.thread and self.thread.is_alive():
            return
        if self.used:
            restart_app()
            return
        if not ssb.TOKEN or not ssb.OWNER_ID:
            messagebox.showwarning("Astra Hub", "Fill in the bot token and your Discord user id first (Settings tab).")
            return
        self.used = True

        def run():
            self.loop = asyncio.new_event_loop()
            asyncio.set_event_loop(self.loop)
            self.state = "starting"
            try:
                self.loop.run_until_complete(ssb.bot.start(ssb.TOKEN))
            except Exception as e:
                print("Bot stopped:", repr(e))
            finally:
                self.state = "stopped"

        self.thread = threading.Thread(target=run, daemon=True)
        self.thread.start()

    def stop(self):
        if self.loop and self.thread and self.thread.is_alive():
            asyncio.run_coroutine_threadsafe(ssb.bot.close(), self.loop)

    def call(self, coro_fn, *args):
        """Run one of the bot's coroutines (needs the bot running)."""
        if self.loop and self.thread and self.thread.is_alive():
            return asyncio.run_coroutine_threadsafe(coro_fn(*args), self.loop)
        return None

    @property
    def status(self) -> str:
        if self.thread and self.thread.is_alive():
            return "online" if ssb.bot.is_ready() else "connecting..."
        return "stopped"


def restart_app():
    exe = sys.executable
    args = [exe] if getattr(sys, "frozen", False) else [exe, os.path.abspath(__file__)]
    subprocess.Popen(args, cwd=str(APP_DIR))
    os._exit(0)


RUN = Runner()


def in_thread(fn, done=None):
    """Run fn() off the window thread; done(result) back on it."""
    def work():
        try:
            r = fn()
        except Exception as e:
            r = {"ok": False, "text": str(e)}
        if done:
            app.after(0, lambda: done(r))
    threading.Thread(target=work, daemon=True).start()


# ---------------------------------------------------------------- window
class App(tk.Tk):
    def __init__(self):
        super().__init__()
        self.title("Astra Hub")
        self.geometry("1040x720")
        self.minsize(720, 440)
        try:
            self.iconbitmap(default=str(RES_DIR / "astra.ico"))
        except Exception:
            pass
        style = ttk.Style(self)
        try:
            style.theme_use("clam")
        except Exception:
            pass
        self.configure(background="#0c0d12")
        style.configure(".", background="#171820", foreground="#f0eff7", font=("Segoe UI", 10))
        style.configure("TFrame", background="#0c0d12")
        style.configure("TLabel", background="#0c0d12")
        style.configure("TButton", padding=(10, 7), background="#25232f", bordercolor="#35333f")
        style.map("TButton", background=[("active", "#302c3f")])
        style.configure("TEntry", fieldbackground="#171820", insertcolor="#f0eff7")
        style.configure("TNotebook", background="#0c0d12", borderwidth=0)
        style.configure("TNotebook.Tab", padding=(15, 8), background="#171820")
        style.map("TNotebook.Tab", background=[("selected", "#302c3f")], foreground=[("selected", "#e2d9f5")])
        style.configure("Treeview", background="#171820", fieldbackground="#171820", foreground="#f0eff7", rowheight=31)
        style.configure("Treeview.Heading", background="#20212a", foreground="#cdc1ec", padding=7)
        style.map("Treeview", background=[("selected", "#302c3f")], foreground=[("selected", "#f0eff7")])

        top = ttk.Frame(self, padding=8)
        top.pack(fill="x")
        try:
            from PIL import Image, ImageTk
            self.brand_image = ImageTk.PhotoImage(Image.open(RES_DIR / "AstraMacro.png").convert("RGBA").resize((38, 38)))
        except Exception:
            self.brand_image = None
        ttk.Label(top, text="Astra Hub", image=self.brand_image or "", compound="left", padding=(0, 0, 20, 0),
                  font=("Segoe UI", 16, "bold")).pack(side="left")
        self.lbl = ttk.Label(top, text="Bot: stopped", font=("Segoe UI", 11, "bold"))
        self.lbl.pack(side="left")
        ttk.Button(top, text="Restart", command=restart_app).pack(side="right", padx=3)
        ttk.Button(top, text="Stop", command=RUN.stop).pack(side="right", padx=3)
        ttk.Button(top, text="Start", command=RUN.start).pack(side="right", padx=3)
        ttk.Button(top, text="Open folder", command=lambda: os.startfile(str(APP_DIR))).pack(side="right", padx=3)

        nb = ttk.Notebook(self)
        nb.pack(fill="both", expand=True, padx=8, pady=(0, 8))
        self._accounts_tab(nb)
        self._stats_tab(nb)
        self._settings_tab(nb)
        self._log_tab(nb)

        self.protocol("WM_DELETE_WINDOW", self.to_tray)
        self.tray = None
        self.after(300, self.tick)
        self.after(500, self.refresh_accounts)

    # --- accounts
    def _accounts_tab(self, nb):
        f = ttk.Frame(nb, padding=6)
        nb.add(f, text="Accounts")
        cols = ("account", "state", "honey", "farm", "seen", "watchdog", "chrome")
        self.tree = ttk.Treeview(f, columns=cols, show="headings", height=10)
        for c, w, t in zip(cols, (150, 110, 90, 60, 90, 80, 180),
                           ("Account", "State", "Honey", "Farm", "Last seen", "Watchdog", "Chrome profile")):
            self.tree.heading(c, text=t)
            self.tree.column(c, width=w, anchor="w")
        self.tree.pack(fill="both", expand=True)
        b = ttk.Frame(f, padding=(0, 6, 0, 0))
        b.pack(fill="x")
        for text, cmd in (("Status", self.acc_status), ("Farm ON", lambda: self.acc_farm(True)),
                          ("Farm OFF", lambda: self.acc_farm(False)), ("Rejoin", self.acc_rejoin),
                          ("Account settings...", self.acc_edit), ("Rejoin ALL (restart Roblox)", self.rejoin_all)):
            ttk.Button(b, text=text, command=cmd).pack(side="left", padx=3)
        ttk.Label(f, foreground="#a09caa", text=(
            "Accounts appear here once Astra runs in them. Each account can have the Chrome profile that is signed "
            "in to it on roblox.com: the watchdog then rejoins just that account, the other Roblox windows keep running."),
            wraplength=820).pack(fill="x", pady=(6, 0))

    def selected(self) -> str | None:
        sel = self.tree.selection()
        if not sel:
            messagebox.showinfo("Astra Hub", "Pick an account in the list first.")
            return None
        return sel[0]

    def refresh_accounts(self):
        try:
            cfg = ssb.bot.cfg.get("accounts", {})
            seen = set()
            for a in ssb.accounts():
                n = a["name"]
                seen.add(n)
                c = cfg.get(n, {})
                state = "disconnected" if a.get("disconnected") else ("online" if a["age"] < 120 else "offline")
                vals = (n, state, ssb.fmt_num(a.get("honey")), "on" if a.get("farm") else "off",
                        ssb.fmt_age(a["age"]) + " ago", "on" if c.get("watch", True) else "off", c.get("chrome_profile") or "default")
                if self.tree.exists(n):
                    self.tree.item(n, values=vals)
                else:
                    self.tree.insert("", "end", iid=n, values=vals)
            for iid in self.tree.get_children():
                if iid not in seen:
                    self.tree.delete(iid)
        except Exception as e:
            print("accounts refresh:", repr(e))
        self.after(3000, self.refresh_accounts)

    def show(self, r):
        if r.get("lines"):
            messagebox.showinfo(r.get("account") or "Astra", "\n".join(r["lines"]))
        else:
            (messagebox.showinfo if r.get("ok") else messagebox.showwarning)("Astra", str(r.get("text", "?")))

    def acc_status(self):
        n = self.selected()
        if n:
            in_thread(lambda: ssb.account_call_sync(n, "status"), self.show)

    def acc_farm(self, on):
        n = self.selected()
        if n:
            in_thread(lambda: ssb.account_call_sync(n, "farm", on), self.show)

    def acc_rejoin(self):
        n = self.selected()
        if not n:
            return
        fut = RUN.call(ssb.rejoin_account, n, "rejoin asked")
        if fut is None:
            messagebox.showwarning("Astra Hub", "Start the bot first.")
            return
        in_thread(lambda: fut.result(20), lambda r: messagebox.showinfo("Astra Hub", r[1]))

    def rejoin_all(self):
        if not messagebox.askyesno("Astra Hub", "Close every Roblox window and join your private server again?"):
            return
        fut = RUN.call(ssb.rejoin, "rejoin asked")
        if fut is None:
            messagebox.showwarning("Astra Hub", "Start the bot first.")

    def acc_edit(self):
        n = self.selected()
        if not n:
            return
        c = ssb.account_cfg(n)
        w = tk.Toplevel(self)
        w.title(f"Account: {n}")
        w.transient(self)
        w.resizable(False, False)
        frm = ttk.Frame(w, padding=12)
        frm.pack(fill="both")
        watch = tk.BooleanVar(value=c.get("watch", True))
        ttk.Checkbutton(frm, text="Watchdog: alert / rejoin when this account stops answering", variable=watch).grid(
            row=0, column=0, columnspan=2, sticky="w")
        ttk.Label(frm, text="Chrome profile signed in to this account:").grid(row=1, column=0, sticky="w", pady=(10, 0))
        profs = chrome_profiles()
        names = ["(default)"] + [f"{name}  [{folder}]" for folder, name in profs]
        cur = c.get("chrome_profile") or ""
        prof = tk.StringVar(value=next((f"{nm}  [{fd}]" for fd, nm in profs if fd == cur), cur or "(default)"))
        ttk.Combobox(frm, textvariable=prof, values=names, width=40).grid(row=1, column=1, sticky="w", pady=(10, 0))
        ttk.Label(frm, text="Private server link (empty = the main one):").grid(row=2, column=0, sticky="w", pady=(10, 0))
        link = tk.StringVar(value=c.get("link", ""))
        ttk.Entry(frm, textvariable=link, width=43, show="•").grid(row=2, column=1, sticky="w", pady=(10, 0))

        def save():
            p = prof.get().strip()
            if p == "(default)":
                p = ""
            elif p.endswith("]") and "[" in p:
                p = p[p.rindex("[") + 1:-1]
            if link.get().strip() and not ssb.launch_url(link.get()):
                messagebox.showwarning("Astra Hub", "That doesn't look like a private server link.", parent=w)
                return
            c.update(watch=watch.get(), chrome_profile=p, link=link.get().strip())
            ssb.bot.save()
            w.destroy()
        ttk.Button(frm, text="Save", command=save).grid(row=3, column=1, sticky="e", pady=(14, 0))

    # --- StatMonitor: the same image the webhook posts, live in the window (any account, 1-24 h)
    def _stats_tab(self, nb):
        f = ttk.Frame(nb, padding=6)
        nb.add(f, text="StatMonitor")
        bar = ttk.Frame(f)
        bar.pack(fill="x")
        ttk.Label(bar, text="Account:").pack(side="left")
        self.sm_acc = tk.StringVar()
        self.sm_accbox = ttk.Combobox(bar, textvariable=self.sm_acc, width=22, state="readonly")
        self.sm_accbox.pack(side="left", padx=(4, 12))
        ttk.Label(bar, text="Hours:").pack(side="left")
        self.sm_hours = tk.StringVar(value="1")
        ttk.Combobox(bar, textvariable=self.sm_hours, values=["1", "3", "6", "12", "24"], width=4,
                     state="readonly").pack(side="left", padx=(4, 12))
        ttk.Button(bar, text="Refresh", command=self.sm_refresh).pack(side="left")
        ttk.Button(bar, text="Save PNG...", command=self.sm_save).pack(side="left", padx=6)
        self.sm_auto = tk.BooleanVar(value=True)
        ttk.Checkbutton(bar, text="Auto refresh (1 min)", variable=self.sm_auto).pack(side="left", padx=6)
        self.sm_info = ttk.Label(bar, foreground="#a09caa")
        self.sm_info.pack(side="right")
        self.sm_canvas = tk.Label(f, background="#1e1f22")
        self.sm_canvas.pack(fill="both", expand=True, pady=(6, 0))
        self.sm_png = None
        self.sm_img = None
        self.sm_acc.trace_add("write", lambda *_: self.sm_refresh())
        self.sm_hours.trace_add("write", lambda *_: self.sm_refresh())
        self.sm_canvas.bind("<Configure>", lambda e: self.sm_show())
        self.after(1500, self.sm_loop)

    def sm_accounts(self):
        accs = ssb.accounts()
        names = [a["name"] for a in accs]
        self.sm_tags = {a["name"]: a.get("tag", "") for a in accs}
        if list(self.sm_accbox["values"]) != names:
            self.sm_accbox["values"] = names
        if names and self.sm_acc.get() not in names:
            self.sm_acc.set(names[0])

    def sm_refresh(self):
        self.sm_accounts()
        name = self.sm_acc.get()
        if not name:
            self.sm_info.configure(text="No account has run Astra yet.")
            return
        tag, hours = self.sm_tags.get(name, ""), float(self.sm_hours.get() or 1)

        def done(png):
            if isinstance(png, dict):
                png = None
            self.sm_png = png
            self.sm_info.configure(text=(time.strftime("%H:%M:%S") + "  " + name) if png else
                                   f"No stats for {name} yet (Astra has to run a few minutes).")
            self.sm_show()
        in_thread(lambda: ssb.statmonitor.render(ssb.POLLENIX_BRIDGE, hours, tag), done)

    def sm_show(self):
        if not self.sm_png:
            self.sm_canvas.configure(image="")
            return
        try:
            import io
            from PIL import Image, ImageTk
            img = Image.open(io.BytesIO(self.sm_png))
            w, h = max(50, self.sm_canvas.winfo_width() - 4), max(50, self.sm_canvas.winfo_height() - 4)
            sc = min(w / img.width, h / img.height, 1.0)
            if sc < 1.0:
                img = img.resize((int(img.width * sc), int(img.height * sc)), Image.LANCZOS)
            self.sm_img = ImageTk.PhotoImage(img)
            self.sm_canvas.configure(image=self.sm_img)
        except Exception as e:
            print("StatMonitor view:", repr(e))

    def sm_save(self):
        if not self.sm_png:
            return
        from tkinter import filedialog
        p = filedialog.asksaveasfilename(defaultextension=".png", initialfile=f"statmonitor_{self.sm_acc.get()}.png",
                                         filetypes=[("PNG", "*.png")])
        if p:
            Path(p).write_bytes(self.sm_png)

    def sm_loop(self):
        if self.sm_auto.get() and self.state() != "withdrawn":
            self.sm_refresh()
        self.after(60000, self.sm_loop)

    # --- settings
    def _settings_tab(self, nb):
        f = ttk.Frame(nb, padding=10)
        nb.add(f, text="Settings")
        cfg = ssb.bot.cfg
        r = 0
        ttk.Label(f, text="Discord", font=("Segoe UI", 10, "bold")).grid(row=r, column=0, sticky="w"); r += 1
        self.tok = tk.StringVar(value="")
        self.own = tk.StringVar(value=str(ssb.OWNER_ID or ""))
        ttk.Label(f, text="Bot token:").grid(row=r, column=0, sticky="w")
        ttk.Entry(f, textvariable=self.tok, width=50, show="•").grid(row=r, column=1, sticky="w")
        ttk.Label(f, text="(set)" if ssb.TOKEN else "(missing)", foreground="#a09caa").grid(row=r, column=2, sticky="w"); r += 1
        ttk.Label(f, text="Your Discord user id:").grid(row=r, column=0, sticky="w")
        ttk.Entry(f, textvariable=self.own, width=50).grid(row=r, column=1, sticky="w"); r += 1
        ttk.Label(f, text="Watchdog", font=("Segoe UI", 10, "bold")).grid(row=r, column=0, sticky="w", pady=(12, 0)); r += 1
        self.wd = tk.BooleanVar(value=cfg.get("watchdog", False))
        ttk.Checkbutton(f, text="Rejoin the private server when Roblox crashes / freezes / disconnects", variable=self.wd).grid(
            row=r, column=0, columnspan=2, sticky="w"); r += 1
        self.wdm = tk.IntVar(value=int(cfg.get("watchdog_minutes", 4)))
        ttk.Label(f, text="Minutes without a heartbeat:").grid(row=r, column=0, sticky="w")
        ttk.Spinbox(f, from_=2, to=60, textvariable=self.wdm, width=6).grid(row=r, column=1, sticky="w"); r += 1
        self.link = tk.StringVar(value=cfg.get("private_link", ""))
        ttk.Label(f, text="Private server link (main):").grid(row=r, column=0, sticky="w")
        ttk.Entry(f, textvariable=self.link, width=50, show="•").grid(row=r, column=1, sticky="w"); r += 1
        ttk.Label(f, text="Reports", font=("Segoe UI", 10, "bold")).grid(row=r, column=0, sticky="w", pady=(12, 0)); r += 1
        self.sm = tk.BooleanVar(value=cfg.get("statmonitor", True))
        ttk.Checkbutton(f, text="Hourly StatMonitor image", variable=self.sm).grid(row=r, column=0, columnspan=2, sticky="w"); r += 1
        self.ev = tk.BooleanVar(value=cfg.get("events", True))
        ttk.Checkbutton(f, text="Bot events (online / offline, live view...)", variable=self.ev).grid(row=r, column=0, columnspan=2, sticky="w"); r += 1
        ttk.Label(f, text="Windows", font=("Segoe UI", 10, "bold")).grid(row=r, column=0, sticky="w", pady=(12, 0)); r += 1
        self.auto = tk.BooleanVar(value=self.startup_file().exists())
        ttk.Checkbutton(f, text="Start Astra Hub with Windows (and start the bot)", variable=self.auto).grid(row=r, column=0, columnspan=2, sticky="w"); r += 1
        ttk.Button(f, text="Save", command=self.save_settings).grid(row=r, column=1, sticky="e", pady=(14, 0))

    def startup_file(self) -> Path:
        return Path(os.path.expandvars(r"%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup")) / "AstraHub.cmd"

    def save_settings(self):
        cfg = ssb.bot.cfg
        if self.link.get().strip() and not ssb.launch_url(self.link.get()):
            messagebox.showwarning("Astra Hub", "That doesn't look like a private server link.")
            return
        cfg.update(watchdog=self.wd.get(), watchdog_minutes=int(self.wdm.get()), private_link=self.link.get().strip(),
                   statmonitor=self.sm.get(), events=self.ev.get())
        ssb.bot.save()
        changed_login = False
        if self.tok.get().strip() or (self.own.get().strip() and self.own.get().strip() != str(ssb.OWNER_ID)):
            lines = []
            try:
                lines = [l for l in SETTINGS.read_text(encoding="utf-8").splitlines()
                         if not l.startswith(("DISCORD_TOKEN=", "OWNER_ID="))]
            except FileNotFoundError:
                pass
            tok = self.tok.get().strip() or ssb.TOKEN
            own = self.own.get().strip() or str(ssb.OWNER_ID)
            SETTINGS.write_text("\n".join([f"DISCORD_TOKEN={tok}", f"OWNER_ID={own}"] + lines) + "\n", encoding="utf-8")
            ssb.TOKEN, ssb.OWNER_ID = tok, int(own or 0)
            self.tok.set("")
            changed_login = True
        sf = self.startup_file()
        try:
            if self.auto.get():
                run = (f'"{sys.executable}"' if getattr(sys, "frozen", False)
                       else f'"{sys.executable}" "{os.path.abspath(__file__)}"')
                sf.write_text(f'@echo off\ncd /d "{APP_DIR}"\nstart "" {run} --autostart\n', encoding="utf-8")
            elif sf.exists():
                sf.unlink()
        except Exception as e:
            messagebox.showwarning("Astra Hub", f"Couldn't change the Windows start-up entry: {e}")
        messagebox.showinfo("Astra Hub", "Saved." + (" Restart the bot to log in with the new token." if changed_login else ""))

    # --- log
    def _log_tab(self, nb):
        f = ttk.Frame(nb, padding=4)
        nb.add(f, text="Log")
        self.log = tk.Text(f, height=10, wrap="word", font=("Consolas", 9), state="disabled")
        sb = ttk.Scrollbar(f, command=self.log.yview)
        self.log.configure(yscrollcommand=sb.set)
        sb.pack(side="right", fill="y")
        self.log.pack(fill="both", expand=True)

    def tick(self):
        st = RUN.status
        self.lbl.configure(text=f"Bot: {st}" + (f"  ·  {ssb.bot.user}" if st == "online" and ssb.bot.user else ""),
                           foreground={"online": "#8de7d0", "stopped": "#f0a2b0"}.get(st, "#f3cc8f"))
        chunks = []
        while not LOG_Q.empty():
            chunks.append(LOG_Q.get_nowait())
        if chunks:
            self.log.configure(state="normal")
            self.log.insert("end", "".join(chunks))
            if int(self.log.index("end-1c").split(".")[0]) > 3000:
                self.log.delete("1.0", "1000.0")
            self.log.see("end")
            self.log.configure(state="disabled")
        self.after(300, self.tick)

    # --- tray
    def to_tray(self):
        try:
            import pystray
            from PIL import Image, ImageDraw
        except Exception:
            if messagebox.askyesno("Astra Hub", "Quit Astra Hub? (the bot goes offline)"):
                self.quit_app()
            return
        if self.tray is None:
            img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
            try:
                img = Image.open(RES_DIR / "AstraMacro.png").convert("RGBA").resize((64, 64))
            except Exception:
                d = ImageDraw.Draw(img)
                d.polygon([(32,4),(40,24),(60,32),(40,40),(32,60),(24,40),(4,32),(24,24)], fill="#cdc1ec")
            menu = pystray.Menu(pystray.MenuItem("Open", lambda: self.after(0, self.from_tray), default=True),
                                pystray.MenuItem("Quit", lambda: self.after(0, self.quit_app)))
            self.tray = pystray.Icon("SSB", img, "Astra Hub", menu)
            threading.Thread(target=self.tray.run, daemon=True).start()
        self.withdraw()

    def from_tray(self):
        self.deiconify()
        self.lift()

    def quit_app(self):
        try:
            RUN.stop()
            time.sleep(1.5)
        except Exception:
            pass
        try:
            if self.tray:
                self.tray.stop()
        except Exception:
            pass
        os._exit(0)


def main():
    global app
    app = App()
    if ssb.TOKEN and ssb.OWNER_ID:
        app.after(800, RUN.start)
    if "--autostart" in sys.argv:
        app.after(1500, app.to_tray)
    app.mainloop()


if __name__ == "__main__":
    main()
