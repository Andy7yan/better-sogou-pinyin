#Requires -Version 5.1
<#
.SYNOPSIS
    Read-only check of every layer applied by harden-and-debloat-sogou.ps1, plus the settings-UI whitelist.
.DESCRIPTION
    Prints PASS / FAIL / WARN per check and exits 1 if any check fails. Changes nothing.
    Firewall and service details are most complete from an elevated shell.
#>
[CmdletBinding()]
param([string]$TargetUser)

Set-StrictMode -Version 1.0
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'sogou-common.ps1')

$user = Resolve-SogouTargetUser -UserName $TargetUser
$installRoot = Get-SogouInstallRoot
$profileDirs = @(Get-SogouProfileDirs -LocalLow $user.LocalLow)
$whitelistDirs = @(Get-SogouWhitelistDirs -InstallRoot $installRoot -ProfileDirs $profileDirs)
$script:Fail = 0
$script:Warn = 0

function Report {
    param([string]$Status, [string]$Message)
    $color = @{ PASS = 'Green'; FAIL = 'Red'; WARN = 'Yellow'; INFO = 'Gray' }[$Status]
    Write-Host ("  [{0}] {1}" -f $Status, $Message) -ForegroundColor $color
    if ($Status -eq 'FAIL') { $script:Fail++ }
    if ($Status -eq 'WARN') { $script:Warn++ }
}

Write-Host "Target user: $($user.UserName); install: $installRoot"
Write-Host "Profiles: $($profileDirs -join '; ')"

$proxy = Get-LocalProxyInfo -User $user
if ($proxy.SystemProxy -or $proxy.ProxyProcesses.Count) {
    Report WARN ("Local proxy in use (system proxy: {0}; processes: {1}); confirm REJECT rules for Sogou domains in the proxy (prompts\02-harden.md)" -f $proxy.SystemProxy, ($proxy.ProxyProcesses -join ', '))
}

Write-Host "`n[1] Firewall" -ForegroundColor Cyan
$idx = Get-SogouFirewallIndex
$allow = @($idx.Rules | Where-Object {
        "$($_.Action)" -eq 'Allow' -and "$($_.Enabled)" -eq 'True' -and
        ($_.DisplayName -match 'sogou' -or "$($idx.App[$_.Name])" -match 'sogou')
    })
if ($allow.Count -eq 0) { Report PASS 'No enabled Allow rule for Sogou' } else { Report FAIL "Enabled Allow rules remain: $((($allow | Select-Object -ExpandProperty DisplayName -Unique) -join ', '))" }
$blocks = @($idx.Rules | Where-Object { $_.Group -eq $script:HardenTag -and "$($_.Enabled)" -eq 'True' -and "$($_.Action)" -eq 'Block' })
$exes = @()
foreach ($root in Get-SogouExeRoots -InstallRoot $installRoot) {
    $exes += @(Get-ChildItem -LiteralPath $root -Recurse -File -Filter '*.exe' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\SGCefCache\\' } | Select-Object -ExpandProperty FullName)
}
$exes = @($exes | Sort-Object -Unique)
$covered = @{}
foreach ($r in $blocks) {
    $prog = "$($idx.App[$r.Name])"
    if ($prog) { $covered["$($prog.ToLowerInvariant())|$($r.Direction)"] = $true }
}
$missing = @($exes | Where-Object { -not ($covered["$($_.ToLowerInvariant())|Outbound"] -and $covered["$($_.ToLowerInvariant())|Inbound"]) })
if ($blocks.Count -eq 0) { Report FAIL "No $script:HardenTag block rules (needs an elevated shell to read, or harden not run)" }
elseif ($missing.Count -eq 0) { Report PASS "$($exes.Count) executables blocked in and out ($($blocks.Count) rules)" }
else { Report FAIL "Not blocked (new files after an update?): $($missing -join '; ')" }

Write-Host "`n[2] URI protocols" -ForegroundColor Cyan
$uriLeft = @()
$roots = @('Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes', 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Classes')
if ($user.HkuRoot) { $roots += "$($user.HkuRoot)\SOFTWARE\Classes" }
foreach ($root in $roots) {
    foreach ($n in 'sgbiz', 'sgreg') {
        if (Test-Path -LiteralPath (Join-Path $root $n)) { $uriLeft += (Join-Path $root $n) }
    }
}
if ($uriLeft.Count -eq 0) { Report PASS 'sgbiz / sgreg protocols absent' } else { Report FAIL "Still registered: $($uriLeft -join '; ')" }

Write-Host "`n[3] Service and tasks" -ForegroundColor Cyan
foreach ($s in @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'sogou' -or $_.PathName -match 'sogou' })) {
    if ($s.StartMode -eq 'Disabled' -and $s.State -ne 'Running') { Report PASS "$($s.Name) disabled and stopped" } else { Report FAIL "$($s.Name) StartMode=$($s.StartMode) State=$($s.State)" }
}
foreach ($t in @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { Test-SogouTask $_ })) {
    if ("$($t.State)" -eq 'Disabled') { Report PASS "Task $($t.TaskName) disabled" } else { Report FAIL "Task $($t.TaskName) state $($t.State)" }
}

