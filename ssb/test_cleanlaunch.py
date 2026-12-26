import cleanlaunch


def test_parse_env_block_skips_drive_entries():
    env = cleanlaunch.parse_env_block("=C:=C:\\x\0PATH=C:\\Windows\0USERNAME=imluk\0\0")
    assert env == {"PATH": "C:\\Windows", "USERNAME": "imluk"}


def test_filtered_env_drops_packaged_app_keys():
    src = {"PATH": "C:\\Users\\u\\AppData\\Local\\Temp\\_MEI1234;C:\\Windows", "_MEIPASS2": "x",
           "_PYI_APPLICATION_HOME_DIR": "x", "WEBVIEW2_USER_DATA_FOLDER": "x", "USERNAME": "imluk"}
    env = cleanlaunch.filtered_env(src)
    assert env == {"PATH": "C:\\Windows", "USERNAME": "imluk"}


def test_launch_uses_clean_env(monkeypatch):
    seen = {}
    monkeypatch.setattr(cleanlaunch, "is_admin", lambda: False)
    monkeypatch.setattr(cleanlaunch, "user_env", lambda: {"PATH": "C:\\Windows"})

    def fake_popen(args, **kw):
        seen.update(kw, args=args)
    monkeypatch.setattr(cleanlaunch.subprocess, "Popen", fake_popen)
    assert cleanlaunch.launch(["C:\\chrome\\chrome.exe", "https://www.roblox.com"]) == "clean-env"
    assert seen["env"] == {"PATH": "C:\\Windows"}
    assert seen["creationflags"] & cleanlaunch.CREATE_BREAKAWAY_FROM_JOB


def test_launch_retries_without_breakaway(monkeypatch):
    calls = []
    monkeypatch.setattr(cleanlaunch, "is_admin", lambda: False)
    monkeypatch.setattr(cleanlaunch, "user_env", lambda: None)

    def fake_popen(args, **kw):
        calls.append(kw["creationflags"])
        if kw["creationflags"] & cleanlaunch.CREATE_BREAKAWAY_FROM_JOB:
            raise OSError("access denied")
    monkeypatch.setattr(cleanlaunch.subprocess, "Popen", fake_popen)
    assert cleanlaunch.launch(["C:\\chrome\\chrome.exe"]) == "clean-env-in-job"
    assert len(calls) == 2
