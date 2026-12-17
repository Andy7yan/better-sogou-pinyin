# AGENTS.md

This repository is a toolkit an AI agent runs on a user's Windows PC to upgrade the Sogou Pinyin input
method: English typing in Chinese mode (the user's own words and typo fixes) and fuzzy pinyin. Network
isolation and debloat are left to existing projects, which `prompts/clean-up.md` helps the agent choose.

Start with `prompts/00-start-here.md` and follow it; it lists the other modules and the hard rules.
Raw URL: https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md

Repository conventions for contributors' agents:

- Nothing fitted to one person or one machine is committed: personal word and typo lists live in `local/`
  (ignored).
- Each prompt module is independent and ends with its own undo.
- Scripts are ASCII-only (Windows PowerShell 5.1 reads BOM-less files as ANSI); `run.ps1` is UTF-8 with BOM.
- Lessons from testing go in `docs/lessons-learned.md` and its Chinese twin.