Write-Host "`n[4] hosts" -ForegroundColor Cyan
$hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$htext = ''
if (Test-Path -LiteralPath $hosts) { $htext = [IO.File]::ReadAllText($hosts) }
if ($htext -match [regex]::Escape($script:HostsBegin)) {
    $present = @($script:HostsDomains | Where-Object { $htext -match ('(?m)^0\.0\.0\.0\s+' + [regex]::Escape($_) + '\s*$') })
    if ($present.Count -eq $script:HostsDomains.Count) { Report PASS "All $($present.Count) domains sinkholed" } else { Report FAIL "Only $($present.Count)/$($script:HostsDomains.Count) domains present" }
} else { Report FAIL 'Sinkhole block missing' }
foreach ($root in $script:ForbiddenHostsRoots) {
    if ($htext -match ('(?m)^\s*[0-9a-fA-F\.:]+\s+' + [regex]::Escape($root) + '\s*$')) { Report FAIL "Protected root domain $root is sinkholed" }
}
foreach ($probe in 'config.pinyin.sogou.com', 'sginput.qq.com') {
    try {
        $ips = @([System.Net.Dns]::GetHostAddresses($probe) | ForEach-Object { $_.IPAddressToString })
        if ($ips -contains '0.0.0.0') { Report PASS "$probe resolves to 0.0.0.0" } else { Report WARN "$probe resolves to $($ips -join ',') (DNS cache? run ipconfig /flushdns)" }
    } catch { Report PASS "$probe does not resolve" }
}
foreach ($probe in 'weixin.qq.com', 'www.qq.com') {
    try {
        $ips = @([System.Net.Dns]::GetHostAddresses($probe) | ForEach-Object { $_.IPAddressToString })
        if ($ips -contains '0.0.0.0') { Report FAIL "$probe is sinkholed" } else { Report PASS "$probe still resolves normally" }
    } catch { Report WARN "$probe did not resolve (offline?)" }
}

Write-Host "`n[5] Ad components" -ForegroundColor Cyan
foreach ($p in $profileDirs) {
    foreach ($n in $script:AdScelNames) {
        if (Test-Path -LiteralPath (Join-Path $p "scd\$n")) { Report FAIL "Ad dictionary present: $(Join-Path $p "scd\$n")" }
    }
}
foreach ($t in Get-SogouLockTargets -InstallRoot $installRoot -ProfileDirs $profileDirs) {
    if (-not (Test-Path -LiteralPath $t)) { continue }
    $i = Get-Item -LiteralPath $t -Force
    if (-not $i.PSIsContainer -and $i.Length -eq 0 -and (Test-EveryoneDeny -Path $t -Mask $script:MaskWriteOrDelete)) { Report PASS "Locked $t" }
    elseif (Test-SogouWhitelisted -Path $t -WhitelistDirs $whitelistDirs) { Report INFO "Whitelisted, left alone: $t" }
    else { Report FAIL "Not locked: $t" }
}

