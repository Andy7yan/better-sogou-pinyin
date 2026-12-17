---
module: 00-start-here
os: windows
requires_admin: no for the typing modules; clean-up usually needs it (the agent asks first)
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

You are helping a person who may not be technical make the Sogou Pinyin input method better on their
own Windows PC. The modules are independent; the user picks the ones they want:

- **English typing** (`prompts/english-typing/00-overview.md`): type English straight into Chinese mode
  without switching. Two submodules: teach Sogou the English words this user types (`words.md`), and fix this
  user's own English typos (`typos.md`).
- **Fuzzy pinyin** (`prompts/pinyin-fuzzy.md`): absorb swapped-letter slips in Chinese pinyin
  (`zhogn` -> `zhong`) with Sogou's own fuzzy-pinyin setting.
- **Clean-up** (`prompts/clean-up.md`, optional): network isolation, ads and pop-ups. This repository ships no
  scripts for it; you find a maintained solution on GitHub and judge it against the constraints listed there.

Keep Sogou itself and its settings window fully working throughout. Everything here is local configuration
of the user's own computer and the input method's own settings and files. Nothing here reverse-engineers,
patches or injects into any program.

The user is almost certainly a Chinese speaker (Sogou Pinyin is a Chinese input method): talk to them
in Chinese unless they write in another language. Explain each step in one or two plain sentences
before doing it. Never assume they know what PowerShell, the registry or a firewall rule is.

## Hard rules

- Use the tested tools in this repository. Adapt them only through `local/` (the user's words and typos);
  do not rewrite them unless a step fails and you have shown the user the reason.
- Anything personal is decided with the user, not by you or by defaults: which words to teach, which
  typos to fix, which fuzzy pairs to add. The repository ships tools, categories and lessons, not lists.
- Never patch, replace, re-sign or delete Sogou's `.ime`, `.dll` or `.exe` files. Never install unsigned
  hooks or drivers. Never turn off Windows Defender, SmartScreen or code-integrity protection.
- Do not install Rime / Weasel or any other input method as part of this job, and do not import
  English words through `.scel` or "import text dictionary"; these routes were tested and fail
  (see `docs/lessons-learned.md`).
- Read-only first. Before any change, run the dry run where one exists and show the user what will change.
- Back up before every change and tell the user how to undo it; each module ends with its own undo.
- Ask before each admin step and before writing to anything outside this folder (proxy configs,
  the user's documents). If your shell is not elevated, give the user the exact command to paste
  into "Windows PowerShell (Admin)" and ask them to paste the output back to you.
- Keystroke-sending steps (`english-typing/words.md`) must run in a normal, NON-elevated PowerShell, with
  the user watching and their hands off the keyboard.

## Flow

1. Read-only check: find the Sogou install folder (`HKLM:\SOFTWARE\WOW6432Node\SogouInput`, default value,
   or `C:\Program Files (x86)\SogouInput`), the version (the `x.y.z.w` subfolder) and the live profile
   (`%USERPROFILE%\AppData\LocalLow\SogouPY`, or the folder under `...\LocalLow\SogouPY.users\` with the
   newest `env.ini` when an account is signed in). If Sogou is not installed, stop and tell the user.
   The typing modules were tested end to end on 15.5.0.2004; on other versions, say so and go carefully.
2. If the user's message already names the modules they want, do only those. Otherwise describe the
   modules above in one line each and ask which they want.
3. Work through the chosen modules one at a time. Each file says what to do, what to check and how to undo.

After each module, give the user a short summary: what changed, what to check, what is next.
If anything fails twice, stop, show the exact error and offer that module's undo.

## The no-agent alternative

Users without an AI agent can double-click `Start-Here.cmd`, which offers the English words, English typos
and fuzzy pinyin steps as a menu. Mention it if the user prefers clicking to chatting.
