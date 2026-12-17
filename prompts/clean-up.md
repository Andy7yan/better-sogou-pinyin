---
module: clean-up
os: windows
requires_admin: usually (depends on the solution the user picks)
risk_level: medium (changes system settings); read-only until the user picks a solution
---

# Clean-up: network isolation, ads and pop-ups, using an existing solution

This repository ships no scripts for this part. Many maintained projects on GitHub already cut Sogou off
the network and remove its ads and pop-ups, and Sogou changes with every update. Your job is to find a
current solution that fits this PC, let the user choose, and apply it safely. The constraints below come
from our own hardening experiments on Sogou 15.5 and 15.7; use them to judge the candidates.

## Steps

1. **Read-only check.** Find the install folder (`HKLM:\SOFTWARE\WOW6432Node\SogouInput`, default value, or
   `C:\Program Files (x86)\SogouInput`) and the version (the `x.y.z.w` subfolder). Find the live profile
   (`%USERPROFILE%\AppData\LocalLow\SogouPY`, or `...\SogouPY.users\<id>` when an account is signed in).
   Note any local proxy client (Clash / mihomo / v2rayN / sing-box ...) and any security software that
   protects the hosts file. Look for files an earlier tool renamed to `.bak` or `.disabled`.
2. **Search GitHub.** Search in Chinese and English (for example `搜狗输入法 去广告`, `搜狗输入法 弹窗`,
   `搜狗输入法 断网`, `sogou pinyin ads`, `sogou input firewall`). Prefer projects that:
   - say which Sogou versions they were tested on and were updated recently;
   - are readable scripts (PowerShell, batch, `.reg`), not opaque executables;
   - back up what they change and can undo it;
   - break none of the constraints below.
3. **Let the user choose.** Present two or three candidates: what each changes, its last update, the Sogou
   versions it claims, how to undo it, and any constraint it breaks. Read the chosen script yourself before
   running it, and point out anything it does beyond what it claims.
4. **Apply.** Back up first (export the registry keys and copy the files it will touch, unless the solution
   does this itself). Run a preview or dry run if it has one. Ask before every admin step; if your shell is
   not elevated, give the user the exact line for "Windows PowerShell (Admin)" and ask for the output.
5. **Verify** with the user after a reboot:
   - Sogou's settings window opens (right-click the tray icon > Settings) and settings can be changed.
   - Chinese typing works in a browser, an Office or WPS document, WeChat and a code editor.
   - No connections: in an elevated PowerShell,
     `Get-NetTCPConnection -State Established | Where-Object { (Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).Path -match 'Sogou' }`
     prints nothing while the user types for a minute.
   - No pop-ups or bubbles over a normal day of use.
6. **Tell the user how to undo it**, with the solution's own rollback and your backups.

## Constraints and pitfalls from testing

- **Never block the protected roots**: `qq.com`, `www.qq.com`, `weixin.qq.com`, `wx.qq.com`, `gtimg.com`,
  `tencent.com`, `sogou.com`, `www.sogou.com`. WeChat, QQ and Sogou search depend on them. Reject a solution
  that sinkholes or firewalls them.
- **Keep the settings window working.** Sogou's modern settings window needs `SogouImeBroker.exe`,
  `SGTool.exe`, `SGMyInput.exe`, `SGWebRender.exe`, `SGSmartAssistant.exe`, `sgtool.dll`, `beacon_sdk.dll`,
  `qimei.dll`, `SGMiniBrowserHelperHost.dll`, `Resource.dll`, `UIPlugin.dll`, `ImeFunc.dll`,
  `UserExportDll.dll`, `sgutil.dll`, and the folders `ProgramData\SogouInput\{SGCefCache,Components,SGMBrowser}`,
  `<install>\Components\SGRender` and `LocalLow\SogouPY*\{Components,RichInput}`. Many debloat tools rename
  `SGTool.exe`, `SGWebRender.exe` or `SGSmartAssistant.exe` to `.bak`; then "Edit config file directly"
  fails silently and the English typos module cannot work. To find what a version's settings window uses,
  open it while listing the running processes whose path is inside the Sogou folders.
- **Never patch Sogou's signed files.** `SogouPY.ime` and `SogouTSF.ime` are Authenticode-signed; modified or
  unsigned replacements are refused by Chrome, Edge and VS Code under Windows 11 code integrity. No unsigned
  hooks or drivers, and never turn off Windows Defender, SmartScreen or code integrity.
- **`env.ini` is UTF-16LE with a BOM, and Sogou writes it back.** A tool that saves it in another encoding
  breaks it. While Sogou runs it can rewrite its settings from memory, so a change may need repeating right
  after signing in. Useful keys seen on 15.5 and 15.7: `AutoUpdate`, `EnableCloudRequest`, `UseSkinManager`,
  `BrandDictShow`, `BrandDictUse`, `ShowRecomandTipIcon`, `OpenAppCenterByAddBtn`, `CustomSearchEngine`,
  `ShowSearchCand`, `EnableImePop`, `EnableStatusSkinPop`.
- **Updates undo the work.** After Sogou updated itself from 15.5 to 15.7, `AutoUpdate` was back to 1, and the
  executables sat in a new version folder; firewall rules made by path cover only the paths that existed when
  they were made. Check again after every update.
- **Pop-ups have more than one source.** Turning off skin recommendations does not stop them. Sogou polls for
  pop-ups (`Popup_TimeQueryInterval=3600` in `env.ini`, about once an hour) and also shows account-centre
  bubbles for level-ups, medals and active days (`UserLevelUpBubbleTime`, `UserMedalGotBubbleTime`,
  `UserActiveDayIncBubbleTime`). When a pop-up appears, list the Sogou processes sorted by start time: the one
  started seconds ago draws it.
- **Registry and file protections.** `sgbiz:` / `sgreg:` URL handlers are protected by their ACL, so even an
  administrator must take ownership before deleting them. A loaded DLL (for example in `Components\isgpet`)
  cannot be deleted; renaming it stops it loading, and the rest is finished after a reboot.
- **Local proxies bypass the firewall and hosts.** A program that hands traffic to Clash, v2rayN and the like
  is not seen by Windows Firewall, and proxy DNS can bypass the hosts file. Reject rules then belong in the
  proxy's own override mechanism (for Clash Verge / mihomo a Merge profile with `prepend-rules`), backed up
  first, never for the protected roots.
- **Security software may lock the hosts file.** Ask the user to allow the change there; never disable it
  yourself.
- **What the user gives up.** Isolation stops Sogou account sync, cloud candidates, online skins and online
  dictionaries. Tell the user before they choose.
