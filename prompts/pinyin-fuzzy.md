---
module: pinyin-fuzzy
os: windows
requires_admin: no
risk_level: low (adds lines to Sogou's own fuzzy-pinyin file after backing it up; removable in Sogou settings)
---

# Fuzzy pinyin: absorb swapped-letter slips in Chinese typing

Fast typists often swap two adjacent letters inside a syllable: `zhogn` for `zhong`, `hsi` for `shi`,
`xaing` for `xiang`. Sogou's own fuzzy-pinyin setting can map such a slip to the right syllable everywhere
it occurs. It works per syllable only and not for English (English slips go to `prompts/english-typing/typos.md`).

Sogou also ships a built-in pinyin correction, a plain list in `Correction.ini` in its version folder. On
15.7.0.2141 it holds `gn=ng`, `mg=ng`, `iou=iu`, `uei=ui` and `uen=un`. Read that file on the user's machine
and skip slips it already covers (such as `ng` typed as `gn`). Do not edit it.

`fuzzy/pinyin-transpositions.tsv` lists the most likely slips, ranked by:

- how often the syllable is typed (character frequencies from rime-ice), and
- how likely the two keys are to be swapped on a QWERTY keyboard: keys typed by different hands swap most
  often (the second hand fires first), keys on two fingers of one hand less often, one finger rarely.

Slips that would change the meaning of correct input are excluded: a slip that is itself a valid syllable
(`na` for `an`), spells as several syllables, or is valid unfinished pinyin (`zeh` = `ze` + `h...`).
The model and filters are documented in `fuzzy/build_transpositions.py`; anyone can tune the weights and
regenerate the file (`python fuzzy\build_transpositions.py --top 150`).

## Where Sogou keeps the pairs (tested on 15.7.0.2141)

The pairs live in `Fuzzy.dat` in the live profile folder (`%USERPROFILE%\AppData\LocalLow\SogouPY`, or the
folder under `...\SogouPY.users\` with the newest `env.ini`). It is plain text, UTF-16LE with a BOM and CRLF
line endings, in sections:

- `[Commit]`: whole-syllable pairs written `slip=>correct`, for example `hsi=>shi`, `zhogn=>zhong`.
- `[Fuzzy]`: pairs on the final only, written `slip=correct`, for example `uia=uai`. Sogou applies such a pair
  after every initial (the compiled file then holds `chuia`, `guia`, `huia`, `kuia` ...), so one line covers a
  whole family of syllables.
- `[Gray]`: Sogou's built-in accent options (`zh=z`, `ang=an` ...), unticked unless the user ticks them in
  settings. They are not typos. Do not edit this section: Sogou restores it from the copy in its version
  folder the next time settings open.
- `[Metadata]` and `[PreCommit]`: leave as they are.

Sogou reads `Fuzzy.dat` only when its settings window opens; it then writes the file back and recompiles
`sgim_usr_fuzzy.bin` next to it within seconds. An edit made while the settings window is open can be
overwritten when it closes.

## Which slips to add (at most 99 pairs)

The settings dialog holds at most 99 custom pairs, so spend them where they matter:

1. **Slips that involve the initial come first** (`hsi` for `shi`, `hzong` for `zhong`, `cahgn` for `chang`).
   Sogou does not correct these by itself. Worse, it splits them into several valid syllables and offers a
   wrong phrase: in testing, `cahgn` gave 擦汗 until `cahgn=>chang` was added. Each such slip needs its own
   `[Commit]` line.
2. **Slips inside the final go into `[Fuzzy]` as one final-only line** (`ina=ian` covers `xina`, `lina`,
   `qina` ...; `aio=iao` covers `xaio`, `jaio` ...). Only `uia=uai` has been seen expanded this way so far, so
   test each new final-only line with two or three initials. Before adding one, ask the user to type a slip of
   that family in Chinese mode: Sogou already corrects many vowel slips by itself, and then the line is not
   needed.
3. Skip slips the built-in correction in `Correction.ini` covers.

Read the user's existing `[Commit]` and `[Fuzzy]` lines first, count them, and never add a pair that is
already there. If several existing `[Commit]` lines are vowel slips of one family (`xina`, `lina`, `qina`),
offer to replace them with one final-only line; remove the old lines only after the new line has been tested
with each of their initials, so the freed slots can go to initial slips.

## Optional ready-made set

`fuzzy/optional-pairs.txt` holds 38 pairs one fast typist uses daily on 15.7.0.2141, already in `Fuzzy.dat`
format, plus six commented-out pairs whose slip is itself valid pinyin (`ne`, `xina` ...) and so also rewrites
correct input. Offer it as a starting point only if the user wants one; they still choose line by line, and
the trade-off pairs only with their explicit agreement.

## Steps

1. Show the user the top 30 rows of the list, leaving out slips the built-in correction already covers, grouped
   by pattern (`zh/sh` -> `hz/hs`, `ia` -> `ai` ...). Ask which slips they recognise in their own typing, and
   sort the chosen ones into `[Commit]` and `[Fuzzy]` lines by the rules above. Show the user the final lines.
2. Ask the user to close Sogou's settings window if it is open.
3. Back up `Fuzzy.dat` and `sgim_usr_fuzzy.bin` next to them (for example `Fuzzy.dat.backup-<date>`).
4. Append the new lines at the end of their sections, keeping every existing line, the UTF-16LE encoding, the
   BOM and CRLF line endings. Compare with the backup: only the new lines may differ.
5. Ask the user to open Sogou's settings once (right-click the tray icon > 属性设置 / Settings > 常用 / General >
   模糊音设置 / Fuzzy pinyin) and check that the new pairs are listed, then close it. Confirm that
   `sgim_usr_fuzzy.bin` has a new modification time.
6. Test: the user types each slip in Chinese mode, and a sentence containing several, and checks that the right
   characters come first.

If the file cannot be written, or the pairs do not appear in the dialog, fall back to adding them by hand in
that same dialog (the labels can differ between versions; guide the user by what they see).

## Undo

Remove a pair in the fuzzy-pinyin dialog. To undo everything this module added, close the settings window,
copy the `Fuzzy.dat` backup back over `Fuzzy.dat`, and open the settings window once.
