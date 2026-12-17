---
module: 01-audit
os: windows
requires_admin: no (the dry run in step 7 is more complete when elevated)
risk_level: read-only (writes only to config/ after the user agrees)
---

# 01 Audit: learn this machine before changing anything

Goal: adapt the generic scripts to this PC. Everything in this module is read-only, except that at the
end you may write `config/extra-domains.txt` and `config/extra-whitelist.txt` once the user agrees.

## Steps

1. **Windows and Sogou version.** Read the install folder from
   `HKLM:\SOFTWARE\WOW6432Node\SogouInput` (default value), falling back to
   `C:\Program Files (x86)\SogouInput`. The version is the name of the `x.y.z.w` subfolder. Also
   check `C:\Windows\SysWOW64\IME\SogouPY` and `C:\Windows\System32\IME\SogouPY`. If Sogou is not
   installed, stop and tell the user.

2. **Profiles.** List `%USERPROFILE%\AppData\LocalLow\SogouPY` and every folder under
   `...\LocalLow\SogouPY.users\`. A `SogouPY.users\<id>` folder means a Sogou account is signed in;
   that folder is usually the live profile (newest `env.ini` / `sgim_eng_usr.bin`). Tell the user that
   after hardening, Sogou account sync, cloud candidates, online skins and online dictionaries stop.
   If they rely on any of these, stop here and let them decide.

3. **Settings-window files.** The scripts never touch these names, because Sogou's modern settings
   window needs them: `SogouImeBroker.exe`, `SGTool.exe`, `SGMyInput.exe`, `SGWebRender.exe`,
   `SGSmartAssistant.exe`, `sgtool.dll`, `beacon_sdk.dll`, `qimei.dll`, `SGMiniBrowserHelperHost.dll`,
   `Resource.dll`, `UIPlugin.dll`, `ImeFunc.dll`, `UserExportDll.dll`, `sgutil.dll`, plus the folders
   `ProgramData\SogouInput\{SGCefCache,Components,SGMBrowser}`, `<install>\Components\SGRender`,
   `LocalLow\SogouPY*\{Components,RichInput}`.
   Then find out what this version's settings window really uses: ask the user to open Sogou settings
   (right-click the tray icon > Settings) and, while it is open, list the running processes whose path
   is inside the Sogou folders. Any of those executables, or any DLL in `scripts/sogou-common.ps1`'s
   `$DisableDllNames` / `$DenyExecNames` that the settings window needs, must be added to
   `config/extra-whitelist.txt`. If the settings window does not open even now, stop: fix Sogou first.
   Also look for whitelisted files that an earlier debloat tool renamed (`SGTool.exe.bak`,
   `SGWebRender.exe.bak` ...). Settings features fail silently without them (for example "Edit config file
   directly" calls `SGTool.exe --appid=phraseedit`). The harden script renames them back before it adds the
   firewall rules; mention it to the user.

4. **Local proxy.** Check the user's system proxy (`HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings`:
   `ProxyEnable`, `ProxyServer`, `AutoConfigURL`) and running proxy clients (Clash / Clash Verge /
   mihomo / v2rayN / Xray / sing-box / NekoRay / Hiddify ...). If one is in use, note its config
   location for module 02: Windows Firewall does not see traffic that goes through a local proxy, and
   proxy DNS (fake-ip, remote DNS) bypasses the hosts file.

5. **Security software.** Note antivirus suites that protect the hosts file (many Chinese and some
   Western suites do). If present, the hosts step may be blocked; module 02 tells the user how to allow it.

6. **Domain scan.** Run `python sogou_native/scan_domains.py` (needs Python 3; if missing, skip this
   step and say so). Look at the `NEW candidate` group only. Propose adding a host to
   `config/extra-domains.txt` only when it clearly belongs to the input method: pinyin / ime / sginput
   servers, telemetry and statistics, ad, push, update, promotion or bundled-tool servers. Never propose
   the protected roots listed in `00-start-here.md` or general Tencent services (mail, docs, pay, QQ,
   WeChat, Yuanbao ...). Show the user your proposed list with a one-line reason per host.

7. **Dry run.** Run `scripts\harden-and-debloat-sogou.ps1 -WhatIf` (elevated if possible; otherwise
   ask the user to run it in an admin PowerShell and paste the output). Summarise for the user:
   how many firewall rules, which components will be removed, which DLLs disabled, which settings
   changed. Point out anything that looks like it could break something they use.

## Output

A short audit report in the user's language: version, live profile, account sign-in, proxy, security
software, proposed `config/` additions, dry-run summary, and the risks you see. Write the `config/`
files only after the user says yes. Then go to `prompts/02-harden.md`.
