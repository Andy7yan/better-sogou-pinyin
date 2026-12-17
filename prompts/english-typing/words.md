---
module: english-typing/words
os: windows
requires_admin: no (must run NON-elevated)
risk_level: low (types into the feeder's own window; Sogou learns the words)
---

# English words: teach Sogou the words THIS user types

Sogou learns an English word when it is typed letter by letter in Chinese mode and committed with
Enter (stored in `sgim_eng_usr.bin`). `sogou_native/feed_sogou_english.py` does exactly that with real
key presses into its own small window, which closes by itself when the run ends or stops. Words already
typed are recorded in `local/feed-progress.json`, so an interrupted run continues where it stopped.
Needs Python 3 (64-bit, with tkinter, which the python.org installer includes).

There is no built-in word list, on purpose. Every user writes different words, and learning words the
user does not type makes Sogou rank them above the ones they do (in testing, feeding `specialization`
pushed `specialized` down). Your job is to build `local/words.txt` together with the user.

## Categories to help the user think (aids, not lists to copy)

1. **Their own writing.** The best source. Run
   `python sogou_native\build_wordlist.py "<folder of their documents>" --top 300 --plurals` (Markdown, text, LaTeX,
   Word; add `--include-code` only if they want code identifiers). It drafts `local/words.txt`, most frequent
   first, keeping the capitals they use.
2. **Tool vocabulary.** Words used as tools across fields rather than belonging to one: data analysis,
   statistics, programming, writing and meetings (for example `sequential`, `parallel`, `quantile`,
   `variance`, `regression`, `iteration`, `baseline`, `ablation`, `deadline`). Sogou's dictionary often lacks
   them or ranks them low. Ask what they analyse and which tools they use, then propose candidates.
3. **Names with fixed capitals.** Tools, libraries, products, venues, people's names they type often
   (`PyTorch`, `LaTeX`, `GitHub`, `NeurIPS`). Sogou often offers them in lower case.
4. **Their field's terms.** Ask what they study or work on; propose the terms they would type weekly.
5. **Inflected forms.** Sogou, like rime-ice's English dictionary, often knows a word but not its plural or
   other forms: `agent` is offered, `agents` is not. Forms the user actually wrote are already counted by
   `build_wordlist.py`; `--plurals` also adds common plurals of the kept words (needs `fetch_data.py` first).
   Ask whether they also need `-ed` / `-ing` forms of verbs they use often, and add those by hand.
6. **Words they keep mistyping.** English typos belong in `prompts/english-typing/typos.md`, swapped
   letters in Chinese pinyin in `prompts/pinyin-fuzzy.md`, not here; note them for later.

Avoid: derived forms they do not actually use; words that spell as one or two pinyin syllables (`women`,
`time`; the feeder skips these anyway so Chinese input is never shadowed); anything with digits, `-` or `.`
(those keys select or page candidates in Chinese mode).

Cheap check before adding a word: ask the user to type it in Chinese mode. If Sogou already offers it with
the right capitals as the first English candidate, leave it out.

## Steps

1. Interview the user briefly (what they write, which tools, which field), run `build_wordlist.py` on folders
   they choose, propose additions from the categories above, and let them strike out what they do not want.
   Aim for 50 to 300 words. Save to `local/words.txt`, one word per line, in the capitals to learn.
2. From a NON-elevated PowerShell in the repository root: `python sogou_native\feed_sogou_english.py --probe --dry-run`,
   then without `--dry-run`. During the countdown the user clicks into the feeder window, switches Sogou to
   Chinese mode and takes their hands off the keyboard. Esc, clicking elsewhere or closing the window stops it.
3. Ask the user to type `latex` in Chinese mode somewhere: `LaTeX` should be offered. Then feed the list:
   `python sogou_native\feed_sogou_english.py --file local\words.txt --dry-run`, then without `--dry-run`.
   If it stops, run the same command again; it continues.
4. Check with `--verify-only`. Sogou may write its file only after a while or after the input method restarts,
   so some misses right after feeding are normal.

If keystrokes do not arrive, the shell is probably elevated while the feeder window is not: use a normal
PowerShell. If tkinter is missing, add `--target notepad` (then close Notepad afterwards without saving).

## Undo

Learned English words are removed in Sogou's own settings (user lexicon). Nothing else is changed.
