"""Append your checked phrase entries to Sogou's PhraseEdit.txt without touching existing lines.

Entries come from build_curated_phrases.py (your local/typos.txt, optional suffix rules).
Sogou only creates PhraseEdit.txt while its editor is open and deletes it after compiling into
sgim_phrases.bin, so the order matters:
  1. Close every Notepad window. Sogou settings > Advanced > Custom phrases > "Edit config file
     directly" (opens Notepad). Leave that Notepad open.
  2. Run this script. It backs up PhraseEdit.txt and rewrites it on disk (UTF-16LE BOM, CRLF).
  3. Close Notepad. Windows 11 Notepad reloads the file by itself; if it still shows the old text and
     asks to save, choose "Don't save". Sogou then compiles the file on disk.
Alternative: paste out/Sogou_Phrase_Append.txt at the end of the open Notepad, Ctrl+S, close.

Usage (from the repository root):
  python sogou_native/sync_phrase_edit.py --dry-run
  python sogou_native/sync_phrase_edit.py
  python sogou_native/sync_phrase_edit.py --suffix-rules
  python sogou_native/sync_phrase_edit.py --path "C:\\...\\PhraseEdit.txt"
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import sys
from datetime import datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
import build_curated_phrases as bcp  # noqa: E402

BACKUP_DIR = ROOT / "backups" / "phrase-edit"
ENTRY_RE = re.compile(r"^\s*([A-Za-z]+)\s*,\s*(\d+)\s*=(.*)$")


def candidate_paths() -> list[Path]:
    base = Path(os.environ.get("USERPROFILE", str(Path.home()))) / "AppData" / "LocalLow"
    paths = []
    users = base / "SogouPY.users"
    if users.is_dir():
        paths += [p / "PhraseEdit.txt" for p in users.iterdir() if p.is_dir()]
    paths.append(base / "SogouPY" / "PhraseEdit.txt")
    return paths


def find_phrase_edit() -> Path | None:
    found = [p for p in candidate_paths() if p.is_file()]
    if not found:
        return None
    return max(found, key=lambda p: p.stat().st_mtime)


def read_text(path: Path) -> tuple[str, str]:
    raw = path.read_bytes()
    if raw.startswith(b"\xff\xfe"):
        return raw[2:].decode("utf-16le"), "utf-16le"
    if raw.startswith(b"\xef\xbb\xbf"):
        return raw[3:].decode("utf-8"), "utf-8-sig"
    for enc in ("utf-8", "gb18030"):
        try:
            return raw.decode(enc), enc
        except UnicodeDecodeError:
            pass
    return raw.decode("utf-8", errors="replace"), "utf-8"


def parse_existing(text: str) -> dict[str, list[tuple[int, str]]]:
    existing: dict[str, list[tuple[int, str]]] = {}
    for line in text.splitlines():
        m = ENTRY_RE.match(line)
        if m:
            existing.setdefault(m.group(1).lower(), []).append((int(m.group(2)), m.group(3).strip()))
    return existing


def plan_additions(entries, existing):
    add, conflicts, present = [], [], 0
    for e in entries:
        have = existing.get(e.abbr, [])
        if any(phrase == e.phrase for _, phrase in have):
            present += 1
        elif any(pos == e.pos for pos, _ in have):
            conflicts.append((e, have))
        else:
            add.append(e)
    return add, conflicts, present


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--path", type=Path, help="explicit PhraseEdit.txt")
    ap.add_argument("--dry-run", action="store_true", help="report what would be appended, write nothing to Sogou")
    bcp.add_common_args(ap)
    args = ap.parse_args(argv)

    try:
        kept, rejected, errors, _ = bcp.build(args.typos, args.suffix_rules, args.suffix_words)
    except FileNotFoundError as e:
        print(f"ERROR {e}")
        return 2
    if errors:
        for e in errors:
            print("ERROR " + e)
        return 1
    bcp.write_outputs(kept, rejected)
    print(f"Exported {len(kept)} entries to {bcp.TAIL_FILE}")

    target = args.path or find_phrase_edit()
    if not target or not target.is_file():
        print("PhraseEdit.txt is not on disk right now (Sogou deletes it after compiling).")
        print("Open Sogou settings > Custom phrases > 'Edit config file directly', keep that Notepad")
        print("open, run this script again, then close Notepad WITHOUT saving.")
        print("Looked in: " + "; ".join(str(p) for p in candidate_paths()))
        return 3

    text, enc = read_text(target)
    add, conflicts, present = plan_additions(kept, parse_existing(text))
    print(f"Target: {target} (read as {enc})")
    print(f"Already present: {present}; to append: {len(add)}; skipped for clashing with your own entries: {len(conflicts)}")
    for e, have in conflicts[:20]:
        print(f"  clash {e.line()} vs existing {have}")
    if args.dry_run or not add:
        print("Dry run; nothing written." if args.dry_run else "Nothing to append.")
        return 0

    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    backup = BACKUP_DIR / f"PhraseEdit-{datetime.now():%Y%m%d-%H%M%S}.txt"
    shutil.copy2(target, backup)
    print(f"Backup: {backup}")

    body = text.replace("\r\n", "\n").rstrip("\n")
    new_text = body + "\n\n" + bcp.phrase_block(add).replace("\r\n", "\n")
    target.write_bytes(b"\xff\xfe" + new_text.replace("\n", "\r\n").encode("utf-16le"))
    print(f"Appended {len(add)} entries as UTF-16LE BOM + CRLF.")
    print("Now close the Sogou Notepad WITHOUT saving so Sogou compiles the file on disk.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
