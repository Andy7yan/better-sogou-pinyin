#Requires -Version 5.1
<#
.SYNOPSIS
    Cuts Sogou Pinyin off the network and strips its ad / telemetry components, keeping the IME and its settings UI usable.
.DESCRIPTION
    Seven layers: firewall, URI protocols, service and scheduled tasks, hosts sinkhole, ad component removal,
    telemetry DLL / EXE disabling, configuration lock-down. Every change is backed up under
    <repository root>\backups\<timestamp>\ and recorded in manifest.json so rollback-sogou.ps1 can undo it.
    Run from an elevated PowerShell. Supports -WhatIf and -Confirm.
.PARAMETER TargetUser
    Windows account whose Sogou profile (AppData\LocalLow\SogouPY*) and HKCU settings are changed.
    Defaults to the user who owns explorer.exe, so elevating with another admin account still targets the desktop user.
.PARAMETER SkipLayer
    Layer names to skip: Firewall, Uri, Services, Hosts, Debloat, Binaries, Config.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [string]$TargetUser,
    [string]$BackupRoot,
    [ValidateSet('Firewall', 'Uri', 'Services', 'Hosts', 'Debloat', 'Binaries', 'Config')]
    [string[]]$SkipLayer = @()
)

Set-StrictMode -Version 1.0
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'sogou-common.ps1')

$script:Cmd = $PSCmdlet
$script:IsDryRun = [bool]$WhatIfPreference
$toolRoot = Split-Path $PSScriptRoot -Parent
if (-not $BackupRoot) { $BackupRoot = Join-Path $toolRoot 'backups' }

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $script:IsDryRun) {
    throw 'Run this script from an elevated (Administrator) PowerShell, or add -WhatIf for a dry run.'
}

$user = Resolve-SogouTargetUser -UserName $TargetUser
$installRoot = Get-SogouInstallRoot
$versionDirs = Get-SogouVersionDirs -InstallRoot $installRoot
$profileDirs = @(Get-SogouProfileDirs -LocalLow $user.LocalLow)
$programData = Get-SogouProgramDataRoot
$whitelistDirs = @(Get-SogouWhitelistDirs -InstallRoot $installRoot -ProfileDirs $profileDirs)

Write-Host "Target user     : $($user.UserName) ($($user.Sid))"
Write-Host "Profile root    : $($user.ProfileRoot)"
Write-Host "Install root    : $installRoot"
Write-Host "Version dirs    : $($versionDirs -join '; ')"
Write-Host "Sogou profiles  : $($profileDirs -join '; ')"
Write-Host "ProgramData     : $programData"
Write-Host "Dry run         : $script:IsDryRun"
if (-not $installRoot) { throw 'Sogou install directory not found.' }
$proxy = Get-LocalProxyInfo -User $user
if ($proxy.SystemProxy -or $proxy.ProxyProcesses.Count) {
    Write-Warning ("Local proxy detected (system proxy: {0}; processes: {1}). Firewall rules do not cover traffic that goes through a local proxy, and proxy DNS can bypass hosts. Add REJECT rules in the proxy as described in prompts\02-harden.md." -f $proxy.SystemProxy, ($proxy.ProxyProcesses -join ', '))
}
if ($profileDirs.Count -eq 0) { Write-Warning "No SogouPY profile under $($user.LocalLow); profile-level steps will be skipped." }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$script:BackupDir = Join-Path $BackupRoot $stamp
$script:Manifest = New-Object System.Collections.Generic.List[object]
$script:Failures = New-Object System.Collections.Generic.List[string]
if (-not $script:IsDryRun) {
    New-Item -ItemType Directory -Path (Join-Path $script:BackupDir 'files') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $script:BackupDir 'reg') -Force | Out-Null
}

function Save-Manifest {
    if ($script:IsDryRun) { return }
    $obj = [pscustomobject]@{
        Created     = $stamp
        TargetUser  = $user.UserName
        Sid         = $user.Sid
        HkuRoot     = $user.HkuRoot
        InstallRoot = $installRoot
        Actions     = $script:Manifest.ToArray()
    }
    $obj | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $script:BackupDir 'manifest.json') -Encoding UTF8
}

