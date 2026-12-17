"""Teach Sogou Pinyin the English words YOU use, through its own learning path.

Sogou learns an English word when it is typed letter by letter in Chinese mode and committed with
Enter. This script does exactly that with real key presses (SendInput with hardware scan codes,
never KEYEVENTF_UNICODE, which would bypass the input method).

Where the words come from is up to you: a plain text file, one word per line, in the capitalisation
you want (PyTorch, LaTeX). build_wordlist.py can draft one from your own documents, and
prompts/english-typing/words.md lets your AI agent build it with you. No list is built in, because a
list that is not yours makes Sogou prefer words you do not type (learning "specialization" can push
"specialized" down in Sogou's English suggestions).

Typing target: by default the script opens its own small window and types there; the window closes
by itself when the run ends or stops, so nothing is left open. --target notepad uses Notepad instead.

Safety and resuming: before every key it checks that the target window is still in front and that
Esc is not pressed; either stops the run at once. Words already typed are recorded in
local/feed-progress.json, so running the same command again continues where it stopped.

Examples (from the repository root):
    python sogou_native/feed_sogou_english.py --probe --dry-run
    python sogou_native/feed_sogou_english.py --file local/words.txt --dry-run
    python sogou_native/feed_sogou_english.py --file local/words.txt
    python sogou_native/feed_sogou_english.py --file local/words.txt --verify-only
"""

from __future__ import annotations

import argparse
import ctypes
import json
import os
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
from pinyin import min_pinyin_syllables  # noqa: E402

LOCAL = ROOT / "local"
DEFAULT_LIST = LOCAL / "words.txt"
PROGRESS_FILE = LOCAL / "feed-progress.json"
PROBE_WORDS = ["PyTorch", "LaTeX", "GitHub"]
NOTEPAD_TITLES = ("Notepad", "\u8bb0\u4e8b\u672c")
WINDOW_TITLE = "Sogou word feeder - keep this window in front (Esc stops)"
KEY_DELAY_S = 0.015
WORD_GAP_S = 0.25
COUNTDOWN_S = 3

VK_LSHIFT = 0xA0
VK_RETURN = 0x0D
VK_ESCAPE = 0x1B
KEYEVENTF_KEYUP = 0x0002
INPUT_KEYBOARD = 1
MAPVK_VK_TO_VSC = 0

TARGET = {"mode": "window", "hwnd": None}


class AbortRun(Exception):
    pass


# ---------------------------------------------------------------- word lists
def read_wordlist(name) -> list[str]:
    path = Path(name)
    if not path.is_absolute() and not path.exists():
        path = ROOT / name
    words = []
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        line = line.split("#", 1)[0].strip()
        if line:
            words.append(line)
    return words


def select_words(args) -> list[str]:
    chosen: list[str] = []
    if args.probe:
        chosen += PROBE_WORDS
    for f in args.file or []:
        chosen += read_wordlist(f)
    if args.words:
        chosen += [w.strip() for w in args.words.split(",") if w.strip()]
    if not chosen and not args.probe and DEFAULT_LIST.is_file():
        print(f"No list given; using {DEFAULT_LIST}")
        chosen = read_wordlist(DEFAULT_LIST)
    seen, out = set(), []
    for w in chosen:
        if w not in seen:
            seen.add(w)
            out.append(w)
    return out


# ---------------------------------------------------------------- learned words and progress
def sogou_profile_dirs() -> list[Path]:
    base = Path(os.environ.get("USERPROFILE", str(Path.home()))) / "AppData" / "LocalLow"
    dirs = []
    if (base / "SogouPY").is_dir():
        dirs.append(base / "SogouPY")
    users = base / "SogouPY.users"
    if users.is_dir():
        dirs += sorted(p for p in users.iterdir() if p.is_dir())
    return dirs


