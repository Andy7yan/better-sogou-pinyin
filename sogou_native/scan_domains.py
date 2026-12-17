"""List hostnames that appear inside the local Sogou Pinyin installation (read-only).

Sogou versions differ in the servers they call, so the baseline sinkhole list in
scripts/sogou-common.ps1 may miss some on your machine. This scanner pulls hostnames out of the
Sogou program files, ProgramData and user profiles (ASCII and UTF-16 strings), keeps the
Sogou / Tencent-related ones and marks which are already covered.

It changes nothing. Your AI agent (prompts/01-audit.md) or you decide which NEW entries to copy
into config/extra-domains.txt.

    python sogou_native/scan_domains.py
    python sogou_native/scan_domains.py --root "D:\\Program Files (x86)\\SogouInput"
"""

from __future__ import annotations

import argparse
import collections
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COMMON_PS1 = ROOT / "scripts" / "sogou-common.ps1"
EXTRA = ROOT / "config" / "extra-domains.txt"

HOST_RE = re.compile(rb"[a-z0-9][a-z0-9\-.]{1,80}\.(?:com|cn|net|org)(?![a-z0-9])", re.I)
RELEVANT = re.compile(r"(sogou|sginput|gtimg|qq\.com|tencent|myqcloud|qcloud|soso|sogoucdn|vconew|jinshan|knfastpic|yuanqidesk)")
PROTECTED = {"qq.com", "www.qq.com", "weixin.qq.com", "wx.qq.com", "gtimg.com", "tencent.com", "sogou.com", "www.sogou.com"}
# General Tencent / QQ services an input method has no business with, but which the user may need elsewhere.
GENERAL_SERVICE = re.compile(r"^(mail|docs|pay|vip|news|photo|qzone|support|wpa1?|res\.wx|im|y|v|music|film|game|games|play|sj|xiezuo|yuanbao|iwan|cloud)\.(qq|tencent)\.com$")
MAX_FILE = 40_000_000


def default_roots() -> list[Path]:
    roots = []
    for base in (os.environ.get("ProgramFiles(x86)"), os.environ.get("ProgramFiles")):
        if base:
            roots.append(Path(base) / "SogouInput")
    if os.environ.get("ProgramData"):
        roots.append(Path(os.environ["ProgramData"]) / "SogouInput")
    windir = os.environ.get("SystemRoot", r"C:\Windows")
    roots += [Path(windir) / "SysWOW64" / "IME" / "SogouPY", Path(windir) / "System32" / "IME" / "SogouPY"]
    local_low = Path(os.environ.get("USERPROFILE", str(Path.home()))) / "AppData" / "LocalLow"
    roots += [local_low / "SogouPY", local_low / "SogouPY.users"]
    return [r for r in roots if r.is_dir()]


def known_domains() -> set[str]:
    known = set()
    text = COMMON_PS1.read_text(encoding="utf-8")
    m = re.search(r"\$script:HostsDomains\s*=\s*@\((.*?)\n\)", text, re.S)
    if m:
        known |= set(re.findall(r"'([a-z0-9.\-]+)'", m.group(1)))
    if EXTRA.is_file():
        for line in EXTRA.read_text(encoding="utf-8").splitlines():
            line = line.split("#", 1)[0].strip().lower()
            if line:
                known.add(line)
    return known


def scan(roots: list[Path]):
    count = collections.Counter()
    where = collections.defaultdict(set)
    for root in roots:
        for dirpath, _, files in os.walk(root):
            if "SGCefCache" in dirpath:
                continue
            for name in files:
                path = Path(dirpath) / name
                try:
                    if path.stat().st_size > MAX_FILE:
                        continue
                    data = path.read_bytes()
                except OSError:
                    continue
                for blob in (data, data.decode("utf-16le", "ignore").encode("ascii", "ignore")):
                    for raw in HOST_RE.findall(blob):
                        host = raw.decode("ascii", "ignore").lower().strip(".")
                        if RELEVANT.search(host):
                            count[host] += 1
                            where[host].add(name)
    return count, where


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--root", action="append", type=Path, help="scan this folder instead of the defaults (repeatable)")
    args = ap.parse_args(argv)
    roots = args.root or default_roots()
    if not roots:
        print("No Sogou folders found. Pass --root with the Sogou install folder.")
        return 1
    print("Scanning: " + "; ".join(str(r) for r in roots))
    known = known_domains()
    count, where = scan(roots)
    groups = {"NEW candidate": [], "already covered": [], "protected root (never block)": [], "general Tencent service (leave alone)": []}
    for host in sorted(count):
        if host in PROTECTED:
            groups["protected root (never block)"].append(host)
        elif host in known:
            groups["already covered"].append(host)
        elif GENERAL_SERVICE.match(host):
            groups["general Tencent service (leave alone)"].append(host)
        else:
            groups["NEW candidate"].append(host)
    for title, hosts in groups.items():
        print(f"\n[{title}] {len(hosts)}")
        for h in hosts:
            print(f"  {h:55s} hits={count[h]:<4d} in {', '.join(sorted(where[h]))[:70]}")
    print("\nReview NEW candidates before copying any into config/extra-domains.txt: keep only hosts that clearly")
    print("belong to the input method (pinyin, ime, sginput, telemetry, ads, update, promotion bundles).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
