# better-sogou-pinyin

[中文说明](README.md)

Keep Sogou Pinyin, but make it yours: no network traffic, no ads or bundled extras, the English words you
actually type, fixes for your own typos, and fuzzy pinyin for swapped-letter slips. For Windows.

**Fastest start:** give any terminal AI agent (Claude Code, Codex CLI, Gemini CLI, Antigravity ...) this line:

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it.
```

The agent downloads the toolkit, checks your PC read-only first, shows you a preview and asks before every change.

> **Status: pre-release.** Tested end to end on Windows 11 with Sogou Pinyin 15.5.0.2004. Read the
> disclaimer below before running anything.

## What it does

- **Cuts Sogou off the network**: Windows Firewall rules for every Sogou executable, a hosts-file sinkhole
  for its input-method servers, its own proxy setting pointed at a dead address, cloud requests and
  auto-update switched off. WeChat, QQ and Sogou search domains are never blocked.
- **Removes ad and promotion parts**: ad dictionaries, pop-up, toast and bundle folders, statistics files,
  telemetry DLLs, background helpers, the `sgbiz:` / `sgreg:` URL handlers, the update service and tasks.
- **Keeps Sogou working**: the input method and its settings window stay intact; nothing is patched. Files
  the settings window needs are restored if an earlier debloat tool renamed them.
- **Teaches Sogou your English**: a feeder types your words into Sogou's own learning path, from a list you
  build from your own writing (`PyTorch`, `LaTeX`, `sequential`, the terms of your field), including the plurals Sogou often lacks (`agents`).
- **Fixes your typos**: checked custom phrases for the English typos you make (`waht` -> `what`), and a ranked
  list of swapped-letter pinyin slips (`zhogn` -> `zhong`) for Sogou's fuzzy-pinyin setting.
- **Undoable**: every system change is backed up and `rollback-sogou.ps1` (or menu option 6) reverts it.

What you give up: Sogou account sync, cloud candidates, online skins and online dictionaries.

Nothing personal is built in. Which words to teach, which typos to fix and which fuzzy pairs to add are your
choices; the repository gives you tools, categories and lessons from testing, and the agent helps you decide.

## How to use it

### Option A: with an AI agent (recommended)

Use the line above, or download this repository (green **Code** button > **Download ZIP**), unzip it, open
the folder in your agent and say "Read prompts/00-start-here.md and follow it". The prompts are plain
Markdown in `prompts/`; any capable agent can follow them.

### Option B: no agent

Download and unzip, then double-click `Start-Here.cmd` and follow the menu (Chinese and English). Suggested
order: 1 preview, 2 apply, reboot, 3 verify, then 4 (English words), 5 (your typos), 7 (fuzzy pinyin).
Admin steps open their own window after a Windows permission prompt. Options 4, 5 and 7 need Python 3; the
menu offers to install it.

## Disclaimer

This project is not affiliated with Sogou or Tencent. It changes system settings on your computer (firewall,
hosts file, file permissions, services, the input method's files and settings). Every system change is backed
up and can be undone, but you run it at your own risk and the software comes with no warranty (see
[LICENSE](LICENSE)). A Sogou update can restore removed parts; run it again after updating.

## Repository layout

    prompts/                     agent prompts: 00 start, 01 audit, 02 harden, 03 English words,
                                 04 custom phrases, 05 fuzzy pinyin, 99 verify and roll back
    Start-Here.cmd, run.ps1      menu for Option B
    scripts/                     PowerShell: harden, verify, rollback, shared settings
    sogou_native/                Python: word-list builder, English-word feeder, phrase checker and sync,
                                 domain scanner
    fuzzy/                       ranked swapped-letter pinyin list and its generator
    config/                      per-machine additions written by the agent (extra domains, whitelist)
    local/                       your own word and typo lists (never committed)
    examples/                    format examples
    docs/lessons-learned.md      what works, what failed, and pitfalls found while testing

## Credits

Checks and rankings use the [SymSpell](https://github.com/wolfgarbe/SymSpell) frequency dictionary (MIT) and
the [rime-ice](https://github.com/iDvel/rime-ice) English and character dictionaries (GPL-3.0). None of these
files is included here; `sogou_native/fetch_data.py` downloads them when needed.
