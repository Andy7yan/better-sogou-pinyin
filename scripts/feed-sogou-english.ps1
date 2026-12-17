#Requires -Version 5.1
<#
.SYNOPSIS
    Wrapper for sogou_native\feed_sogou_english.py. Run as the normal desktop user, NOT elevated:
    an elevated process cannot type into a non-elevated Notepad.
.EXAMPLE
    .\scripts\feed-sogou-english.ps1 --probe --dry-run
.EXAMPLE
    .\scripts\feed-sogou-english.ps1 --writing --top 300
#>
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$FeederArgs
)

$ErrorActionPreference = 'Stop'
$toolRoot = Split-Path $PSScriptRoot -Parent
$feeder = Join-Path $toolRoot 'sogou_native\feed_sogou_english.py'

$python = $null
$prefix = @()
if (Get-Command py.exe -ErrorAction SilentlyContinue) { $python = 'py.exe'; $prefix = @('-3') }
elseif (Get-Command python.exe -ErrorAction SilentlyContinue) {
    $candidate = (Get-Command python.exe).Source
    if ($candidate -notmatch '\\WindowsApps\\') { $python = $candidate }
}
if (-not $python) { throw 'Python 3 not found. Install it (winget install Python.Python.3.13) and re-run.' }

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$typing = -not (($FeederArgs -contains '--dry-run') -or ($FeederArgs -contains '--verify-only') -or ($FeederArgs -contains '-h') -or ($FeederArgs -contains '--help'))
if ($isAdmin -and $typing) {
    Write-Warning 'This shell is elevated; keystrokes may not reach a normal Notepad. Use a non-admin PowerShell.'
}

& $python @prefix $feeder @FeederArgs
exit $LASTEXITCODE
