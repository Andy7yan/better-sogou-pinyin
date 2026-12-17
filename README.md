# better-sogou-pinyin

[English](README.en.md)

继续用搜狗拼音，在中文模式下直接打英文，不用来回切换：教会它你常写的英文词，纠正你自己的英文错拼，再用模糊音吸收拼音字母打反。适用于 Windows。

## 发给你的 AI agent

把下面任意一行发给能操作终端的 AI agent（Claude Code、Codex CLI、Gemini CLI、Antigravity 等）。它会先只读检查你的电脑，每一步改动前都会先问你，每个模块都能撤销。

全部模块，由 agent 问你要哪些：

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it.
```

只要英文输入（教词和纠正英文错拼）：

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it. I only want the English typing module.
```

只要拼音模糊音：

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it. I only want the fuzzy pinyin module.
```

只要断网、去广告、去弹窗（agent 会在 GitHub 上找现成的方案，按我们实测总结的约束帮你挑）：

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it. I only want the clean-up module.
```

---

英文输入和模糊音模块已在 Windows 11 + 搜狗拼音 15.5.0.2004 上实测通过。本项目与搜狗、腾讯无关，风险自负，不提供任何担保，见 [LICENSE](LICENSE)。
