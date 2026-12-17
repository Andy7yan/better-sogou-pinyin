---
module: 99-verify-and-rollback
os: windows
requires_admin: yes for verification of firewall and services; rollback needs admin
risk_level: read-only (verification); reversible (rollback)
---

# 99 Verify, and roll back if needed

## Verify (after the reboot from module 02)

1. Run, elevated: `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify-sogou.ps1`
   It checks every layer and exits 1 if anything failed. Explain each FAIL in plain words.
   - `env.ini keys not set`: Sogou was running and wrote its old settings back. Run module 02 once
     more right after signing in, before typing anything, then verify again.
   - `Not blocked (new files after an update?)` or an active telemetry DLL: Sogou updated itself or was
     reinstalled. Run module 02 again.
   - DNS probe WARN: run `ipconfig /flushdns` and check again.
   - proxy WARN: confirm the reject rules from module 02 step 4 are active in the proxy client.
2. Manual checks with the user:
   - Sogou settings window opens (right-click tray icon > Settings) and settings can be changed.
   - Typing Chinese works in a browser, an Office or WPS document, WeChat, and a code editor.
   - No connections: in an elevated PowerShell,
     `Get-NetTCPConnection -State Established | Where-Object { (Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).Path -match 'Sogou' }`
     should print nothing while the user types for a minute.
3. Tell the user the limits: Sogou still runs inside every application (that is how input methods
   work), so the in-app parts are contained by the hosts block and proxy rules rather than the firewall.
   A Sogou update can restore removed parts; re-run modules 02 and 99 after any update.

## Roll back

`scripts\rollback-sogou.ps1` (elevated) undoes every recorded change, newest run first: firewall rules,
URL handlers, service and tasks, the hosts block, removed and locked files, renamed DLLs, execute denies,
edited settings and registry values. Use `-WhatIf` to preview and `-BackupDir backups\<timestamp>` to undo
a single run. Backups are kept afterwards. Then ask the user to reboot.

Custom phrases are undone by restoring `backups\phrase-edit\PhraseEdit-<time>.txt` through the same
"Edit config file directly" procedure, or by deleting the block that starts with
`; ---- sogou custom phrases`. Learned English words are removed in Sogou settings (user lexicon).
