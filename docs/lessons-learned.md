# Lessons learned: what works and what is a dead end

[中文](lessons-learned.zh-CN.md)

Findings from hands-on testing with Sogou Pinyin 15.x on Windows 11. The scripts and prompts in this
repository use only the approaches under "What works".

The network isolation and debloat findings (item 1 under "What works", and the pitfalls about the settings
window, `sgbiz:` / `sgreg:`, loaded DLLs and `env.ini`) come from hardening scripts that were later removed
from this repository: that part is now left to existing projects, and `prompts/clean-up.md` turns these
findings into constraints for choosing one. Where the text below says "the script", it means those removed
scripts.

## What works

1. **Layered network isolation plus ad-component removal, keeping Sogou and its settings window**
   - Delete Sogou's own Allow firewall rules (such as `Sogou Pinyin Service`) and add inbound and outbound
     Block rules for every `.exe` under the install folder, `SysWOW64\IME\SogouPY` and `ProgramData\SogouInput`.
   - Remove the `sgreg:` / `sgbiz:` custom URL protocols, a known attack surface.
   - Disable the `SogouSvc` service and scheduled tasks; sinkhole the input-method and telemetry domains in
     hosts **without touching root domains such as `qq.com`, `weixin.qq.com` or `tencent.com`**; set
     `proxyInfo.ini` to the dead proxy `127.0.0.1:1`; edit `env.ini` **keeping its UTF-16LE BOM** to turn off
     cloud input, auto-update and brand dictionaries.
   - Remove ad cell dictionaries and promotion components (`shell_ext`, `isgpet`, `systembeautify`, `PicFace` ...),
     rename telemetry DLLs to `.dll.disabled`, and deny execution of background helpers.
   - **Whitelist what the settings window needs** (see `prompts/clean-up.md`), or the modern settings window
     stops opening.
2. **Teach English through Sogou's own learning**: type each word with Win32 `SendInput` (hardware scan codes)
   in Chinese mode and commit it with Enter; Sogou stores it in `sgim_eng_usr.bin`. A foreground-window guard
   stops at once on Esc or loss of focus. Words that spell as one or two pinyin syllables are not fed, so
   Chinese candidates are not pushed aside.
3. **Edit `PhraseEdit.txt` directly for custom phrases**, in UTF-16LE BOM + CRLF. Sogou only creates the file
   while "Edit config file directly" is open and deletes it after compiling, so: open the editor, keep Notepad
   open, rewrite the file on disk, close Notepad (it reloads the file itself; choose "Don't Save" if asked). Keep entries restrained: real frequent
   typos plus targeted suffix typos for long `-tion / -sion / -bility / -istic` words, each checked against
   an English vocabulary and against pinyin.

## Dead ends (skip them)

1. **Rime / Weasel with Lua fuzzy correction**: open and offline, but computing edit distance in Lua on every
   keystroke makes typing noticeably laggy, and you lose the familiar Sogou interface.
2. **Binary patching or unsigned TSF hook DLLs**: `SogouPY.ime` and `SogouTSF.ime` are Authenticode-signed and
   expose no candidate-window interface; under Windows 11 code integrity, modified or unsigned replacements are
   refused by Chrome, Edge and VS Code.
3. **Importing English words through `.scel` or "import text dictionary"**: Sogou's dictionary compiler keeps
   only pinyin syllables when compiling `.txt` (pure English words come out as zero entries), and a home-made
   `.scel` with English indexes is rejected by the header signature check.
4. **Mechanically expanding whole typo lists into custom phrases**: it collides with similar words, English
   abbreviations and Chinese initials (jianpin).

## Pitfalls found while testing (2026-12, Sogou 15.5.0.2004)

1. **"Edit config file directly" does nothing.** The settings window opens the phrase editor by running
   `SGTool.exe --appid=phraseedit`. Earlier debloat tools often rename `SGTool.exe`, `SGWebRender.exe` or
   `SGSmartAssistant.exe` to `.bak`; then the button fails silently and no `PhraseEdit.txt` appears. The
   telemetry DLLs are not the cause (restoring all of them changed nothing). Since then the harden script
   renames whitelisted files back first ("[0/7]"), and verify flags them.