function Add-Action {
    param([hashtable]$Entry)
    $script:Manifest.Add([pscustomobject]$Entry)
    Save-Manifest
}

function Add-Failure {
    param([string]$Message)
    $script:Failures.Add($Message)
    Write-Warning $Message
}

function Get-BackupPathFor {
    param([string]$Path)
    $rel = ($Path -replace '^([A-Za-z]):', '$1') -replace '[\\/]+', '\'
    Join-Path (Join-Path $script:BackupDir 'files') $rel
}

function Backup-Item {
    param([string]$Path)
    $dest = Get-BackupPathFor $Path
    $parent = Split-Path $dest -Parent
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    if (Test-Path -LiteralPath $Path -PathType Container) {
        Copy-Item -LiteralPath $Path -Destination $dest -Recurse -Force
    } else {
        Copy-Item -LiteralPath $Path -Destination $dest -Force
    }
    $dest
}

function Invoke-Icacls {
    param([string[]]$Arguments)
    $out = & icacls.exe @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "icacls $($Arguments -join ' ') failed: $out" }
}

function Stop-SogouProcesses {
    $roots = @(Get-SogouExeRoots -InstallRoot $installRoot)
    $procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
            $p = $null
            try { $p = $_.Path } catch { }
            if (-not $p) { return $false }
            foreach ($r in $roots) { if ($p.StartsWith($r + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true } }
            return $false
        })
    foreach ($proc in $procs) {
        if ($script:Cmd.ShouldProcess("$($proc.ProcessName) (PID $($proc.Id))", 'Stop Sogou background process')) {
            try { Stop-Process -Id $proc.Id -Force -ErrorAction Stop } catch { Add-Failure "Could not stop $($proc.ProcessName): $($_.Exception.Message)" }
        }
    }
    if (-not $script:IsDryRun -and $procs.Count -gt 0) { Start-Sleep -Seconds 2 }
}

