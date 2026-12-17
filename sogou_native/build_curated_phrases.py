"""Check and build Sogou custom-phrase entries from YOUR typo list.

A custom phrase maps an abbreviation to a candidate: with "waht=what", typing waht in Chinese mode
offers "what". This tool does not decide which typos you need; it turns your list into Sogou's format
and refuses entries that would break normal typing.

Input
  local/typos.txt (or --typos FILE), one entry per line:
      typo=target            candidate position 1
      typo,2=target          candidate position 2
      teh,2=the  # @allow-override     entries of 3 letters or fewer need this marker
  Optional --suffix-rules: also generate targeted suffix typos for long words
      -tion -> -tino, -sion -> -sino, -bility -> -biliyt / -biltiy, -istic -> -isitc
  for words of 7+ letters from --suffix-words FILE, or by default from the 20,000 most frequent English
  words that are also in rime-ice's English dictionary.

Checks (an entry that fails is dropped and reported in out/curated_phrases_review.txt)
  * the typo is a real English word (frequency top 40,000 + rime-ice English dictionary)
  * the typo spells as pinyin (would shadow Chinese input)
  * one typo maps to two different targets
  * the abbreviation is not 2-16 lowercase letters (16 is an assumed Sogou limit)
  * 3-letter typos default to position 2 so Chinese initials keep the first slot

Needs data/ (python sogou_native/fetch_data.py). Output: out/Sogou_Phrase_Append.txt (UTF-16LE, CRLF),
which sync_phrase_edit.py appends to Sogou's PhraseEdit.txt.

    python sogou_native/build_curated_phrases.py --self-test
    python sogou_native/build_curated_phrases.py --suffix-rules --self-test
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
from pinyin import is_full_pinyin  # noqa: E402

DATA = ROOT / "data"
OUT = ROOT / "out"
FREQ_FILE = DATA / "frequency_dictionary_en_82_765.txt"
RIME_FILE = DATA / "en.dict.yaml"
DEFAULT_TYPOS = ROOT / "local" / "typos.txt"
EXAMPLE_TYPOS = ROOT / "examples" / "typos.example.txt"
TAIL_FILE = OUT / "Sogou_Phrase_Append.txt"
REVIEW_FILE = OUT / "curated_phrases_review.txt"

MIN_SUFFIX_WORD_LEN = 7
COMMON_TOP = 20_000
VOCAB_TOP = 40_000
MAX_ABBR_LEN = 16
SUFFIX_RULES = [
    ("bility", ["biliyt", "biltiy"]),
    ("istic", ["isitc"]),
    ("tion", ["tino"]),
    ("sion", ["sino"]),
]
SUFFIX_SELF_TEST = {"competitino": "competition", "evaluatino": "evaluation"}


@dataclass
class Entry:
    abbr: str
    pos: int
    phrase: str
    source: str
    override: bool = False

    def line(self) -> str:
        return f"{self.abbr},{self.pos}={self.phrase}"


# ---------------------------------------------------------------- vocabularies
def data_available() -> bool:
    return FREQ_FILE.is_file() and RIME_FILE.is_file()


def load_freq() -> list[str]:
    return [line.split()[0].lower() for line in FREQ_FILE.read_text(encoding="utf-8").splitlines() if line.split()]


def load_rime() -> set[str]:
    words, body = set(), False
    for line in RIME_FILE.read_text(encoding="utf-8").splitlines():
        if line.strip() == "...":
            body = True
            continue
        if body and "\t" in line and not line.startswith("#"):
            words.add(line.split("\t", 1)[0].strip().lower())
    return words


def read_list(path: Path) -> list[str]:
    out = []
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        line = line.split("#", 1)[0].strip()
        if line:
            out.append(line)
    return out


# ---------------------------------------------------------------- entries
def parse_typos(path: Path) -> tuple[list[Entry], list[str]]:
    entries, errors = [], []
    for n, raw in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
        body, _, comment = raw.partition("#")
        body = body.strip()
        if not body:
            continue
        override = "@allow-override" in comment
        m = re.fullmatch(r"([A-Za-z]+)(?:,(\d+))?=(.+)", body)
        if not m:
            errors.append(f"{path.name} line {n}: cannot parse {raw!r}")
            continue
        abbr, pos, phrase = m.group(1).lower(), m.group(2), m.group(3).strip()
        if len(abbr) <= 3 and not override:
            errors.append(f"{path.name} line {n}: '{abbr}' has <= 3 letters and needs '# @allow-override'")
            continue
        if pos is None:
            pos = "2" if len(abbr) == 3 else "1"
        entries.append(Entry(abbr, int(pos), phrase, "typos", override))
    return entries, errors


def suffix_typos(word: str) -> list[str]:
    for suffix, replacements in SUFFIX_RULES:
        if word.endswith(suffix):
            stem = word[: -len(suffix)]
            return [stem + r for r in replacements]
    return []


def generate_suffix_entries(words: list[str]) -> list[Entry]:
    entries, seen = [], set()
    for w in words:
        w = w.strip()
        if w in seen or not re.fullmatch(r"[a-z]+", w) or len(w) < MIN_SUFFIX_WORD_LEN:
            continue
        seen.add(w)
        for typo in suffix_typos(w):
            entries.append(Entry(typo, 1, w, "suffix"))
    return entries


def check(entries: list[Entry], vocab: set[str]):
    kept, rejected = [], []
    targets: dict[str, set[str]] = {}
    for e in entries:
        targets.setdefault(e.abbr, set()).add(e.phrase)
    for e in entries:
        why = None
        if not re.fullmatch(r"[a-z]+", e.abbr) or not (2 <= len(e.abbr) <= MAX_ABBR_LEN):
            why = f"abbreviation must be 2-{MAX_ABBR_LEN} lowercase letters"
        elif len(targets[e.abbr]) > 1:
            why = "same typo maps to several targets: " + ", ".join(sorted(targets[e.abbr]))
        elif not e.override and e.abbr in vocab:
            why = "typo is a real English word"
        elif not e.override and is_full_pinyin(e.abbr):
            why = "typo spells as pinyin"
        elif e.abbr == e.phrase.lower():
            why = "typo equals target"
        (rejected.append((e, why)) if why else kept.append(e))
    uniq, seen = [], set()
    for e in kept:
        if (e.abbr, e.phrase) not in seen:
            seen.add((e.abbr, e.phrase))
            uniq.append(e)
    return uniq, rejected


def build(typos_path: Path | None = None, suffix_rules: bool = False, suffix_words: Path | None = None):
    if not data_available():
        raise FileNotFoundError("data files missing; run: python sogou_native/fetch_data.py")
    typos_path = typos_path or DEFAULT_TYPOS
    if not typos_path.is_file():
        raise FileNotFoundError(f"{typos_path} not found; copy {EXAMPLE_TYPOS} there and put your own typos in it")
    freq = load_freq()
    rime = load_rime()
    vocab = set(freq[:VOCAB_TOP]) | rime
    entries, errors = parse_typos(typos_path)
    if suffix_rules:
        source = read_list(suffix_words) if suffix_words else [w for w in freq[:COMMON_TOP] if w in rime]
        entries += generate_suffix_entries([w.lower() for w in source])
    kept, rejected = check(entries, vocab)
    return kept, rejected, errors, vocab


# ---------------------------------------------------------------- output
def phrase_block(entries: list[Entry]) -> str:
    stamp = datetime.now().strftime("%Y-%m-%d %H:%M")
    lines = [f"; ---- sogou custom phrases from build_curated_phrases.py ({len(entries)} entries, {stamp}) ----"]
    lines += [e.line() for e in entries]
    return "\r\n".join(lines) + "\r\n"


def write_utf16(path: Path, text: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"\xff\xfe" + text.replace("\r\n", "\n").replace("\n", "\r\n").encode("utf-16le"))


def write_outputs(kept: list[Entry], rejected):
    write_utf16(TAIL_FILE, phrase_block(kept))
    with REVIEW_FILE.open("w", encoding="utf-8", newline="\n") as f:
        f.write(f"kept {len(kept)}, rejected {len(rejected)}\n\n[kept]\n")
        for e in kept:
            f.write(f"{e.line():60s} {e.source}{' override' if e.override else ''}\n")
        f.write("\n[rejected]\n")
        for e, why in rejected:
            f.write(f"{e.line():60s} {e.source}: {why}\n")


def self_test(kept: list[Entry], errors, vocab, suffix_rules: bool) -> list[str]:
    problems = list(errors)
    by_abbr: dict[str, set[str]] = {}
    for e in kept:
        by_abbr.setdefault(e.abbr, set()).add(e.phrase)
        if not e.override and (e.abbr in vocab or is_full_pinyin(e.abbr)):
            problems.append(f"collision survived: {e.line()}")
        if len(e.abbr) <= 3 and not e.override:
            problems.append(f"short entry without override: {e.line()}")
    for abbr, phrases in by_abbr.items():
        if len(phrases) > 1:
            problems.append(f"ambiguous typo {abbr}: {sorted(phrases)}")
    if suffix_rules:
        for typo, target in SUFFIX_SELF_TEST.items():
            if target not in by_abbr.get(typo, set()):
                problems.append(f"suffix rule example missing: {typo} -> {target}")
    for probe in ("women", "shijian", "zhongwen", "the", "and"):
        if probe in by_abbr:
            problems.append(f"protected input became a typo key: {probe}")
    return problems


def add_common_args(ap: argparse.ArgumentParser):
    ap.add_argument("--typos", type=Path, help="your typo list (default local/typos.txt)")
    ap.add_argument("--suffix-rules", action="store_true", help="also generate -tion/-sion/-bility/-istic suffix typos")
    ap.add_argument("--suffix-words", type=Path, help="words to build suffix typos from (default: common English words)")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    add_common_args(ap)
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args(argv)
    try:
        kept, rejected, errors, vocab = build(args.typos, args.suffix_rules, args.suffix_words)
    except FileNotFoundError as e:
        print(f"ERROR {e}")
        return 2
    write_outputs(kept, rejected)
    n_suffix = sum(1 for e in kept if e.source == "suffix")
    print(f"Entries kept: {len(kept)} (your typos {len(kept) - n_suffix}, suffix rules {n_suffix}); rejected: {len(rejected)}")
    print(f"Wrote {TAIL_FILE} and {REVIEW_FILE}")
    for e in errors:
        print("ERROR " + e)
    if args.self_test:
        problems = self_test(kept, errors, vocab, args.suffix_rules)
        if problems:
            print("SELF-TEST FAILED")
            for p in problems:
                print("  " + p)
            return 1
        print("Self-test passed: no entry collides with English words or pinyin.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