Write-Host "`n[6] Binaries" -ForegroundColor Cyan
$files = @()
foreach ($r in Get-SogouExeRoots -InstallRoot $installRoot) {
    $files += @(Get-ChildItem -LiteralPath $r -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\SGCefCache\\' })
}
foreach ($f in $files) {
    if ($script:DisableDllNames -contains $f.Name) { Report FAIL "Active telemetry DLL: $($f.FullName)" }
    if ($f.Name -like '*.dll.disabled') { Report PASS "Disabled $($f.Name)" }
    if ($script:DenyExecNames -contains $f.Name) {
        if (Test-EveryoneDeny -Path $f.FullName -Mask $script:MaskExecute) { Report PASS "Exec denied $($f.FullName)" } else { Report FAIL "Executable: $($f.FullName)" }
    }
    if ($script:WhitelistNames -contains $f.Name) {
        if (Test-EveryoneDeny -Path $f.FullName -Mask $script:MaskAny) { Report FAIL "Whitelisted file has a deny ACE: $($f.FullName)" }
        elseif ($f.Length -eq 0) { Report FAIL "Whitelisted file is empty: $($f.FullName)" }
    }
}
foreach ($w in $script:WhitelistNames) {
    if (-not ($files | Where-Object { $_.Name -ieq $w })) {
        $renamed = @($files | Where-Object { $_.Name -match ('^' + [regex]::Escape($w) + '\.(bak|disabled|old)$') })
        if ($renamed.Count) { Report FAIL "Settings-window file renamed (by another tool?): $($renamed[0].FullName); run harden to restore it" }
        else { Report INFO "Whitelist file not present in this Sogou build: $w" }
    }
}
foreach ($d in $whitelistDirs) {
    if (Test-Path -LiteralPath $d) {
        $i = Get-Item -LiteralPath $d -Force
        if ($i.PSIsContainer) { Report PASS "Whitelist dir intact: $d" } else { Report FAIL "Whitelist dir replaced by a file: $d" }
    }
}

Write-Host "`n[7] Configuration" -ForegroundColor Cyan
foreach ($p in $profileDirs) {
    $envIni = Join-Path $p 'env.ini'
    if (Test-Path -LiteralPath $envIni) {
        $ini = Read-SogouIni $envIni
        if ($ini.Encoding -ne 'utf16le') { Report FAIL "$envIni lost its UTF-16LE BOM ($($ini.Encoding))" }
        $bad = @($script:EnvIniSettings.Keys | Where-Object { (Get-IniValue -Text $ini.Text -Section 'Setting' -Key $_) -ne $script:EnvIniSettings[$_] })
        if ($bad.Count -eq 0) { Report PASS "env.ini locked ($p)" } else { Report FAIL "env.ini keys not set in ${p}: $($bad -join ', ')" }
    }
    $proxy = Join-Path $p 'proxyInfo.ini'
    if (Test-Path -LiteralPath $proxy) {
        $ini = Read-SogouIni $proxy
        $srv = Get-IniValue -Text $ini.Text -Section 'ProxyInfo' -Key 'Server'
        $port = Get-IniValue -Text $ini.Text -Section 'ProxyInfo' -Key 'Port'
        if ($srv -eq '127.0.0.1' -and $port -eq '1') { Report PASS "Dead proxy set ($p)" } else { Report FAIL "proxyInfo.ini Server=$srv Port=$port ($p)" }
    }
    $ext = Join-Path $p 'extension.conf'
    if (Test-Path -LiteralPath $ext) {
        if ((Read-SogouIni $ext).Text -match 'bool:true') { Report FAIL "extension.conf still has bool:true ($p)" } else { Report PASS "extension.conf all false ($p)" }
    }
}
if ($user.HkuRoot) {
    $key = "$($user.HkuRoot)\Software\SogouInput"
    foreach ($name in $script:RegistrySettings.Keys) {
        $v = $null
        try { $v = (Get-ItemProperty -LiteralPath $key -Name $name -ErrorAction Stop).$name } catch { }
        if ($null -ne $v -and [int]$v -eq [int]$script:RegistrySettings[$name]) { Report PASS "$name=$v" } else { Report FAIL "$name is '$v'" }
    }
} else { Report WARN "Registry hive of $($user.UserName) not loaded" }

Write-Host ''
Write-Host ("Result: {0} failure(s), {1} warning(s)" -f $script:Fail, $script:Warn) -ForegroundColor $(if ($script:Fail) { 'Red' } else { 'Green' })
Write-Host 'Manual check: open Sogou settings (right-click the tray icon > Settings) and confirm the settings window loads.'
if ($script:Fail) { exit 1 } else { exit 0 }