def eng_usr_files() -> list[Path]:
    files = [d / "sgim_eng_usr.bin" for d in sogou_profile_dirs() if (d / "sgim_eng_usr.bin").is_file()]
    return sorted(files, key=lambda p: p.stat().st_mtime, reverse=True)


def learned_words(path: Path) -> set[str]:
    text = path.read_bytes().decode("utf-16le", errors="ignore")
    return set(re.findall(r"[A-Za-z][A-Za-z]+", text))


def load_progress() -> dict:
    try:
        return json.loads(PROGRESS_FILE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def save_progress(progress: dict):
    LOCAL.mkdir(exist_ok=True)
    PROGRESS_FILE.write_text(json.dumps(progress, indent=0, sort_keys=True), encoding="utf-8")


# ---------------------------------------------------------------- planning
def classify(words: list[str], learned: set[str], typed: set[str], force: bool):
    """Split words into those to type and those to skip.

    Shadow rule: all-lowercase words are skipped when they spell as at most two pinyin syllables
    (e.g. "women", "time"); canonical-case terms such as CUDA or ReLU, which need Shift to type,
    are skipped only when they spell as a single syllable (e.g. GAN, which would compete with gan).
    """
    feed, skipped = [], []
    for w in words:
        if not re.fullmatch(r"[A-Za-z]+", w):
            skipped.append((w, "has non-letters (digits, '-' or '.' act as Sogou selection keys)"))
            continue
        k = min_pinyin_syllables(w)
        limit = 1 if any(c.isupper() for c in w) else 2
        if k is not None and k <= limit:
            skipped.append((w, f"spells as {k} pinyin syllable(s); would shadow Chinese input"))
            continue
        if not force and w in learned:
            skipped.append((w, "already learned with this exact case"))
            continue
        if not force and w in typed:
            skipped.append((w, "typed in an earlier run (local/feed-progress.json)"))
            continue
        feed.append(w)
    return feed, skipped


# ---------------------------------------------------------------- Win32 input
if sys.platform == "win32":
    from ctypes import wintypes

    ULONG_PTR = ctypes.c_size_t

    class KEYBDINPUT(ctypes.Structure):
        _fields_ = [("wVk", wintypes.WORD), ("wScan", wintypes.WORD), ("dwFlags", wintypes.DWORD),
                    ("time", wintypes.DWORD), ("dwExtraInfo", ULONG_PTR)]

    class MOUSEINPUT(ctypes.Structure):
        _fields_ = [("dx", wintypes.LONG), ("dy", wintypes.LONG), ("mouseData", wintypes.DWORD),
                    ("dwFlags", wintypes.DWORD), ("time", wintypes.DWORD), ("dwExtraInfo", ULONG_PTR)]

    class HARDWAREINPUT(ctypes.Structure):
        _fields_ = [("uMsg", wintypes.DWORD), ("wParamL", wintypes.WORD), ("wParamH", wintypes.WORD)]

    class _INPUTUNION(ctypes.Union):
        _fields_ = [("ki", KEYBDINPUT), ("mi", MOUSEINPUT), ("hi", HARDWAREINPUT)]

    class INPUT(ctypes.Structure):
        _anonymous_ = ("u",)
        _fields_ = [("type", wintypes.DWORD), ("u", _INPUTUNION)]

    user32 = ctypes.WinDLL("user32", use_last_error=True)
    user32.SendInput.argtypes = (wintypes.UINT, ctypes.POINTER(INPUT), ctypes.c_int)
    user32.SendInput.restype = wintypes.UINT
    user32.MapVirtualKeyW.argtypes = (wintypes.UINT, wintypes.UINT)
    user32.MapVirtualKeyW.restype = wintypes.UINT
    user32.GetForegroundWindow.restype = wintypes.HWND
    user32.GetWindowTextW.argtypes = (wintypes.HWND, wintypes.LPWSTR, ctypes.c_int)
    user32.GetAsyncKeyState.argtypes = (ctypes.c_int,)
    user32.GetAsyncKeyState.restype = ctypes.c_short
    user32.GetWindowThreadProcessId.argtypes = (wintypes.HWND, ctypes.POINTER(wintypes.DWORD))
    user32.GetWindowThreadProcessId.restype = wintypes.DWORD
    user32.GetKeyboardLayout.argtypes = (wintypes.DWORD,)
    user32.GetKeyboardLayout.restype = ctypes.c_void_p
    user32.GetAncestor.argtypes = (wintypes.HWND, wintypes.UINT)
    user32.GetAncestor.restype = wintypes.HWND

    LRESULT = ctypes.c_ssize_t
    WNDPROC = ctypes.WINFUNCTYPE(LRESULT, wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM)
    user32.GetWindowLongPtrW.argtypes = (wintypes.HWND, ctypes.c_int)
    user32.GetWindowLongPtrW.restype = ctypes.c_void_p
    user32.SetWindowLongPtrW.argtypes = (wintypes.HWND, ctypes.c_int, ctypes.c_void_p)
    user32.SetWindowLongPtrW.restype = ctypes.c_void_p
    user32.CallWindowProcW.argtypes = (ctypes.c_void_p, wintypes.HWND, wintypes.UINT, wintypes.WPARAM,
                                       wintypes.LPARAM)
    user32.CallWindowProcW.restype = LRESULT

GWLP_WNDPROC = -4
WM_SYSCOMMAND = 0x0112
SC_KEYMENU = 0xF100


def foreground_title() -> str:
    hwnd = user32.GetForegroundWindow()
    buf = ctypes.create_unicode_buffer(512)
    user32.GetWindowTextW(hwnd, buf, 512)
    return buf.value


def target_in_front() -> bool:
    if TARGET["mode"] == "window":
        fg = user32.GetForegroundWindow()
        return bool(fg) and int(fg) == TARGET["hwnd"]
    title = foreground_title()
    return any(t in title for t in NOTEPAD_TITLES)


def esc_pressed() -> bool:
    return bool(user32.GetAsyncKeyState(VK_ESCAPE) & 0x8000)


def guard():
    if esc_pressed():
        raise AbortRun("Esc pressed")
    if not target_in_front():
        raise AbortRun(f"focus left the typing window (foreground: {foreground_title()!r})")


def send_key(vk: int, up: bool):
    inp = INPUT()
    inp.type = INPUT_KEYBOARD
    inp.ki = KEYBDINPUT(vk, user32.MapVirtualKeyW(vk, MAPVK_VK_TO_VSC), KEYEVENTF_KEYUP if up else 0, 0, 0)
    if user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT)) != 1:
        raise AbortRun(f"SendInput failed (error {ctypes.get_last_error()})")