# ---------------------------------------------------------------- Layer 1: firewall
function Invoke-FirewallLayer {
    Write-Host "`n[1/7] Firewall" -ForegroundColor Cyan
    Write-Host '  Reading firewall rules (can take a minute)...'
    $idx = Get-SogouFirewallIndex
    $allowRules = @($idx.Rules | Where-Object {
            "$($_.Action)" -eq 'Allow' -and $_.Group -ne $script:HardenTag -and
            ($_.DisplayName -match 'sogou' -or "$($idx.App[$_.Name])" -match 'sogou')
        })
    foreach ($r in $allowRules) {
        $app = $idx.App[$r.Name]; $proto = ''; $lport = @(); $rport = @()
        $port = $r | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue
        if ($port) { $proto = "$($port.Protocol)"; $lport = @($port.LocalPort); $rport = @($port.RemotePort) }
        if ($script:Cmd.ShouldProcess("$($r.DisplayName) [$($r.Direction)] $app", 'Remove Allow firewall rule')) {
            try {
                Remove-NetFirewallRule -Name $r.Name -ErrorAction Stop
                Add-Action @{
                    Type = 'fw-rule-deleted'; Name = $r.Name; DisplayName = $r.DisplayName; Direction = "$($r.Direction)"
                    Action = "$($r.Action)"; Enabled = "$($r.Enabled)"; Profile = "$($r.Profile)"; Program = $app
                    Protocol = $proto; LocalPort = $lport; RemotePort = $rport
                    Description = $r.Description; Group = $r.Group
                }
            } catch { Add-Failure "Remove rule $($r.DisplayName): $($_.Exception.Message)" }
        }
    }
    Write-Host "  Allow rules removed: $($allowRules.Count)"

    $exes = @()
    foreach ($root in Get-SogouExeRoots -InstallRoot $installRoot) {
        $exes += @(Get-ChildItem -LiteralPath $root -Recurse -File -Filter '*.exe' -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -notmatch '\\SGCefCache\\' } | Select-Object -ExpandProperty FullName)
    }
    $exes = @($exes | Sort-Object -Unique)
    $want = @{}
    foreach ($exe in $exes) { foreach ($dir in 'Outbound', 'Inbound') { $want["$($exe.ToLowerInvariant())|$($dir.ToLowerInvariant())"] = @($exe, $dir) } }

    $have = @{}
    $stale = New-Object System.Collections.Generic.List[string]
    foreach ($r in @($idx.Rules | Where-Object { $_.Group -eq $script:HardenTag })) {
        $key = "$("$($idx.App[$r.Name])".ToLowerInvariant())|$("$($r.Direction)".ToLowerInvariant())"
        $ok = "$($r.Action)" -eq 'Block' -and "$($r.Enabled)" -eq 'True' -and $want.ContainsKey($key) -and -not $have.ContainsKey($key)
        if ($ok) { $have[$key] = $true } else { $stale.Add($r.Name) }
    }
    if ($stale.Count -gt 0 -and $script:Cmd.ShouldProcess("$($stale.Count) outdated rules in group $script:HardenTag", 'Remove')) {
        try { Remove-NetFirewallRule -Name $stale.ToArray() -ErrorAction Stop } catch { Add-Failure "Remove outdated block rules: $($_.Exception.Message)" }
    }
    $created = 0
    foreach ($key in $want.Keys) {
        if ($have.ContainsKey($key)) { continue }
        $exe = $want[$key][0]; $dir = $want[$key][1]
        $leaf = Split-Path $exe -Leaf
        $hash = ([BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($exe.ToLowerInvariant())))).Replace('-', '').Substring(0, 8)
        $name = "$script:HardenTag $dir $leaf $hash"
        if ($script:Cmd.ShouldProcess($exe, "Create $dir Block rule")) {
            try {
                New-NetFirewallRule -DisplayName $name -Group $script:HardenTag -Direction $dir -Program $exe -Action Block -Profile Any -Enabled True -ErrorAction Stop | Out-Null
                $created++
            } catch { Add-Failure "Block rule $name : $($_.Exception.Message)" }
        }
    }
    if ($created -gt 0) { Add-Action @{ Type = 'fw-group-created'; Group = $script:HardenTag; Count = $created } }
    Write-Host "  Executables covered: $($exes.Count); rules already in place: $($have.Count); created: $created; outdated removed: $($stale.Count)"
}

# ---------------------------------------------------------------- Layer 2: URI protocols
function Invoke-UriLayer {
    Write-Host "`n[2/7] Custom URI protocols" -ForegroundColor Cyan
    $roots = @('Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes', 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Classes')
    if ($user.HkuRoot) { $roots += "$($user.HkuRoot)\SOFTWARE\Classes" }
    if ($user.Sid -and (Test-Path "Registry::HKEY_USERS\$($user.Sid)_Classes")) { $roots += "Registry::HKEY_USERS\$($user.Sid)_Classes" }
    $count = 0
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $names = @()
            try { $names = $key.GetValueNames() } catch { continue }
            if ($names -notcontains 'URL Protocol') { continue }
            $leaf = $key.PSChildName
            $isSogou = $leaf -match '^(sgbiz|sgreg|sogou|sgim|sgime|sgpinyin|sgmyinput|sgtool|sgwangzai|sgpet)'
            if (-not $isSogou) {
                $cmdKey = Join-Path $key.PSPath 'shell\open\command'
                try {
                    $cmdLine = (Get-ItemProperty -LiteralPath $cmdKey -ErrorAction Stop).'(default)'
                    if ($cmdLine -match 'sogou') { $isSogou = $true }
                } catch { }
            }
            if (-not $isSogou) { continue }
            if ($script:Cmd.ShouldProcess($key.Name, 'Export and delete URL protocol key')) {
                try {
                    $regFile = Join-Path (Join-Path $script:BackupDir 'reg') ("uri-{0}-{1}.reg" -f $leaf, $count)
                    $null = & reg.exe export $key.Name $regFile /y 2>&1
                    if ($LASTEXITCODE -ne 0) { throw "reg export failed for $($key.Name)" }
                    try {
                        Remove-Item -LiteralPath $key.PSPath -Recurse -Force -ErrorAction Stop
                    } catch {
                        Write-Host "  $($key.Name) is permission-protected; taking ownership to remove it"
                        Remove-ProtectedRegistryKey -NativeName $key.Name
                    }
                    Add-Action @{ Type = 'uri-deleted'; Key = $key.Name; RegFile = $regFile }
                } catch { Add-Failure "URI $($key.Name): $($_.Exception.Message)" }
            }
            $count++
        }
    }
    Write-Host "  URL protocol keys handled: $count"
}

