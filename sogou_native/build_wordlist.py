"""Draft a word list for feed_sogou_english.py from text you actually wrote.

Sogou should learn the words you type, not someone else's list. This script reads your own files
(Markdown, plain text, LaTeX, reStructuredText, Org, Word .docx; source code and notebooks only with
--include-code, because identifiers would crowd out prose words), counts English words, keeps the capitalisation you use most for mixed-case
terms (PyTorch, LaTeX) and writes the most frequent ones to a list you can edit before feeding.

Sogou (and rime-ice's English dictionary) often knows a word but not its inflected forms: "agent" is
offered, "agents" is not. Forms you actually wrote are counted on their own; --plurals also adds the
plural of each kept word when the plural is a common English word, at least a tenth as frequent as the
word itself in the SymSpell frequency list, which keeps out forms such as "firsts" (needs data/ from
fetch_data.py).

It reads only the paths you give it and writes one file. Review the result: delete words Sogou
already offers well, add words your documents do not contain yet (see prompts/english-typing/words.md).

Examples (from the repository root):
    python sogou_native/build_wordlist.py "C:\\Users\\me\\Documents\\thesis" --top 300
    python sogou_native/build_wordlist.py notes.md report.docx --min-count 3 --out local/words.txt
    python sogou_native/build_wordlist.py D:\\papers --english-only --plurals   (needs data/ from fetch_data.py)
"""

from __future__ import annotations

import argparse
import collections
import re
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
from pinyin import min_pinyin_syllables  # noqa: E402

PROSE_EXT = {".md", ".markdown", ".txt", ".tex", ".rst", ".org"}
CODE_EXT = {".ipynb", ".py", ".r", ".jl", ".m", ".js", ".ts"}
DOCX_EXT = {".docx"}
MAX_BYTES = 20_000_000
WORD_RE = re.compile(r"(?<![A-Za-z0-9_])[A-Za-z][A-Za-z]+(?![A-Za-z0-9_])")
STOP = set("""
a an and are as at be been but by can could did do does for from had has have how if in into is it its
may might more most must no not of on or our shall should so such than that the their them then there
these they this those to too was we were what when where which while who why will with would you your
""".split())


def iter_files(paths: list[Path], include_code: bool):
    wanted = PROSE_EXT | DOCX_EXT | (CODE_EXT if include_code else set())
    for p in paths:
        if p.is_dir():
            for f in p.rglob("*"):
                if f.is_file() and f.suffix.lower() in wanted and ".git" not in f.parts:
                    yield f
        elif p.is_file():
            yield p


def read_text(path: Path) -> str:
    if path.stat().st_size > MAX_BYTES:
        return ""
    if path.suffix.lower() in DOCX_EXT:
        try:
            with zipfile.ZipFile(path) as z:
                xml = z.read("word/document.xml").decode("utf-8", "ignore")
            return re.sub(r"<[^>]+>", " ", xml)
        except (KeyError, zipfile.BadZipFile):
            return ""
    for enc in ("utf-8-sig", "utf-16", "gb18030"):
        try:
            return path.read_text(encoding=enc)
        except (UnicodeDecodeError, UnicodeError):
            continue
    return ""


PLURAL_MIN_RATIO = 0.1


def load_counts() -> dict[str, int]:
    freq = ROOT / "data" / "frequency_dictionary_en_82_765.txt"
    counts = {}
    for line in freq.read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[1].isdigit():
            counts[parts[0].lower()] = int(parts[1])
    return counts


def load_vocab() -> set[str] | None:
    freq = ROOT / "data" / "frequency_dictionary_en_82_765.txt"
    rime = ROOT / "data" / "en.dict.yaml"
    if not (freq.is_file() and rime.is_file()):
        return None
    vocab = {line.split()[0].lower() for line in freq.read_text(encoding="utf-8").splitlines() if line.strip()}
    for line in rime.read_text(encoding="utf-8").splitlines():
        if "\t" in line and not line.startswith("#"):
            vocab.add(line.split("\t", 1)[0].strip().lower())
    return vocab


def plural_of(word: str) -> str:
    if len(word) > 2 and word.endswith("y") and word[-2] not in "aeiou":
        return word[:-1] + "ies"
    if word.endswith(("s", "x", "z", "ch", "sh")):
        return word + "es"
    return word + "s"


def canonical(forms: collections.Counter) -> str:
    """Most-used spelling, but plain sentence-initial capitals ("Results") count as lowercase."""
    folded = collections.Counter()
    for form, n in forms.items():
        if form[0].isupper() and form[1:].islower():
            folded[form.lower()] += n
        else:
            folded[form] += n
    return folded.most_common(1)[0][0]


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("paths", nargs="+", type=Path, help="files or folders of your own writing")
    ap.add_argument("--top", type=int, default=300, help="keep the N most frequent words (default 300)")
    ap.add_argument("--min-count", type=int, default=2, help="ignore words seen fewer times (default 2)")
    ap.add_argument("--min-length", type=int, default=4, help="ignore shorter words (default 4)")
    ap.add_argument("--include-code", action="store_true", help="also read source code and notebooks")
    ap.add_argument("--english-only", action="store_true", help="keep only dictionary words plus mixed-case terms")
    ap.add_argument("--plurals", action="store_true", help="add the plural of each kept word if it is a common word")
    ap.add_argument("--out", type=Path, default=ROOT / "local" / "words.txt", help="output file (default local/words.txt)")
    args = ap.parse_args(argv)

    vocab = load_vocab() if (args.english_only or args.plurals) else None
    if (args.english_only or args.plurals) and vocab is None:
        ap.error("--english-only and --plurals need data/ files; run: python sogou_native/fetch_data.py")

    forms: dict[str, collections.Counter] = collections.defaultdict(collections.Counter)
    nfiles = 0
    for f in iter_files(args.paths, args.include_code):
        text = read_text(f)
        if not text:
            continue
        nfiles += 1
        for m in WORD_RE.finditer(text):
            w = m.group(0)
            forms[w.lower()][w] += 1

    rows = []
    for key, c in forms.items():
        total = sum(c.values())
        if total < args.min_count or len(key) < args.min_length or key in STOP:
            continue
        word = canonical(c)
        mixed = word != word.lower()
        if args.english_only and not mixed and key not in vocab:
            continue
        k = min_pinyin_syllables(word)
        if k is not None and k <= (1 if mixed else 2):
            continue
        rows.append((total, word))
    rows.sort(key=lambda r: (-r[0], r[1].lower()))
    rows = rows[: args.top]
    if args.plurals:
        counts = load_counts()
        present = {w.lower() for _, w in rows}
        expanded = []
        for total, word in rows:
            expanded.append((total, word))
            if word.islower():
                p = plural_of(word)
                if p not in present and counts.get(p, 0) >= PLURAL_MIN_RATIO * max(counts.get(word, 0), 1):
                    present.add(p)
                    expanded.append((0, p))
        rows = expanded

    args.out.parent.mkdir(parents=True, exist_ok=True)
    with args.out.open("w", encoding="utf-8", newline="\n") as f:
        f.write(f"# Drafted by build_wordlist.py from {nfiles} file(s); most frequent first, count in the comment.\n")
        f.write("# Edit freely: delete what Sogou already offers well, add words you type but these files lack.\n")
        for total, word in rows:
            f.write(f"{word}  # {total if total else 'plural added'}\n")
    print(f"Read {nfiles} file(s); wrote {len(rows)} words to {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
