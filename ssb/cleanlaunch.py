"""Start a program the way Explorer would: as the normal user, with a fresh environment.

Why: Chrome started by the Hub inherited the Hub's process (environment of the packaged app, and admin
rights when the Hub was run as administrator). Roblox started from that Chrome quit before it wrote a
log, while the same link opened from a Chrome started by hand worked. Chrome and everything it launches
now get the user's own environment, a normal (not elevated) token when the Hub is elevated, and leave the
Hub's job object when Windows allows it.
"""
from __future__ import annotations

import os
import subprocess
import sys

# keys a packaged Python app / WebView adds to its own environment; never hand them to Chrome or Roblox
_DROP_PREFIXES = ("_PYI", "_MEI", "PYINSTALLER", "PYTHON", "TCL_", "TK_", "WEBVIEW2", "QT_", "PYWEBVIEW")

CREATE_NEW_PROCESS_GROUP = 0x00000200
CREATE_UNICODE_ENVIRONMENT = 0x00000400
CREATE_BREAKAWAY_FROM_JOB = 0x01000000


def parse_env_block(block: str) -> dict[str, str]:
    """'A=1\\0B=2\\0\\0' -> {'A': '1', 'B': '2'}; skips the hidden '=C:=C:\\\\' style entries."""
    env: dict[str, str] = {}
    for item in block.split("\0"):
        if not item:
            continue
        key, sep, value = item.partition("=")
        if sep and key:
            env[key] = value
    return env


def filtered_env(src: dict[str, str] | None = None) -> dict[str, str]:
    """Fallback when Windows can't build a fresh block: drop the packaged app's own keys and PATH parts."""
    src = dict(os.environ if src is None else src)
    env = {k: v for k, v in src.items() if not k.upper().startswith(_DROP_PREFIXES)}
    for key in [k for k in env if k.upper() == "PATH"]:
        parts = [p for p in env[key].split(os.pathsep) if p and "_MEI" not in p]
        env[key] = os.pathsep.join(parts)
    return env