def tap(vk: int, shift: bool = False):
    guard()
    try:
        if shift:
            send_key(VK_LSHIFT, False)
            time.sleep(KEY_DELAY_S)
        send_key(vk, False)
        time.sleep(KEY_DELAY_S)
        send_key(vk, True)
        time.sleep(KEY_DELAY_S)
    finally:
        if shift:
            send_key(VK_LSHIFT, True)
            time.sleep(KEY_DELAY_S)


def type_word(word: str):
    for ch in word:
        tap(ord(ch.upper()), shift=ch.isupper())
    time.sleep(0.05)
    tap(VK_RETURN)
    time.sleep(0.05)
    tap(VK_RETURN)


def foreground_is_chinese_layout() -> bool:
    hwnd = user32.GetForegroundWindow()
    tid = user32.GetWindowThreadProcessId(hwnd, None)
    hkl = user32.GetKeyboardLayout(tid) or 0
    return (hkl & 0xFFFF) == 0x0804


def wait_for_target(timeout_s: float, stop: threading.Event | None = None):
    deadline = time.time() + timeout_s
    while time.time() < deadline:
        if stop is not None and stop.is_set():
            raise AbortRun("window closed")
        if target_in_front():
            return
        time.sleep(0.2)
    raise AbortRun("the typing window did not come to the front; click into it and run again")


