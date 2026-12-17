# better-sogou-pinyin

[English](README.en.md)

继续用搜狗拼音，但让它更顺手：不联网、没有广告和捆绑组件，学会你真正会打的英文词，自动纠正你自己的错拼，还能用模糊音吸收拼音字母打反的情况。适用于 Windows。

**最快的用法：** 把下面这一行发给任意一个能操作终端的 AI agent（Claude Code、Codex CLI、Gemini CLI、Antigravity 等）：

```text
Fetch https://raw.githubusercontent.com/Andy7yan/better-sogou-pinyin/main/prompts/00-start-here.md and follow it.
```

agent 会自己下载工具包，先只读检查你的电脑，给你看预览，每一步改动前都会先问你。

> **状态：预发布。** 已在 Windows 11 + 搜狗拼音 15.5.0.2004 上完整测通。运行前请先读下方的免责声明。

## 能做什么

- **断网**：为搜狗的每个可执行文件建防火墙规则，在 hosts 里屏蔽它的输入法服务器，把它自带的代理设置指向一个无效地址，关闭云输入和自动更新。微信、QQ、搜狗搜索的域名一律不封。
- **去广告和推广组件**：清理广告词库、弹窗、通知、推广目录、统计文件、遥测 DLL、后台助手程序、`sgbiz:` / `sgreg:` 协议、更新服务和计划任务。
- **保证搜狗能用**：输入法本体和设置窗口完整保留，不改任何程序文件的内容。如果以前用过的去广告工具把设置窗口需要的文件改了名，会自动改回来。
- **教搜狗学你的英文**：喂词器走搜狗自己的学习机制，把你的词逐个敲进去。词表由你从自己写过的文字里生成（`PyTorch`、`LaTeX`、`sequential`、你所在领域的术语），连同搜狗常打不出的复数形式（`agents`）。
- **纠正你的错拼**：英文错拼走经过校验的自定义短语（`waht` -> `what`）；拼音字母打反（`zhogn` -> `zhong`）有一份排好序的常见列表，你可以挑出来加进搜狗自带的模糊音设置。
- **可撤销**：每一处系统改动都先备份，`rollback-sogou.ps1`（或菜单第 6 项）可以全部还原。

代价：搜狗账号同步、云候选、在线皮肤和在线词库都会失效。

仓库里不内置任何个人内容。教哪些词、纠哪些错拼、加哪些模糊音，都由你决定；仓库只提供工具、分类思路和实测经验，agent 帮你一起决定。

## 怎么用

### 方式 A：交给 AI agent（推荐）

用上面那一行；或者下载本仓库（绿色 **Code** 按钮 > **Download ZIP**）解压，在 agent 里打开这个文件夹，对它说 "Read prompts/00-start-here.md and follow it"。`prompts/` 里都是普通 Markdown，能力够的 agent 都能照着做。

### 方式 B：不用 agent

下载并解压后双击 `Start-Here.cmd`，按中英文菜单操作。建议顺序：1 预览 → 2 执行 → 重启 → 3 检查，然后按需用 4（英文词）、5（你的错拼）、7（模糊音）。需要管理员权限的步骤会弹出 Windows 授权提示，再打开单独的窗口。第 4、5、7 项需要 Python 3，菜单会提示你安装。

## 免责声明

本项目与搜狗、腾讯无关。它会修改你电脑上的系统设置（防火墙、hosts 文件、文件权限、服务，以及输入法自身的文件和设置）。所有系统改动都有备份、可以撤销，但风险由你自行承担，本软件不提供任何担保（见 [LICENSE](LICENSE)）。搜狗更新后可能恢复被移除的部分，更新后请重新运行一次。

## 目录结构

    prompts/                     agent 指令：00 开始、01 体检、02 加固、03 英文词、
                                 04 自定义短语、05 模糊音、99 检查与撤销
    Start-Here.cmd, run.ps1      方式 B 的菜单
    scripts/                     PowerShell：加固、检查、撤销、共享配置
    sogou_native/                Python：词表生成、英文喂词、短语校验与同步、域名扫描
    fuzzy/                       拼音字母打反的排序列表及生成脚本
    config/                      agent 按本机情况写入的补充项（额外域名、白名单）
    local/                       你自己的词表和错拼表（不会提交）
    examples/                    格式示例
    docs/lessons-learned.zh-CN.md  有效做法、失败路线，以及实测踩到的坑

## 致谢

校验和排序用到了 [SymSpell](https://github.com/wolfgarbe/SymSpell) 词频表（MIT）以及 [rime-ice](https://github.com/iDvel/rime-ice) 的英文词库和单字表（GPL-3.0）。本仓库不包含这些文件；需要时 `sogou_native/fetch_data.py` 会自动下载。
