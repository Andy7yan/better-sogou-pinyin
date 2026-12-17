---
module: 02-harden
os: windows
requires_admin: yes
risk_level: reversible (backed up; scripts/rollback-sogou.ps1 undoes it)
---

# 02 Harden: cut Sogou off the network and remove its ad components

Prerequisite: `01-audit.md` is done and the user agreed to its dry-run summary.

## What the script does (explain this to the user in plain words first)

`scripts\harden-and-debloat-sogou.ps1` applies seven layers, backing up everything to
`backups\<timestamp>\` with a `manifest.json` that `rollback-sogou.ps1` replays in reverse:

1. Firewall: removes Sogou's own Allow rules and blocks every Sogou executable, in and out.
2. URI protocols: removes Sogou's custom URL handlers (`sgbiz:`, `sgreg:` ...), a known attack surface.
3. Service and tasks: stops and disables `SogouSvc` and Sogou scheduled tasks.
4. hosts: points the Sogou / Tencent input-method servers (baseline list plus `config/extra-domains.txt`)
   to `0.0.0.0` inside a `# BEGIN SOGOU-HARDEN` / `# END SOGOU-HARDEN` block.
5. Ad components: removes ad cell dictionaries and replaces promotion folders and statistics files with
   empty, read-only, write-denied files so they cannot come back.
6. Binaries: renames telemetry DLLs to `.dll.disabled` and denies execution of background helpers.
7. Settings: turns off auto-update, cloud requests, brand dictionaries, recommendations and search
   candidates in every profile's `env.ini` (keeping its UTF-16 encoding), points Sogou's own proxy
   setting at a dead address, disables extension modules and sends no usage statistics.

The settings-window files listed in `01-audit.md` (plus `config/extra-whitelist.txt`) are never touched.

## Steps

1. Ask the user to save their work in other apps; Sogou background processes will be stopped.
2. Run, elevated, from the repository root:
   `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\harden-and-debloat-sogou.ps1`
   If your shell is not elevated, give the user that line to run in "Windows PowerShell (Admin)" and
   ask for the full output.
3. Read the result. Exit code 0 is clean. Exit code 2 lists steps that need attention:
   - "files may be in use": ask the user to reboot, then run the same command again (it is idempotent).
   - hosts write refused: security software is protecting the hosts file. Ask the user to allow the
     change in that software (or pause its hosts protection), then run again. Do not disable the
     antivirus yourself.
   - anything else: show the exact message, explain it, and decide with the user whether to retry,
     skip that layer (`-SkipLayer <Name>`) or roll back.
4. Local proxy (only if `01-audit.md` found one). Firewall rules do not apply to traffic a program
   hands to a local proxy, and proxy DNS can bypass the hosts file. With the user's permission, and
   after backing up the proxy config, add reject rules at the top of the proxy's rules, using the
   client's own override mechanism so subscription updates do not erase them (for Clash Verge /
   mihomo: a Merge profile with `prepend-rules`; for v2rayN: a routing rule sending these domains to
   the block outbound). For Clash-family clients the rules look like:
   - `DOMAIN-SUFFIX,<each domain from the hosts block>,REJECT`
   - `PROCESS-NAME,<each Sogou .exe name>,REJECT`
   Never add a rule for the protected roots listed in `00-start-here.md`.
5. Ask the user to reboot (or sign out and back in) so every application reloads the input method.
6. Go to `prompts/99-verify-and-rollback.md`.

## If the settings window stops opening

Run `scripts\rollback-sogou.ps1` (elevated), confirm the window opens again, find which file it needs
(open settings while listing Sogou processes, as in `01-audit.md` step 3), add that file name to
`config/extra-whitelist.txt`, and run this module again.