# ---------------------------------------------------------------- Layer 3: service + scheduled tasks
function Invoke-ServicesLayer {
    Write-Host "`n[3/7] Service and scheduled tasks" -ForegroundColor Cyan
    $services = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'sogou' -or $_.PathName -match 'sogou' })
    foreach ($s in $services) {
        if ($s.StartMode -eq 'Disabled' -and $s.State -ne 'Running') { Write-Host "  $($s.Name) already disabled"; continue }
        if ($script:Cmd.ShouldProcess($s.Name, 'Stop and disable service')) {
            try {
                if ($s.State -eq 'Running') { Stop-Service -Name $s.Name -Force -ErrorAction Stop }
                Set-Service -Name $s.Name -StartupType Disabled -ErrorAction Stop
                Add-Action @{ Type = 'service'; Name = $s.Name; StartMode = $s.StartMode; State = $s.State }
            } catch { Add-Failure "Service $($s.Name): $($_.Exception.Message)" }
        }
    }
    $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { Test-SogouTask $_ })
    foreach ($t in $tasks) {
        if ($t.State -eq 'Disabled') { continue }
        if ($script:Cmd.ShouldProcess("$($t.TaskPath)$($t.TaskName)", 'Disable scheduled task')) {
            try {
                Disable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction Stop | Out-Null
                Add-Action @{ Type = 'task'; TaskPath = $t.TaskPath; TaskName = $t.TaskName; State = "$($t.State)" }
            } catch { Add-Failure "Task $($t.TaskName): $($_.Exception.Message)" }
        }
    }
    Write-Host "  Services found: $($services.Count); tasks found: $($tasks.Count)"
}

# ---------------------------------------------------------------- Layer 4: hosts sinkhole
function Invoke-HostsLayer {
    Write-Host "`n[4/7] hosts sinkhole" -ForegroundColor Cyan
    foreach ($d in $script:HostsDomains) {
        if ($script:ForbiddenHostsRoots -contains $d.ToLowerInvariant()) { throw "Refusing to sinkhole protected root domain $d" }
    }
    $hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $text = ''
    if (Test-Path -LiteralPath $hosts) { $text = [IO.File]::ReadAllText($hosts) }
    $pattern = '(?ms)^' + [regex]::Escape($script:HostsBegin) + '.*?^' + [regex]::Escape($script:HostsEnd) + '[^\r\n]*(\r?\n)?'
    $clean = [regex]::Replace($text, $pattern, '')
    $clean = $clean.TrimEnd("`r", "`n")
    $block = New-Object System.Text.StringBuilder
    [void]$block.AppendLine($script:HostsBegin + ' (managed by better-sogou-pinyin; remove with rollback-sogou.ps1)')
    foreach ($d in ($script:HostsDomains | Sort-Object -Unique)) { [void]$block.AppendLine("0.0.0.0 $d") }
    [void]$block.AppendLine($script:HostsEnd)
    $newText = $clean + "`r`n`r`n" + ($block.ToString() -replace "`r?`n", "`r`n")
    if ($newText -eq $text) { Write-Host '  hosts already up to date'; return }
    if ($script:Cmd.ShouldProcess($hosts, "Write $($script:HostsDomains.Count)-domain sinkhole block")) {
        try {
            $bak = Backup-Item $hosts
            [IO.File]::WriteAllText($hosts, $newText, (New-Object System.Text.UTF8Encoding($false)))
            Add-Action @{ Type = 'hosts'; Path = $hosts; Backup = $bak }
            $null = & ipconfig.exe /flushdns 2>&1
        } catch { Add-Failure "hosts: $($_.Exception.Message) (security software may be protecting the hosts file)" }
    }
}