def type_all(words: list[str], progress: dict, stop: threading.Event | None = None) -> tuple[int, str | None]:
    wait_for_target(30, stop)
    if not foreground_is_chinese_layout():
        print("Warning: the typing window does not use a Chinese (0804) keyboard layout; select Sogou now.")
    print("Switch Sogou to CHINESE mode in the typing window now, then take your hands off the keyboard.")
    for s in range(COUNTDOWN_S, 0, -1):
        print(f"  starting in {s}...")
        time.sleep(1)
        guard()
    done = 0
    try:
        for i, w in enumerate(words, 1):
            if stop is not None and stop.is_set():
                raise AbortRun("window closed")
            type_word(w)
            progress[w] = time.strftime("%Y-%m-%d %H:%M:%S")
            save_progress(progress)
            done = i
            print(f"  [{i}/{len(words)}] {w}")
            time.sleep(WORD_GAP_S)
    except AbortRun as e:
        return done, str(e)
    return done, None


def block_keyboard_menu(hwnd: int):
    """Stop the typing window's system menu from opening by keyboard.

    After some Sogou commits (e.g. "similarity", "latency", "hypothesis" + Enter) Windows sends this
    window WM_SYSCOMMAND/SC_KEYMENU although no Alt or F10 key is down. The next typed letter then acts
    as a menu mnemonic: the first letter of the following word is lost, "s" starts keyboard sizing and
    swallows the whole word, and "c" closes the window ("Stopped ...: window closed"). Swallowing
    SC_KEYMENU keeps every key in the text box; closing with the mouse still works.
    Returns the window procedure object, which must stay referenced while the window exists.
    """
    old = user32.GetWindowLongPtrW(hwnd, GWLP_WNDPROC)

    @WNDPROC
    def proc(h, msg, wparam, lparam):
        if msg == WM_SYSCOMMAND and (wparam & 0xFFF0) == SC_KEYMENU:
            return 0
        return user32.CallWindowProcW(old, h, msg, wparam, lparam)

    user32.SetWindowLongPtrW(hwnd, GWLP_WNDPROC, ctypes.cast(proc, ctypes.c_void_p))
    return proc


def feed_in_window(words: list[str], progress: dict) -> tuple[int, str | None]:
    import tkinter as tk

    root = tk.Tk()
    root.title(WINDOW_TITLE)
    root.geometry("640x240")
    root.attributes("-topmost", True)
    tk.Label(root, justify="left", anchor="w", text=(
        "Sogou is learning your words here.\n"
        "1. Click into the box below and switch Sogou to Chinese mode.\n"
        "2. Hands off the keyboard. Esc, clicking elsewhere or closing this window stops the run.\n"
        "This window closes by itself when the run ends.")).pack(fill="x", padx=10, pady=6)
    box = tk.Text(root, height=6)
    box.pack(fill="both", expand=True, padx=10, pady=6)
    root.update()
    root.lift()
    root.focus_force()
    box.focus_set()
    root.update()
    TARGET["mode"] = "window"
    TARGET["hwnd"] = int(root.wm_frame(), 16)
    menu_guard = block_keyboard_menu(TARGET["hwnd"])  # noqa: F841 (keeps the window procedure alive)

    stop = threading.Event()
    result = {"done": 0, "error": None}

    def worker():
        try:
            result["done"], result["error"] = type_all(words, progress, stop)
        except AbortRun as e:
            result["error"] = str(e)
        except Exception as e:  # report, never leave the window behind
            result["error"] = f"{type(e).__name__}: {e}"
        finally:
            stop.set()

    def on_close():
        stop.set()

    def poll():
        if stop.is_set() and not thread.is_alive():
            root.destroy()
        else:
            root.after(100, poll)

    root.protocol("WM_DELETE_WINDOW", on_close)
    thread = threading.Thread(target=worker, daemon=True)
    thread.start()
    root.after(100, poll)
    try:
        root.mainloop()
    finally:
        stop.set()
    return result["done"], result["error"]


