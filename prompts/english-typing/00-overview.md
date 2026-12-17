---
module: english-typing
os: windows
requires_admin: no
risk_level: read-only, except settings the user changes in Sogou's own settings window
---

# English typing: type English in Chinese mode without switching

Switching Sogou to English mode and back (Shift) is slow and easy to forget. The aim of this module is that
the user types English words straight into Chinese mode and picks them from the candidate list. Sogou already
does this: in Chinese mode it offers English candidates from its own English dictionary and from the words
the user has typed before. This module makes that path better; it does not touch Sogou's English mode.

## What Sogou has, and what it lacks (found on 15.5 and 15.7)

- The system English dictionary is packed inside `Data\sysmodel.bin` in the version folder. It cannot be read
  or edited. Words the user has typed are kept in `sgim_eng_usr.bin` in the profile folder; the feeder in
  `words.md` adds to that file through Sogou's own learning.
- English completion is controlled by keys in `env.ini` in the profile folder
  (`%USERPROFILE%\AppData\LocalLow\SogouPY`, or `...\LocalLow\SogouPY.users\<id>` when an account is signed in;
  the folder with the newest `env.ini` is the live one). On 15.7.0.2141: `EngFill` (completion on or off),
  `EnglishInput_Autofill_Space` and `EnglishInput_Autofill_Tab` (which key accepts a completion) and
  `ShortCutEnglishInput`. The file is UTF-16LE with a BOM.
- There is no English fuzzy matching or spelling correction. Sogou's fuzzy pinyin (`MoHuYin.ini`) and its
  built-in correction (`Correction.ini`) are rules on pinyin syllables and do nothing for English. English
  typos are handled with custom phrases (`typos.md`).
- Pure English words cannot be bulk-imported: Sogou's dictionary compiler drops them from `.txt` imports, and a
  home-made `.scel` with English indexes fails its signature check. That is why `words.md` types each word.

## Steps

1. Read-only: find the live profile and read the four keys above. Tell the user in plain words whether English
   completion is on and which keys accept it.
2. If the user wants a change (for example Tab to accept a completion), guide them through Sogou's settings
   window; ask them to look for the English options there, since labels differ between versions. Then read
   `env.ini` again to confirm. Do not edit `env.ini` by hand: Sogou rewrites it from memory while it runs.
3. Go on with the submodules the user wants, in this order:
   - `prompts/english-typing/words.md`: teach Sogou the English words this user types.
   - `prompts/english-typing/typos.md`: fix this user's own English typos with custom phrases. It can reuse
     `local/words.txt` from the first submodule.
