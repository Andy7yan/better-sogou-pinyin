#Requires -Version 5.1
<#
.SYNOPSIS
    Undoes harden-and-debloat-sogou.ps1 using the manifest.json files it wrote.
.DESCRIPTION
    By default every run under <repository root>\backups is reverted, newest first, each in reverse action order.
    Pass -BackupDir to revert a single run. Run from an elevated PowerShell. Supports -WhatIf.
    Backups are kept after rollback; delete them yourself once satisfied.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [string]$BackupDir,
    [string]$BackupRoot
)

Set-StrictMode -Version 1.0
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'sogou-common.ps1')

$script:Cmd = $PSCmdlet
$script:IsDryRun = [bool]$WhatIfPreference
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $script:IsDryRun) { throw 'Run from an elevated (Administrator) PowerShell, or add -WhatIf.' }

if (-not $BackupRoot) { $BackupRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'backups' }
if ($BackupDir) { $runs = @(Get-Item -LiteralPath $BackupDir) }
else { $runs = @(Get-ChildItem -LiteralPath $BackupRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending) }
$runs = @($runs | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'manifest.json') })
if ($runs.Count -eq 0) { Write-Host "No manifest.json found under $BackupRoot"; exit 0 }

$script:Failures = New-Object System.Collections.Generic.List[string]
function Add-Failure { param([string]$m) $script:Failures.Add($m); Write-Warning $m }

function Remove-EveryoneDeny {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $out = & icacls.exe $Path /remove:d $script:EveryoneSid 2>&1
    if ($LASTEXITCODE -ne 0) { throw "icacls /remove:d failed on $Path : $out" }
}

function Restore-FromBackup {
    param([string]$Backup, [string]$Path)
    if (-not (Test-Path -LiteralPath $Backup)) { throw "Backup missing: $Backup" }
    $parent = Split-Path $Path -Parent
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    if (Test-Path -LiteralPath $Backup -PathType Container) {
        if (-not (Test-Path -LiteralPath $Path -PathType Container)) { New-Item -ItemType Directory -Path $Path -Force | Out-Null }
        Copy-Item -Path (Join-Path ([Management.Automation.WildcardPattern]::Escape($Backup)) '*') -Destination $Path -Recurse -Force
    } else {
        Copy-Item -LiteralPath $Backup -Destination $Path -Force
    }
}