2. **Notepad reloads `PhraseEdit.txt` by itself.** After the sync script appends entries, Windows 11 Notepad
   shows them within seconds without saving, so closing it is enough.
3. **`sgbiz:` / `sgreg:` cannot be deleted by an administrator.** Sogou protects these registry keys with
   their ACL; the script takes ownership, removes the deny entries and then deletes them.
4. **Some ad components stay loaded.** A loaded DLL (for example in `Components\isgpet`) cannot be deleted;
   the script renames it to `.disabled` so it stops loading, and a re-run after a reboot finishes the job.
5. **Sogou writes its settings back.** While it runs, Sogou can rewrite `env.ini` from memory; re-run harden
   right after signing in if verify reports `env.ini keys not set`.
6. **A generic word list does harm.** Feeding derived forms the user does not type pushed the forms they do
   type down in Sogou's English suggestions (`specialization` above `specialized`), while words they type
   daily (`similarity`, `verify`, `sequential`) were missing. The feeder now takes only the user's own list,
   drafted from their writing; the repository ships categories, not words.
7. **Tool vocabulary is a blind spot.** Words used as tools across fields (data analysis, statistics,
   programming: `sequential`, `quantile`, `ablation`) are often absent from Sogou's English dictionary.
8. **Interrupted feeding left Notepad behind.** The feeder now types into its own window, which closes by
   itself when the run ends or stops, and records progress so the next run continues.
9. **Two separate typo mechanisms.** Fuzzy pinyin applies a syllable-level pair everywhere but only for
   Chinese; custom phrases are fully custom but match one string each. Swapped-letter pinyin slips suit the
   first (`fuzzy/pinyin-transpositions.tsv`), English typos the second.
10. **Plurals are missing too.** Sogou offers `agent` but not `agents`; rime-ice's English dictionary has the
    same gap. Word lists need the inflected forms the user types (`build_wordlist.py --plurals`).
11. **The feeder window closed itself and lost words.** After some commits in Chinese mode (`similarity`,
    `verify`, `latency`, `hypothesis` + Enter) the typing window received `WM_SYSCOMMAND`/`SC_KEYMENU`
    although no Alt or F10 key was down (a low-level keyboard hook saw only the feeder's own keys). The next
    letter then acted as a window-menu mnemonic: the first letter of the next word was lost, `s` started
    keyboard sizing and swallowed the whole word, `c` closed the window ("Stopped ...: window closed"). The
    words Sogou never learned were exactly the ones typed right after such a commit. The feeder now swallows
    `SC_KEYMENU` in its window procedure; a test run of 120 words received 20 of them and typed every word intact.
12. **Fuzzy pairs can be written to `Fuzzy.dat`, but Sogou reads it only when settings open** (15.7.0.2141).
    The profile's `Fuzzy.dat` is UTF-16LE text. A `cahgn=>chang` line added under `[Commit]` did nothing while
    typing (`cahgn` still gave 擦汗); once the settings window was opened, Sogou listed the pair, wrote the file
    back and recompiled `sgim_usr_fuzzy.bin`, and `cahgn` then gave `chang` candidates. Deleting the built-in `[Gray]` pairs does not
    stick: Sogou restores them from its version folder. A final-only pair (`uia=uai` under `[Fuzzy]`) is
    compiled for every initial (`chuia`, `guia`, `huia` ...), so it saves slots.

## Known limits

- An input method runs inside every application's process. The firewall contains Sogou's own processes; the
  in-app part is covered by the hosts sinkhole and proxy rules.
- With a local proxy (Clash, v2rayN ...), the firewall does not see proxied traffic and proxy DNS can bypass
  hosts; add reject rules in the proxy (see `prompts/clean-up.md`).
- A Sogou update can restore removed components or add new executables; run hardening and verification again
  after updating.