def feed_in_notepad(words: list[str], progress: dict) -> tuple[int, str | None]:
    TARGET["mode"] = "notepad"
    subprocess.Popen(["notepad.exe"])
    print("Notepad is opening. Close it afterwards and choose Don't Save.")
    return type_all(words, progress)


def feed(words: list[str], target: str):
    if ctypes.sizeof(INPUT) != 40:
        raise SystemExit(f"Unexpected sizeof(INPUT)={ctypes.sizeof(INPUT)}; needs 64-bit Python (40 bytes).")
    progress = load_progress()
    if target == "window":
        try:
            done, error = feed_in_window(words, progress)
        except ImportError:
            print("tkinter is not available in this Python; falling back to Notepad.")
            done, error = feed_in_notepad(words, progress)
    else:
        done, error = feed_in_notepad(words, progress)
    if error:
        print(f"Stopped after {done}/{len(words)} words: {error}")
        print("Run the same command again to continue; words already typed are skipped.")
        return 2
    print(f"Typed {done} words.")
    return 0


# ---------------------------------------------------------------- main
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--file", action="append", help="word-list file, one word per line (repeatable); default local/words.txt")
    ap.add_argument("--words", help="extra comma-separated words")
    ap.add_argument("--probe", action="store_true", help="try three words first: PyTorch, LaTeX, GitHub")
    ap.add_argument("--target", choices=["window", "notepad"], default="window", help="where to type (default: own window)")
    ap.add_argument("--dry-run", action="store_true", help="print the plan, type nothing")
    ap.add_argument("--verify-only", action="store_true", help="report which selected words Sogou has learned")
    ap.add_argument("--force", action="store_true", help="type words even if already learned or typed before")
    ap.add_argument("--reset-progress", action="store_true", help="forget local/feed-progress.json")
    ap.add_argument("--eng-usr", type=Path, help="explicit sgim_eng_usr.bin path")
    args = ap.parse_args(argv)

    if args.reset_progress and PROGRESS_FILE.exists():
        PROGRESS_FILE.unlink()
        print(f"Removed {PROGRESS_FILE}")
    words = select_words(args)
    if not words:
        ap.error("no words: pass --file, --words or --probe (or create local/words.txt)")

    files = [args.eng_usr] if args.eng_usr else eng_usr_files()
    learned: set[str] = set()
    for f in files:
        got = learned_words(f)
        print(f"Scanned {f} ({len(got)} tokens, modified {time.ctime(f.stat().st_mtime)})")
        learned |= got
    if not files:
        print("No sgim_eng_usr.bin found; cannot skip learned words.")

    if args.verify_only:
        hit = [w for w in words if w in learned]
        miss = [w for w in words if w not in learned]
        print(f"Learned with exact case: {len(hit)}/{len(words)}")
        if miss:
            print("Not found: " + ", ".join(miss))
        print("Sogou may only flush sgim_eng_usr.bin after a while or when the IME process restarts.")
        return 0 if not miss else 1

    typed = set(load_progress())
    plan, skipped = classify(words, learned, typed, args.force)
    print(f"Selected {len(words)}, to type {len(plan)}, skipped {len(skipped)}")
    for w, why in skipped:
        print(f"  skip {w}: {why}")
    if args.dry_run:
        print("Would type: " + ", ".join(plan))
        return 0
    if sys.platform != "win32":
        raise SystemExit("Typing needs Windows; use --dry-run or --verify-only elsewhere.")
    if not plan:
        print("Nothing to type.")
        return 0
    return feed(plan, args.target)


if __name__ == "__main__":
    sys.exit(main())