function Undo-Action {
    param($a)
    switch ($a.Type) {
        'fw-group-created' {
            if ($script:Cmd.ShouldProcess("firewall group $($a.Group)", 'Remove block rules')) {
                Remove-NetFirewallRule -Group $a.Group -ErrorAction SilentlyContinue
            }
        }
        'fw-rule-deleted' {
            if (Get-NetFirewallRule -Name $a.Name -ErrorAction SilentlyContinue) { return }
            if ($script:Cmd.ShouldProcess("$($a.DisplayName) [$($a.Direction)]", 'Recreate Allow rule')) {
                $p = @{ Name = $a.Name; DisplayName = $a.DisplayName; Direction = $a.Direction; Action = $a.Action; Enabled = $a.Enabled }
                if ($a.Profile) { $p.Profile = $a.Profile }
                if ($a.Program) { $p.Program = $a.Program }
                if ($a.Description) { $p.Description = $a.Description }
                if ($a.Group) { $p.Group = $a.Group }
                if ($a.Protocol -and $a.Protocol -ne 'Any') {
                    $p.Protocol = $a.Protocol
                    $lp = @($a.LocalPort | Where-Object { $_ -and $_ -ne 'Any' })
                    $rp = @($a.RemotePort | Where-Object { $_ -and $_ -ne 'Any' })
                    if ($lp.Count) { $p.LocalPort = $lp }
                    if ($rp.Count) { $p.RemotePort = $rp }
                }
                New-NetFirewallRule @p | Out-Null
            }
        }
        'uri-deleted' {
            if ($script:Cmd.ShouldProcess($a.Key, 'Re-import URL protocol key')) {
                $out = & reg.exe import $a.RegFile 2>&1
                if ($LASTEXITCODE -ne 0) { throw "reg import $($a.RegFile): $out" }
            }
        }
        'service' {
            $mode = switch ($a.StartMode) { 'Auto' { 'Automatic' } 'Manual' { 'Manual' } 'Disabled' { 'Disabled' } default { 'Manual' } }
            if ($script:Cmd.ShouldProcess($a.Name, "Set startup $mode")) {
                Set-Service -Name $a.Name -StartupType $mode
                if ($a.State -eq 'Running') { Start-Service -Name $a.Name -ErrorAction SilentlyContinue }
            }
        }
        'task' {
            if ($script:Cmd.ShouldProcess("$($a.TaskPath)$($a.TaskName)", 'Enable scheduled task')) {
                Enable-ScheduledTask -TaskPath $a.TaskPath -TaskName $a.TaskName | Out-Null
            }
        }
        'hosts' {
            if ($script:Cmd.ShouldProcess($a.Path, 'Remove SOGOU-HARDEN block')) {
                $text = [IO.File]::ReadAllText($a.Path)
                $pattern = '(?ms)(\r?\n)*^' + [regex]::Escape($script:HostsBegin) + '.*?^' + [regex]::Escape($script:HostsEnd) + '[^\r\n]*(\r?\n)?'
                $new = [regex]::Replace($text, $pattern, "`r`n").TrimEnd("`r", "`n") + "`r`n"
                [IO.File]::WriteAllText($a.Path, $new, (New-Object System.Text.UTF8Encoding($false)))
                $null = & ipconfig.exe /flushdns 2>&1
            }
        }
        'lock-zero' {
            if ($script:Cmd.ShouldProcess($a.Path, "Remove lock and restore original $($a.Kind)")) {
                if (Test-Path -LiteralPath $a.Path) {
                    Remove-EveryoneDeny $a.Path
                    $i = Get-Item -LiteralPath $a.Path -Force
                    if (-not $i.PSIsContainer) {
                        $i.Attributes = $i.Attributes -band (-bnot [IO.FileAttributes]::ReadOnly)
                        if ($a.Kind -eq 'dir') { Remove-Item -LiteralPath $a.Path -Force }
                    }
                }
                Restore-FromBackup -Backup $a.Backup -Path $a.Path
            }
        }
        'removed' {
            if ($script:Cmd.ShouldProcess($a.Path, 'Restore removed file')) { Restore-FromBackup -Backup $a.Backup -Path $a.Path }
        }
        'whitelist-restored' {
            if ((Test-Path -LiteralPath $a.To) -and -not (Test-Path -LiteralPath $a.From)) {
                if ($script:Cmd.ShouldProcess($a.To, 'Rename back to its previous name')) { Rename-Item -LiteralPath $a.To -NewName (Split-Path $a.From -Leaf) }
            }
        }
        'dll-renamed' {
            if ((Test-Path -LiteralPath $a.To) -and -not (Test-Path -LiteralPath $a.From)) {
                if ($script:Cmd.ShouldProcess($a.To, 'Rename back')) { Rename-Item -LiteralPath $a.To -NewName (Split-Path $a.From -Leaf) }
            }
        }
        'exe-denied' {
            if ($script:Cmd.ShouldProcess($a.Path, 'Remove Everyone execute deny')) { Remove-EveryoneDeny $a.Path }
        }
        'file-edited' {
            if ($script:Cmd.ShouldProcess($a.Path, 'Restore original file')) { Restore-FromBackup -Backup $a.Backup -Path $a.Path }
        }
        'reg-value' {
            if ($script:Cmd.ShouldProcess("$($a.Key)\$($a.Name)", 'Restore registry value')) {
                if ($a.Existed) {
                    $kind = if ($a.Kind) { $a.Kind } else { 'DWord' }
                    New-ItemProperty -LiteralPath $a.Key -Name $a.Name -PropertyType $kind -Value $a.Old -Force | Out-Null
                } else {
                    Remove-ItemProperty -LiteralPath $a.Key -Name $a.Name -ErrorAction SilentlyContinue
                }
            }
        }
        'reg-key-created' {
            if ($script:Cmd.ShouldProcess($a.Key, 'Remove created key')) { Remove-Item -LiteralPath $a.Key -Recurse -Force -ErrorAction SilentlyContinue }
        }
        default { Add-Failure "Unknown action type $($a.Type)" }
    }
}

foreach ($run in $runs) {
    $m = Get-Content -LiteralPath (Join-Path $run.FullName 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $actions = @($m.Actions)
    Write-Host "`nReverting run $($run.Name): $($actions.Count) action(s)" -ForegroundColor Cyan
    for ($i = $actions.Count - 1; $i -ge 0; $i--) {
        try { Undo-Action $actions[$i] } catch { Add-Failure "$($actions[$i] | ConvertTo-Json -Compress -Depth 3): $($_.Exception.Message)" }
    }
    if (-not $script:IsDryRun) {
        Rename-Item -LiteralPath (Join-Path $run.FullName 'manifest.json') -NewName 'manifest.rolledback.json'
    }
}

Write-Host ''
if ($script:IsDryRun) { Write-Host 'Dry run finished; nothing was changed.' -ForegroundColor Yellow }
else { Write-Host 'Rollback finished. Sign out or reboot so Sogou reloads its files.' -ForegroundColor Green }
if ($script:Failures.Count) {
    Write-Host "$($script:Failures.Count) step(s) need attention:" -ForegroundColor Yellow
    $script:Failures | ForEach-Object { Write-Host "  - $_" }
    exit 2
}
exit 0
