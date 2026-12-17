---
module: english-typing/typos
os: windows
requires_admin: no
risk_level: low (appends to Sogou's custom phrase file after backing it up)
---

# English typos: custom phrases that fix the user's own typos

Sogou has two ways to absorb typos. Pick per typo, with the user:

- **Fuzzy pinyin** (Settings > 常用 / General > 模糊音设置 / Fuzzy pinyin): applies to every word that contains
  the syllable, but works per Chinese syllable only, not for English. See `prompts/pinyin-fuzzy.md`.
- **Custom phrases** (Settings > 高级 / Advanced > 自定义短语设置 / Custom phrases): fully custom, any
  abbreviation to any candidate (`waht` -> `what`, a mistyped pinyin -> a Chinese word), but each entry covers
  exactly one string, no wildcards. This module.

This repository ships no typo list. Which typos to fix is the user's decision; the tools only check and
install what they choose.

## Lessons from testing (tell the user what applies)

- Only real, frequent typos. Mechanically expanding a typo generator over a whole dictionary collides with
  similar words, English abbreviations and Chinese initials (jianpin) and was abandoned.
- A typo must not be a real English word and must not spell as pinyin; `build_curated_phrases.py` refuses both.
- Typos of three letters or fewer go to candidate position 2 (`teh,2=the`) so Chinese initials keep slot 1,
  and need `# @allow-override` to show they were chosen on purpose.
- Targeted suffix typos for long words (`competitino` -> `competition`, `interpretabiliyt` -> `interpretability`)
  worked well in testing: `--suffix-rules` generates them, from `--suffix-words <file>` (for example the user's
  `local/words.txt`) or from common English words. Offer it; do not switch it on silently.
- If the user wants variants of their own frequent words with two adjacent letters swapped (`veriyf` ->
  `verify`), generate them only for words they really use, keep the list short, and run the self-test.
- Importing English through `.scel` or "import text dictionary" does not work; Sogou drops pure English words.

## Steps

0. Check that "Edit config file directly" can work before collecting anything. The button runs
   `SGTool.exe --appid=phraseedit` from the Sogou version folder (`C:\Program Files (x86)\SogouInput\<x.y.z.w>`).
   Other debloat tools often rename `SGTool.exe`, `SGWebRender.exe` or `SGSmartAssistant.exe` to `.bak`;
   then the button fails silently and no `PhraseEdit.txt` appears. If you find such a `.bak`, tell the user,
   and with their permission rename it back (renaming in `Program Files` needs an admin shell; give them the
   exact `Rename-Item` line if yours is not elevated). The telemetry DLLs that such tools disable are not the
   cause; restoring them changed nothing in testing.
1. Collect typos with the user: ask which words they mistype, or look through text they point you to (with
   permission). Write them to `local/typos.txt` (start from `examples/typos.example.txt`; format at its top).
2. `python sogou_native\fetch_data.py` once (word lists for the checks), then
   `python sogou_native\build_curated_phrases.py --self-test` (plus `--suffix-rules` if chosen). It must end with
   "Self-test passed"; `out\curated_phrases_review.txt` explains any rejected entry. Show the user the result.
3. Sync. Sogou only creates its phrase file while its editor is open and deletes it after compiling, so the
   order matters. Tell the user exactly this:
   0. Close every Notepad window first. Windows 11 Notepad keeps one process for all windows; if one is open,
      the new file opens as a tab there and Sogou may treat the edit as finished at once.
   1. Right-click the Sogou tray icon > 属性设置 (Settings) > 高级 (Advanced) > 自定义短语设置 (Custom phrases)
      > 直接编辑配置文件 (Edit config file directly). Labels can differ slightly between versions.
      Notepad opens `PhraseEdit.txt`; leave it open.
   2. Run `python sogou_native\sync_phrase_edit.py --dry-run`, then without `--dry-run` (same flags as step 2).
      It backs up `PhraseEdit.txt`, keeps every existing line and appends only missing entries.
   3. Close that Notepad. Windows 11 Notepad shows the new lines by itself; if it still shows the old text and
      asks to save, choose **Don't Save**. Sogou then compiles the file.
4. Test one entry in Chinese mode.

If "Edit config file directly" still does nothing, go back to step 0.

## Undo

Restore `backups\phrase-edit\PhraseEdit-<time>.txt` through the same "Edit config file directly" procedure,
or delete the block that starts with `; ---- sogou custom phrases` in the editor.
