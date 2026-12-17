---
module: pinyin-fuzzy
os: windows
requires_admin: no
risk_level: low (settings the user adds by hand in Sogou; removable there)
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

## Steps

1. Show the user the top 30 rows of the list, leaving out slips the built-in correction already covers, grouped
   by pattern (`zh/sh` -> `hz/hs`, `ia` -> `ai` ...).
   Ask which slips they recognise in their own typing. Suggest starting with 5 to 15 pairs: every fuzzy pair
   adds candidates everywhere, so too many make the candidate list noisy.
2. The user adds the chosen pairs by hand: right-click the Sogou tray icon > 属性设置 (Settings) > 常用 (General)
   > 模糊音设置 (Fuzzy pinyin settings), then add each pair as slip and correct syllable. Labels and the exact
   dialog can differ between Sogou versions; guide the user by what they see, do not edit Sogou's binary files.
3. Test: type a sentence containing the slips in Chinese mode and check the right characters appear first.
4. If a pair makes some other input worse, remove it in the same dialog.

The built-in fuzzy options (z/zh, c/ch, s/sh, an/ang, en/eng, in/ing ...) are a different thing: they
are for accents, not typos. Leave them as the user prefers.
