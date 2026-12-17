"""Build the list of pinyin syllables that fast typists tend to type with two letters swapped.

Output: fuzzy/pinyin-transpositions.tsv, a ranked list of (typo, correct syllable) pairs meant for
Sogou's own fuzzy-pinyin setting, which applies a pair everywhere the syllable occurs.

Model
  * Error type: two adjacent letters inside one syllable typed in the wrong order
    ("zhong" -> "zhogn", "hang" -> "hagn"). This is the dominant fast-typing slip; omissions and
    insertions are not modelled here.
  * Keyboard: QWERTY, touch-typing finger assignment. A swap is most likely when the two letters are
    typed by different hands (the second hand fires before the first finishes), less likely across
    fingers of one hand (a roll), and rare on the same finger.
        different hands 1.0, same hand different fingers 0.4, same finger 0.05
  * Frequency: how often the syllable is typed, approximated by the summed weights of the characters
    that read it in rime-ice cn_dicts/8105.dict.yaml (GPL-3.0, downloaded, not stored here).
  * score = syllable frequency share x swap weight

Filters (a pair is dropped when the typo would change what correct input means)
  * the typo is itself a valid syllable ("an" -> "na")
  * the typo spells completely as several syllables
  * the typo is the start of a longer valid syllable (it would interfere while typing that syllable)
  * the typo is valid unfinished pinyin: whole syllables followed by the start of another
    ("zeh" = "ze" + "h..."), so it already means something mid-word
  * two different syllables produce the same typo (ambiguous)

Usage (from the repository root):
    python fuzzy/build_transpositions.py            # downloads the character list if needed
    python fuzzy/build_transpositions.py --top 200
"""

from __future__ import annotations

import argparse
import sys
import urllib.request
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "sogou_native"))
from pinyin import SYLLABLES, is_full_pinyin  # noqa: E402

DATA = ROOT / "data" / "8105.dict.yaml"
URL = "https://raw.githubusercontent.com/iDvel/rime-ice/main/cn_dicts/8105.dict.yaml"
OUT = Path(__file__).resolve().parent / "pinyin-transpositions.tsv"

FINGER = {}
for keys, finger in (("qaz", "L5"), ("wsx", "L4"), ("edc", "L3"), ("rfvtgb", "L2"),
                     ("yhnujm", "R2"), ("ik", "R3"), ("ol", "R4"), ("p", "R5")):
    for k in keys:
        FINGER[k] = finger

WEIGHT_CROSS_HAND = 1.0
WEIGHT_SAME_HAND = 0.4
WEIGHT_SAME_FINGER = 0.05


def swap_weight(a: str, b: str) -> tuple[float, str]:
    fa, fb = FINGER[a], FINGER[b]
    if fa[0] != fb[0]:
        return WEIGHT_CROSS_HAND, f"{fa[0]}{fb[0]}"
    if fa != fb:
        return WEIGHT_SAME_HAND, f"{fa[0]}{fb[0]} roll"
    return WEIGHT_SAME_FINGER, f"{fa[0]}{fb[0]} same finger"


def load_frequencies() -> dict[str, float]:
    if not DATA.is_file():
        DATA.parent.mkdir(exist_ok=True)
        print(f"Downloading {URL}")
        with urllib.request.urlopen(URL, timeout=60) as r:
            DATA.write_bytes(r.read())
    freq: dict[str, float] = defaultdict(float)
    body = False
    for line in DATA.read_text(encoding="utf-8").splitlines():
        if line.strip() == "...":
            body = True
            continue
        if not body or not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) >= 2 and parts[1] in SYLLABLES:
            w = float(parts[2]) if len(parts) >= 3 and parts[2].strip().isdigit() else 1.0
            freq[parts[1]] += w
    total = sum(freq.values()) or 1.0
    return {s: freq.get(s, 0.0) / total for s in SYLLABLES}


def is_unfinished_pinyin(text: str, prefixes: set[str]) -> bool:
    """True when text = one or more whole syllables + the beginning of another syllable."""
    n = len(text)
    reach = [False] * (n + 1)
    reach[0] = True
    for i in range(n):
        if not reach[i]:
            continue
        for j in range(i + 1, n + 1):
            if text[i:j] in SYLLABLES:
                reach[j] = True
    return any(reach[k] and 0 < k < n and (text[k:] in prefixes or text[k:] in SYLLABLES) for k in range(1, n))


def build(freq: dict[str, float]):
    prefixes = {s[:i] for s in SYLLABLES for i in range(1, len(s))}
    candidates = defaultdict(list)
    for syl in SYLLABLES:
        for i in range(len(syl) - 1):
            a, b = syl[i], syl[i + 1]
            if a == b:
                continue
            typo = syl[:i] + b + a + syl[i + 2:]
            weight, hands = swap_weight(a, b)
            candidates[typo].append((syl, f"{a}{b}->{b}{a}", hands, weight))
    rows, dropped = [], defaultdict(int)
    for typo, options in candidates.items():
        correct = {o[0] for o in options}
        if typo in SYLLABLES:
            dropped["typo is a valid syllable"] += 1
            continue
        if is_full_pinyin(typo):
            dropped["typo spells as several syllables"] += 1
            continue
        if typo in prefixes:
            dropped["typo starts a longer syllable"] += 1
            continue
        if is_unfinished_pinyin(typo, prefixes):
            dropped["typo is valid unfinished pinyin"] += 1
            continue
        if len(correct) > 1:
            dropped["ambiguous: several syllables give this typo"] += 1
            continue
        syl, swap, hands, weight = max(options, key=lambda o: o[3])
        rows.append((freq[syl] * weight, typo, syl, swap, hands, weight, freq[syl]))
    rows.sort(key=lambda r: (-r[0], r[1]))
    return rows, dropped


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--top", type=int, default=150, help="rows to keep (default 150)")
    args = ap.parse_args(argv)
    rows, dropped = build(load_frequencies())
    rows = rows[: args.top]
    with OUT.open("w", encoding="utf-8", newline="\n") as f:
        f.write("# Pinyin syllables most often typed with two adjacent letters swapped, highest score first.\n")
        f.write("# Generated by fuzzy/build_transpositions.py (model and filters are documented there).\n")
        f.write("# Apply chosen pairs in Sogou's own fuzzy-pinyin setting; see prompts/05-fuzzy-pinyin.md.\n")
        f.write("# score = syllable frequency share x swap weight (cross-hand 1.0, same-hand roll 0.4, same finger 0.05)\n")
        f.write("rank\ttypo\tcorrect\tswap\thands\tweight\tsyllable_share\tscore\n")
        for i, (score, typo, syl, swap, hands, weight, share) in enumerate(rows, 1):
            f.write(f"{i}\t{typo}\t{syl}\t{swap}\t{hands}\t{weight}\t{share:.5f}\t{score:.5f}\n")
    print(f"Wrote {OUT} ({len(rows)} pairs)")
    for why, n in sorted(dropped.items()):
        print(f"  dropped {n:4d}: {why}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
