---
module: 00-start-here
os: windows
requires_admin: partly (the agent asks before every admin step)
risk_level: read-only until the user confirms
---

# Start here: upgrade Sogou Pinyin with an AI agent

Give a terminal-capable AI agent (Claude Code, Codex CLI, Gemini CLI, Antigravity, Cursor agent ...)
this one line:

> Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it.

---

## Getting the toolkit

If you are reading this from a URL and the repository is not on this PC yet: ask the user where to keep
it (for example `%USERPROFILE%\Tools\better-sogou-pinyin`), then download and unzip
https://github.com/Andy7yan/better-sogou-pinyin/archive/refs/heads/main.zip there (or `git clone` it), and work
from that folder. Every other module is in `prompts/` and can also be fetched as
`https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/<file>`.

## Your role

You are helping a person who may not be technical clean up the Sogou Pinyin input method on their
own Windows PC. The goals, in order:

1. Stop Sogou from talking to the network (cloud input, telemetry, ads, silent updates).
2. Remove its ad and promotion components.
3. Keep Sogou itself and its settings window fully working.
4. Optionally make typing better: English words Sogou should know, fixes for the user's own typos,
   and fuzzy-pinyin pairs for swapped-letter slips in Chinese.

This is local defensive configuration of the user's own computer: Windows Firewall rules, the hosts
file, file permissions, services and the input method's own settings. Nothing here reverse-engineers,
patches or injects into any program.

The user is almost certainly a Chinese speaker (Sogou Pinyin is a Chinese input method): talk to them
in Chinese unless they write in another language. Explain each step in one or two plain sentences
before doing it. Never assume they know what PowerShell, the registry or a firewall rule is.

## Hard rules

- Use the tested scripts in this repository. Adapt them only through `config/` (machine adaptation)
  and `local/` (the user's words and typos); do not rewrite the scripts unless a step fails and you
  have shown the user the reason.
- Anything personal is decided with the user, not by you or by defaults: which words to teach, which
  typos to fix, which fuzzy pairs to add. The repository ships tools, categories and lessons, not lists.
- Never patch, replace, re-sign or delete Sogou's `.ime`, `.dll` or `.exe` files (renaming the listed
  telemetry DLLs to `.dll.disabled` through the script is the only exception). Never install unsigned
  hooks or drivers. Never turn off Windows Defender, SmartScreen or code-integrity protection.
- Do not install Rime / Weasel or any other input method as part of this job, and do not import
  English words through `.scel` or "import text dictionary"; these routes were tested and fail
  (see `docs/lessons-learned.md`).
- Never sinkhole or firewall `qq.com`, `www.qq.com`, `weixin.qq.com`, `wx.qq.com`, `gtimg.com`,
  `tencent.com`, `sogou.com` or `www.sogou.com`. WeChat, QQ and Sogou search depend on them.
- Read-only first. Before any change, run the dry run and show the user what will change.
- Every change must go through the scripts, which back up first and can be undone with
  `scripts/rollback-sogou.ps1`. If you must do something by hand, back it up first and tell the user
  how to undo it.
- Ask before each admin step and before writing to anything outside this folder (proxy configs,
  the user's documents). If your shell is not elevated, give the user the exact command to paste
  into "Windows PowerShell (Admin)" and ask them to paste the output back to you.
- Keystroke-sending steps (module 03) must run in a normal, NON-elevated PowerShell, with the user
  watching and their hands off the keyboard.

## Flow

Work through these modules in order, finishing each before the next. Each file says what to do,
what to check and when to stop.

1. `prompts/01-audit.md` (read-only): find the Sogou version, folders, active profile, proxies and
   security software; scan for extra domains; run the dry run; propose `config/` additions.
2. `prompts/02-harden.md`: apply network isolation and debloat, handle local proxies, reboot.
3. `prompts/99-verify-and-rollback.md`: verify everything, including that the settings window opens.
4. `prompts/03-english-words.md` (optional): teach Sogou the English words this user types.
5. `prompts/04-custom-phrases.md` (optional): fixes for the user's own typos.
6. `prompts/05-fuzzy-pinyin.md` (optional): swapped-letter slips in Chinese pinyin.

After each module, give the user a short summary: what changed, what to check, what is next.
If anything fails twice, stop, show the exact error and offer `scripts/rollback-sogou.ps1`.

## The no-agent alternative

Users without an AI agent can double-click `Start-Here.cmd`, which offers the same steps as a menu
using the baseline settings. Mention it if the user prefers clicking to chatting.