if sys.platform == "win32":
    import ctypes
    from ctypes import wintypes

    _k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    _a32 = ctypes.WinDLL("advapi32", use_last_error=True)
    _u32 = ctypes.WinDLL("user32", use_last_error=True)
    _env = ctypes.WinDLL("userenv", use_last_error=True)
    _sh32 = ctypes.WinDLL("shell32", use_last_error=True)

    TOKEN_QUERY, TOKEN_DUPLICATE, TOKEN_ASSIGN_PRIMARY = 0x0008, 0x0002, 0x0001
    TOKEN_ADJUST_DEFAULT, TOKEN_ADJUST_SESSIONID = 0x0080, 0x0100
    PROCESS_QUERY_INFORMATION = 0x0400
    MAXIMUM_ALLOWED = 0x02000000

    class STARTUPINFOW(ctypes.Structure):
        _fields_ = [("cb", wintypes.DWORD), ("lpReserved", wintypes.LPWSTR), ("lpDesktop", wintypes.LPWSTR),
                    ("lpTitle", wintypes.LPWSTR), ("dwX", wintypes.DWORD), ("dwY", wintypes.DWORD),
                    ("dwXSize", wintypes.DWORD), ("dwYSize", wintypes.DWORD), ("dwXCountChars", wintypes.DWORD),
                    ("dwYCountChars", wintypes.DWORD), ("dwFillAttribute", wintypes.DWORD),
                    ("dwFlags", wintypes.DWORD), ("wShowWindow", wintypes.WORD), ("cbReserved2", wintypes.WORD),
                    ("lpReserved2", ctypes.c_void_p), ("hStdInput", wintypes.HANDLE),
                    ("hStdOutput", wintypes.HANDLE), ("hStdError", wintypes.HANDLE)]

    class PROCESS_INFORMATION(ctypes.Structure):
        _fields_ = [("hProcess", wintypes.HANDLE), ("hThread", wintypes.HANDLE),
                    ("dwProcessId", wintypes.DWORD), ("dwThreadId", wintypes.DWORD)]

    # 64-bit handles: declare the signatures so ctypes doesn't cut them to 32 bits
    _H, _D, _B = wintypes.HANDLE, wintypes.DWORD, wintypes.BOOL
    _k32.GetCurrentProcess.restype = _H
    _k32.OpenProcess.restype, _k32.OpenProcess.argtypes = _H, [_D, _B, _D]
    _k32.CloseHandle.argtypes = [_H]
    _u32.GetShellWindow.restype = wintypes.HWND
    _u32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(_D)]
    _a32.OpenProcessToken.argtypes = [_H, _D, ctypes.POINTER(_H)]
    _a32.DuplicateTokenEx.argtypes = [_H, _D, ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.POINTER(_H)]
    _env.CreateEnvironmentBlock.argtypes = [ctypes.POINTER(ctypes.c_void_p), _H, _B]
    _env.DestroyEnvironmentBlock.argtypes = [ctypes.c_void_p]
    _a32.CreateProcessWithTokenW.argtypes = [_H, _D, wintypes.LPCWSTR, wintypes.LPWSTR, _D, ctypes.c_void_p,
                                             wintypes.LPCWSTR, ctypes.POINTER(STARTUPINFOW),
                                             ctypes.POINTER(PROCESS_INFORMATION)]

    def is_admin() -> bool:
        try:
            return bool(_sh32.IsUserAnAdmin())
        except Exception:
            return False

    def _block_from_token(token) -> tuple[ctypes.c_void_p, dict[str, str]] | None:
        ptr = ctypes.c_void_p()
        if not _env.CreateEnvironmentBlock(ctypes.byref(ptr), token, False):
            return None
        # read the double-NUL terminated wide-char block
        chars = ctypes.cast(ptr, ctypes.POINTER(ctypes.c_wchar))
        out, i = [], 0
        while i < 1_000_000:
            if chars[i] == "\0" and chars[i + 1] == "\0":
                out.append(chars[i])
                break
            out.append(chars[i])
            i += 1
        return ptr, parse_env_block("".join(out))

    def user_env() -> dict[str, str] | None:
        """The user's environment fresh from the registry (what a program started by Explorer gets)."""
        token = wintypes.HANDLE()
        if not _a32.OpenProcessToken(_k32.GetCurrentProcess(), TOKEN_QUERY | TOKEN_DUPLICATE,
                                     ctypes.byref(token)):
            return None
        try:
            got = _block_from_token(token)
            if not got:
                return None
            ptr, env = got
            _env.DestroyEnvironmentBlock(ptr)
            return env or None
        finally:
            _k32.CloseHandle(token)

    def _launch_as_shell_user(cmdline: str, cwd: str | None) -> bool:
        """Hub is elevated: start the program with Explorer's (normal) token and environment."""
        hwnd = _u32.GetShellWindow()
        if not hwnd:
            return False
        pid = wintypes.DWORD()
        _u32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        proc = _k32.OpenProcess(PROCESS_QUERY_INFORMATION, False, pid.value)
        if not proc:
            return False
        shell_tok, prim = wintypes.HANDLE(), wintypes.HANDLE()
        try:
            if not _a32.OpenProcessToken(proc, TOKEN_DUPLICATE, ctypes.byref(shell_tok)):
                return False
            access = TOKEN_QUERY | TOKEN_ASSIGN_PRIMARY | TOKEN_DUPLICATE | TOKEN_ADJUST_DEFAULT | TOKEN_ADJUST_SESSIONID
            if not _a32.DuplicateTokenEx(shell_tok, access, None, 2, 1, ctypes.byref(prim)):   # impersonation, primary
                return False
            got = _block_from_token(prim)
            env_ptr = got[0] if got else None
            si = STARTUPINFOW()
            si.cb = ctypes.sizeof(si)
            pi = PROCESS_INFORMATION()
            buf = ctypes.create_unicode_buffer(cmdline)
            ok = _a32.CreateProcessWithTokenW(prim, 0, None, buf,
                                              CREATE_UNICODE_ENVIRONMENT | CREATE_NEW_PROCESS_GROUP,
                                              env_ptr, cwd, ctypes.byref(si), ctypes.byref(pi))
            if env_ptr:
                _env.DestroyEnvironmentBlock(env_ptr)
            if ok:
                _k32.CloseHandle(pi.hProcess)
                _k32.CloseHandle(pi.hThread)
            return bool(ok)
        finally:
            for h in (shell_tok, prim):
                if h:
                    _k32.CloseHandle(h)
            _k32.CloseHandle(proc)
else:   # tests / non-Windows
    def is_admin() -> bool:
        return False

    def user_env() -> dict[str, str] | None:
        return None

    def _launch_as_shell_user(cmdline: str, cwd: str | None) -> bool:
        return False


def launch(args: list[str]) -> str:
    """Start args detached from the Hub. Returns how it was started; raises OSError if it couldn't."""
    cwd = os.path.dirname(args[0]) or None
    if is_admin():
        try:
            if _launch_as_shell_user(subprocess.list2cmdline(args), cwd):
                return "shell-user"
        except Exception:
            pass
    env = user_env() or filtered_env()
    flags = CREATE_NEW_PROCESS_GROUP
    try:
        subprocess.Popen(args, env=env, cwd=cwd, close_fds=True, creationflags=flags | CREATE_BREAKAWAY_FROM_JOB)
        return "clean-env"
    except OSError:
        subprocess.Popen(args, env=env, cwd=cwd, close_fds=True, creationflags=flags)   # job forbids breakaway
        return "clean-env-in-job"