# ---------------------------------------------------------------- Layer 5: ad components
function Disable-InUseFiles {
    param([string]$Directory)
    $n = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $Directory -Recurse -File -Force -ErrorAction SilentlyContinue)) {
        if ($f.Name -like '*.disabled') { continue }
        try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop }
        catch {
            try {
                Rename-Item -LiteralPath $f.FullName -NewName ($f.Name + '.disabled') -ErrorAction Stop
                $n++
            } catch { Add-Failure "Could not remove or rename in-use file $($f.FullName): $($_.Exception.Message)" }
        }
    }
    $n
}

function Lock-AsZeroByte {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    if (Test-SogouWhitelisted -Path $Path -WhitelistDirs $whitelistDirs) { Write-Host "  skip (whitelist) $Path"; return }
    $item = Get-Item -LiteralPath $Path -Force
    if (-not $item.PSIsContainer -and $item.Length -eq 0 -and (Test-EveryoneDeny -Path $Path -Mask $script:MaskWriteOrDelete)) {
        Write-Host "  already locked $Path"; return
    }
    $kind = if ($item.PSIsContainer) { 'dir' } else { 'file' }
    if (-not $script:Cmd.ShouldProcess($Path, "Back up, replace with 0-byte read-only file, deny Everyone write/delete ($kind)")) { return }
    try {
        $bak = Backup-Item $Path
        Add-Action @{ Type = 'lock-zero'; Path = $Path; Kind = $kind; Backup = $bak }
        if ($item.PSIsContainer) {
            try {
                Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
            } catch {
                $renamed = Disable-InUseFiles -Directory $Path
                throw "$($renamed) in-use file(s) renamed to .disabled so they stop loading; reboot and run this script again to finish"
            }
            [IO.File]::WriteAllBytes($Path, [byte[]]@())
        } else {
            if ($item.Attributes -band [IO.FileAttributes]::ReadOnly) { $item.Attributes = $item.Attributes -bxor [IO.FileAttributes]::ReadOnly }
            [IO.File]::WriteAllBytes($Path, [byte[]]@())
        }
        $f = Get-Item -LiteralPath $Path -Force
        $f.Attributes = $f.Attributes -bor [IO.FileAttributes]::ReadOnly
        Invoke-Icacls @($Path, '/deny', "$($script:EveryoneSid):(W,D)")
    } catch {
        Add-Failure "Lock $Path : $($_.Exception.Message)"
    }
}

function Invoke-DebloatLayer {
    Write-Host "`n[5/7] Ad components" -ForegroundColor Cyan
    foreach ($p in $profileDirs) {
        foreach ($n in $script:AdScelNames) {
            $scel = Join-Path $p "scd\$n"
            if (-not (Test-Path -LiteralPath $scel)) { continue }
            if ($script:Cmd.ShouldProcess($scel, 'Back up and remove ad cell dictionary')) {
                try {
                    $bak = Backup-Item $scel
                    Remove-Item -LiteralPath $scel -Force -ErrorAction Stop
                    Add-Action @{ Type = 'removed'; Path = $scel; Backup = $bak }
                } catch { Add-Failure "Remove $scel : $($_.Exception.Message)" }
            }
        }
    }
    foreach ($t in Get-SogouLockTargets -InstallRoot $installRoot -ProfileDirs $profileDirs) { Lock-AsZeroByte -Path $t }
}

