# better-sogou-pinyin

[中文说明](README.md)

Keep Sogou Pinyin and type English straight into Chinese mode, without switching: teach it the English
words you write, fix your own English typos, and absorb swapped-letter slips in pinyin. For Windows.

## Give this to your AI agent

Send any one of these lines to a terminal AI agent (Claude Code, Codex CLI, Gemini CLI, Antigravity ...). It
checks your PC read-only first, asks before every change, and every module can be undone.

Everything, with the agent asking which modules you want:

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it.
```

English typing only (your words and your English typos):

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it. I only want the English typing module.
```

Fuzzy pinyin only:

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it. I only want the fuzzy pinyin module.
```

Network isolation, ads and pop-ups only (the agent finds an existing solution on GitHub and checks it against
the constraints we found in testing):

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it. I only want the clean-up module.
```

---

The English typing and fuzzy pinyin modules were tested end to end on Windows 11 with Sogou Pinyin
15.5.0.2004. Not affiliated with Sogou or Tencent; use at your own risk, no warranty (see [LICENSE](LICENSE)).