# ---------------------------------------------------------------- Layer 6: telemetry DLLs and background EXEs
function Invoke-BinariesLayer {
    Write-Host "`n[6/7] Telemetry DLLs and background executables" -ForegroundColor Cyan
    $roots = @(Get-SogouExeRoots -InstallRoot $installRoot)
    $files = @()
    foreach ($r in $roots) {
        $files += @(Get-ChildItem -LiteralPath $r -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\SGCefCache\\' })
    }
    foreach ($f in $files) {
        if ($script:DisableDllNames -notcontains $f.Name) { continue }
        if (Test-SogouWhitelisted -Path $f.FullName -WhitelistDirs $whitelistDirs) { continue }
        $target = $f.FullName + '.disabled'
        if (Test-Path -LiteralPath $target) {
            Add-Failure "Both $($f.Name) and $($f.Name).disabled exist in $($f.DirectoryName); left untouched (Sogou update restored it?)"
            continue
        }
        if ($script:Cmd.ShouldProcess($f.FullName, 'Rename to .dll.disabled')) {
            try {
                Rename-Item -LiteralPath $f.FullName -NewName ($f.Name + '.disabled') -ErrorAction Stop
                Add-Action @{ Type = 'dll-renamed'; From = $f.FullName; To = $target }
            } catch { Add-Failure "Rename $($f.FullName): $($_.Exception.Message)" }
        }
    }
    foreach ($f in $files) {
        if ($script:DenyExecNames -notcontains $f.Name) { continue }
        if (-not (Test-Path -LiteralPath $f.FullName)) { continue }
        if (Test-SogouWhitelisted -Path $f.FullName -WhitelistDirs $whitelistDirs) { continue }
        if (Test-EveryoneDeny -Path $f.FullName -Mask $script:MaskExecute) { continue }
        if ($script:Cmd.ShouldProcess($f.FullName, 'Deny Everyone execute')) {
            try {
                Invoke-Icacls @($f.FullName, '/deny', "$($script:EveryoneSid):(X)")
                Add-Action @{ Type = 'exe-denied'; Path = $f.FullName }
            } catch { Add-Failure "Deny exec $($f.FullName): $($_.Exception.Message)" }
        }
    }
}

# ---------------------------------------------------------------- Layer 7: configuration
function Update-IniFile {
    param([string]$Path, [string]$Section, [System.Collections.IDictionary]$Values)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $ini = Read-SogouIni $Path
    $newText = Set-IniValues -Text $ini.Text -Section $Section -Values $Values
    if ($newText.TrimEnd() -eq $ini.Text.TrimEnd()) { Write-Host "  unchanged $Path"; return }
    if ($script:Cmd.ShouldProcess($Path, "Set [$Section] $(($Values.Keys | ForEach-Object { "$_=$($Values[$_])" }) -join ', ') (keep $($ini.Encoding))")) {
        try {
            $bak = Backup-Item $Path
            Write-SogouIni -Path $Path -Text $newText -Encoding $ini.Encoding
            Add-Action @{ Type = 'file-edited'; Path = $Path; Backup = $bak }
        } catch { Add-Failure "Edit $Path : $($_.Exception.Message)" }
    }
}

function Invoke-ConfigLayer {
    Write-Host "`n[7/7] Configuration" -ForegroundColor Cyan
    foreach ($p in $profileDirs) {
        Update-IniFile -Path (Join-Path $p 'env.ini') -Section 'Setting' -Values $script:EnvIniSettings
        Update-IniFile -Path (Join-Path $p 'proxyInfo.ini') -Section 'ProxyInfo' -Values $script:ProxyIniSettings
        $ext = Join-Path $p 'extension.conf'
        if (Test-Path -LiteralPath $ext) {
            $ini = Read-SogouIni $ext
            $newText = $ini.Text -replace 'bool:true', 'bool:false'
            if ($newText -ne $ini.Text -and $script:Cmd.ShouldProcess($ext, 'Set every bool:true to bool:false')) {
                try {
                    $bak = Backup-Item $ext
                    Write-SogouIni -Path $ext -Text $newText -Encoding $ini.Encoding
                    Add-Action @{ Type = 'file-edited'; Path = $ext; Backup = $bak }
                } catch { Add-Failure "Edit $ext : $($_.Exception.Message)" }
            }
        }
    }
    if (-not $user.HkuRoot) { Add-Failure "Registry hive of $($user.UserName) is not loaded; HKCU values skipped."; return }
    $key = "$($user.HkuRoot)\Software\SogouInput"
    if (-not (Test-Path $key)) {
        if ($script:Cmd.ShouldProcess($key, 'Create key')) { New-Item -Path $key -Force | Out-Null; Add-Action @{ Type = 'reg-key-created'; Key = $key } }
        elseif ($script:IsDryRun) { return }
    }
    foreach ($name in $script:RegistrySettings.Keys) {
        $want = [int]$script:RegistrySettings[$name]
        $existed = $false; $old = $null; $kind = $null
        try {
            $rk = Get-Item -LiteralPath $key -ErrorAction Stop
            if ($rk.GetValueNames() -contains $name) { $existed = $true; $old = $rk.GetValue($name); $kind = "$($rk.GetValueKind($name))" }
        } catch { }
        if ($existed -and $kind -eq 'DWord' -and [int]$old -eq $want) { continue }
        if ($script:Cmd.ShouldProcess("$key\$name", "Set DWORD $want")) {
            try {
                New-ItemProperty -LiteralPath $key -Name $name -PropertyType DWord -Value $want -Force | Out-Null
                Add-Action @{ Type = 'reg-value'; Key = $key; Name = $name; Existed = $existed; Kind = $kind; Old = $old }
            } catch { Add-Failure "Registry $key\$name : $($_.Exception.Message)" }
        }
    }
}

function Restore-WhitelistedFiles {
    # Other debloat tools often rename files the settings window needs (SGTool.exe -> SGTool.exe.bak),
    # which silently breaks features such as "Edit config file directly". Put them back before the
    # firewall layer so they get their block rules in the same run.
    Write-Host "`n[0/7] Settings-window files renamed by other tools" -ForegroundColor Cyan
    $restored = 0
    foreach ($root in Get-SogouExeRoots -InstallRoot $installRoot) {
        foreach ($f in @(Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\.(bak|disabled|old)$' })) {
            $original = $f.Name -replace '\.(bak|disabled|old)$', ''
            if ($script:WhitelistNames -notcontains $original) { continue }
            $target = Join-Path $f.DirectoryName $original
            if (Test-Path -LiteralPath $target) { continue }
            if ($script:Cmd.ShouldProcess($f.FullName, "Rename back to $original")) {
                try {
                    Rename-Item -LiteralPath $f.FullName -NewName $original -ErrorAction Stop
                    Add-Action @{ Type = 'whitelist-restored'; From = $f.FullName; To = $target }
                    $restored++
                } catch { Add-Failure "Restore $($f.FullName): $($_.Exception.Message)" }
            }
        }
    }
    Write-Host "  Restored: $restored"
}

Stop-SogouProcesses
if ($SkipLayer -notcontains 'Binaries') { Restore-WhitelistedFiles }
if ($SkipLayer -notcontains 'Firewall') { Invoke-FirewallLayer }
if ($SkipLayer -notcontains 'Uri') { Invoke-UriLayer }
if ($SkipLayer -notcontains 'Services') { Invoke-ServicesLayer }
if ($SkipLayer -notcontains 'Hosts') { Invoke-HostsLayer }
if ($SkipLayer -notcontains 'Debloat') { Invoke-DebloatLayer }
if ($SkipLayer -notcontains 'Binaries') { Invoke-BinariesLayer }
if ($SkipLayer -notcontains 'Config') { Invoke-ConfigLayer }
Save-Manifest

Write-Host ''
if ($script:IsDryRun) {
    Write-Host 'Dry run finished; nothing was changed.' -ForegroundColor Yellow
} else {
    Write-Host "Done. Actions recorded: $($script:Manifest.Count). Backup: $script:BackupDir" -ForegroundColor Green
    Write-Host 'Sign out or reboot so every app reloads the IME, then run verify-sogou.ps1.'
}
if ($script:Failures.Count -gt 0) {
    Write-Host "`n$($script:Failures.Count) step(s) need attention:" -ForegroundColor Yellow
    $script:Failures | ForEach-Object { Write-Host "  - $_" }
    exit 2
}
exit 0
