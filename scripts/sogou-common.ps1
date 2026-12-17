# Shared target lists and discovery helpers for the Sogou harden / verify / rollback scripts.
# Dot-source this file; it defines functions and variables only and changes nothing.

$script:HardenTag = 'SOGOU-HARDEN'
$script:HostsBegin = '# BEGIN SOGOU-HARDEN'
$script:HostsEnd = '# END SOGOU-HARDEN'
$script:EveryoneSid = '*S-1-1-0'

# Baseline telemetry / cloud / promotion endpoints, taken from strings in Sogou Pinyin 15.x binaries and configs.
# Machine-specific additions go in config\extra-domains.txt (see prompts\01-audit.md), not here.
# Root domains of general services (qq.com, weixin.qq.com, gtimg.com, tencent.com, sogou.com, www.sogou.com) are deliberately absent.
$script:HostsDomains = @(
    'pinyin.sogou.com', 'api.pinyin.sogou.com', 'bf.pinyin.sogou.com', 'cloud.pinyin.sogou.com',
    'config.pinyin.sogou.com', 'dbg.pinyin.sogou.com', 'dl.pinyin.sogou.com', 'download.pinyin.sogou.com',
    'encrypt.pinyin.sogou.com', 'info.pinyin.sogou.com', 'longca.pinyin.sogou.com', 'luoj.pinyin.sogou.com',
    'pc.profile.pinyin.sogou.com', 'pc.profile2.pinyin.sogou.com', 'picface.pinyin.sogou.com',
    'ping.pinyin.sogou.com', 'pst.ping.pinyin.sogou.com', 'profile.pinyin.sogou.com', 'psg.pinyin.sogou.com',
    'qqcenter.pinyin.sogou.com', 'st.pinyin.sogou.com', 'xoprofile.pinyin.sogou.com',
    'ime.sogou.com', 'cdn1.ime.sogou.com', 'cdn2.ime.sogou.com', 'pro.cdn.ime.sogou.com',
    'get.sogou.com', 'ie.sogou.com', 'torrent.ie.sogou.com', 'p3p.sogou.com', 'p3pping.sogou.com',
    'ping.acc.sogou.com', 'account.sogou.com', '2faccount.sogou.com', 'pc-pet.sogou.com',
    'shurufa.sogou.com', 'sugg.sogou.com', 'tb.sogou.com', 'jjob.sogou.com', 'mbox.sogou.com',
    'api.zhiyin.sogou.com', 'golang.speech.sogou.com', 'z4golang.speech.sogou.com', 'store.speech.sogou.com',
    'input.shouji.sogou.com', 'h5api.shouji.sogou.com', 'master-proxy.shouji.sogou.com',
    'img.sogoucdn.com', 'sogoupinyin.com', 'www.sogoupinyin.com', 'sogou-client-cdn.vconew.com',
    'sginput.qq.com', 'pinyin.sginput.qq.com', 'sec.sginput.qq.com', 'h5api.sginput.qq.com',
    'pcskin.sginput.qq.com', 'aiwriter-membership.sginput.qq.com',
    'ime.gtimg.com', 'ime-sec.gtimg.com',
    'rdelivery.qq.com', 't.rdelivery.qq.com', 'oth.eve.mdt.qq.com', 'snowflake.qq.com', 'beacon.qq.com',
    'sdkreport.e.qq.com', 'ttc.gdt.qq.com', 'report.gamecenter.qq.com', 'trpc.gamecenter.qq.com',
    'infoc-sogou-compress-srv.jinshan3.cn', 'infoc-sogou-disk-genius-srv.jinshan3.cn',
    'infoc-sogou-kantu-srv.knfastpic.com', 'infoc-sogou-wallpaper-srv.yuanqidesk.com',
    'pkg-compress-cdn.sogou-compress.com', 'pkg-public-cdn.sogou-compress.com', 'pkg-public-srv.sogou-compress.com',
    'te-compress-srv.sogou-compress.com',
    'pkg-disk-genius-cdn.sogou-diskmgr.com', 'pkg-public-cdn.sogou-diskmgr.com', 'pkg-public-srv.sogou-diskmgr.com',
    'te-disk-genius-srv.sogou-diskmgr.com',
    'pkg-kantu-cdn.sogou-kantu.com', 'sogou-kantu-public-pkg-cdn.sogou-kantu.com',
    'sogou-kantu-public-pkg-srv.sogou-kantu.com', 'te-kantu-srv.sogou-kantu.com',
    'pkg-wallpaper-cdn.sogou-wallpaper.com', 'sogou-wallpaper-public-pkg-cdn.sogou-wallpaper.com',
    'sogou-wallpaper-public-pkg-srv.sogou-wallpaper.com', 'te-wallpaper-srv.sogou-wallpaper.com'
)

$script:ForbiddenHostsRoots = @('qq.com', 'www.qq.com', 'weixin.qq.com', 'wx.qq.com', 'gtimg.com', 'tencent.com', 'sogou.com', 'www.sogou.com')
$script:ConfigDir = Join-Path (Split-Path $PSScriptRoot -Parent) 'config'

function Read-ConfigList {
    param([string]$Name)
    $p = Join-Path $script:ConfigDir $Name
    if (-not (Test-Path -LiteralPath $p)) { return @() }
    @(Get-Content -LiteralPath $p -Encoding UTF8 | ForEach-Object { ($_ -split '#', 2)[0].Trim() } | Where-Object { $_ })
}

foreach ($d in Read-ConfigList 'extra-domains.txt') {
    $d = $d.ToLowerInvariant()
    if ($d -notmatch '^[a-z0-9]([a-z0-9\-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9\-]*[a-z0-9])?)+$') { Write-Warning "config\extra-domains.txt: ignored invalid entry '$d'"; continue }
    if ($script:ForbiddenHostsRoots -contains $d) { Write-Warning "config\extra-domains.txt: refused protected root domain '$d'"; continue }
    if ($script:HostsDomains -notcontains $d) { $script:HostsDomains += $d }
}

# Settings UI must keep working: never delete, rename, zero or exec-deny these.
$script:WhitelistNames = @(
    'SogouImeBroker.exe', 'SGTool.exe', 'SGMyInput.exe', 'SGWebRender.exe', 'SGSmartAssistant.exe',
    'sgtool.dll', 'beacon_sdk.dll', 'qimei.dll', 'SGMiniBrowserHelperHost.dll', 'Resource.dll',
    'UIPlugin.dll', 'ImeFunc.dll', 'UserExportDll.dll', 'sgutil.dll'
) + @(Read-ConfigList 'extra-whitelist.txt')

$script:DisableDllNames = @(
    'shiply.dll', 'sogou_torrent.dll', 'SGCurlHelper.dll', 'SGDeviceModule.dll',
    'SearchCand64.dll', 'SearchCand.dll', 'SGSpeechManage.dll'
)

$script:DenyExecNames = @(
    'PinyinUp.exe', 'SGDownload.exe', 'SogouComMgr.exe', 'userNetSchedule.exe', 'SGBizLauncher.exe',
    'SGWangzai.exe', 'SogouCloud.exe', 'crashrpt.exe', 'sgfeedbackhelper.exe', 'SGIGuideHelper.exe',
    'SGPicFaceTool.exe', 'systembeautify.exe', 'kmenureg.exe', 'ksdkhelper.exe'
)

$script:ProgramDataLockNames = @(
    'shell_ext', 'ShiplyUpdate', 'SGBizConfig', 'StatusTipData', 'UrlGuideIcon', 'SGSysToast',
    'imepop', 'wangzairootdir', 'wrizardrootdir', 'cache'
)
$script:InstallComponentLockNames = @('isgpet', 'systembeautify', 'PicFace')
$script:ProfileLockNames = @(
    'Popup', 'SkinPreview', 'ThirdPassportIcon', 'SGKaomoji',
    'BrandScdConfig.ini', 'PCStatistics.ini', 'UsageStatistics.ini'
)
$script:AdScelNames = @('60393.scel', '49111.scel')

$script:EnvIniSettings = [ordered]@{
    'AutoUpdate'            = '0'
    'EnableCloudRequest'    = '0'
    'UseSkinManager'        = '0'
    'BrandDictShow'         = '0'
    'BrandDictUse'          = '0'
    'ShowRecomandTipIcon'   = '0'
    'OpenAppCenterByAddBtn' = '0'
    'CustomSearchEngine'    = '0'
    'ShowSearchCand'        = '0'
}
$script:ProxyIniSettings = [ordered]@{
    'UseIE'   = '0'
    'UseHttp' = '1'
    'Server'  = '127.0.0.1'
    'Port'    = '1'
}
$script:RegistrySettings = [ordered]@{
    'SendUserExperience' = 0
    'UpUseBT'            = 0
    'BTState'            = 0
}

function Get-PropText {
    param($Object, [string]$Name)
    if ($null -eq $Object) { return '' }
    $p = $Object.PSObject.Properties[$Name]
    if ($p -and $null -ne $p.Value) { return "$($p.Value)" }
    return ''
}

function Get-TaskActionText {
    param($Task)
    $parts = foreach ($a in @($Task.Actions)) {
        '{0} {1} {2}' -f (Get-PropText $a 'Execute'), (Get-PropText $a 'Arguments'), (Get-PropText $a 'ClassId')
    }
    ($parts -join ';')
}

function Test-SogouTask {
    param($Task)
    (Get-PropText $Task 'TaskName') -match 'sogou' -or (Get-PropText $Task 'TaskPath') -match 'sogou' -or (Get-TaskActionText $Task) -match 'sogou'
}

function Get-InteractiveUserName {
    try {
        $owners = Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" -ErrorAction Stop |
            ForEach-Object { Invoke-CimMethod -InputObject $_ -MethodName GetOwner -ErrorAction SilentlyContinue } |
            Where-Object { $_.User } | Select-Object -ExpandProperty User -Unique
        if ($owners) { return @($owners)[0] }
    } catch { }
    return $env:USERNAME
}

function Get-InteractiveUserSid {
    try {
        $sids = Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" -ErrorAction Stop |
            ForEach-Object { Invoke-CimMethod -InputObject $_ -MethodName GetOwnerSid -ErrorAction SilentlyContinue } |
            Where-Object { $_.Sid } | Select-Object -ExpandProperty Sid -Unique
        if ($sids) { return @($sids)[0] }
    } catch { }
    return $null
}

function Resolve-SogouTargetUser {
    param([string]$UserName)
    $profileRoot = $null
    $sid = $null
    $plist = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    if (-not $UserName) {
        $sid = Get-InteractiveUserSid
        $UserName = Get-InteractiveUserName
        if ($sid) {
            $img = Get-PropText (Get-ItemProperty (Join-Path $plist $sid) -ErrorAction SilentlyContinue) 'ProfileImagePath'
            if ($img) { $profileRoot = [Environment]::ExpandEnvironmentVariables($img) } else { $sid = $null }
        }
    }
    if (-not $profileRoot) { foreach ($k in Get-ChildItem $plist -ErrorAction SilentlyContinue) {
        $img = Get-PropText (Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue) 'ProfileImagePath'
        if ($img -and ((Split-Path $img -Leaf) -ieq $UserName)) {
            $profileRoot = [Environment]::ExpandEnvironmentVariables($img)
            $sid = $k.PSChildName
            break
        }
    } }
    if (-not $profileRoot) { $profileRoot = $env:USERPROFILE }
    $hkuRoot = $null
    if ($sid -and (Test-Path "Registry::HKEY_USERS\$sid")) { $hkuRoot = "Registry::HKEY_USERS\$sid" }
    elseif ($UserName -ieq $env:USERNAME) { $hkuRoot = 'Registry::HKEY_CURRENT_USER' }
    [pscustomobject]@{
        UserName    = $UserName
        Sid         = $sid
        ProfileRoot = $profileRoot
        HkuRoot     = $hkuRoot
        LocalLow    = Join-Path $profileRoot 'AppData\LocalLow'
    }
}

function Get-SogouInstallRoot {
    foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\SogouInput', 'HKLM:\SOFTWARE\SogouInput') {
        try {
            $v = (Get-ItemProperty $k -ErrorAction Stop).'(default)'
            if ($v -and (Test-Path $v)) { return (Resolve-Path $v).Path.TrimEnd('\') }
        } catch { }
    }
    $fallback = Join-Path ${env:ProgramFiles(x86)} 'SogouInput'
    if (Test-Path $fallback) { return $fallback }
    return $null
}

function Get-SogouVersionDirs {
    param([string]$InstallRoot)
    if (-not $InstallRoot) { return @() }
    @(Get-ChildItem $InstallRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^\d+(\.\d+){3}$' } | Select-Object -ExpandProperty FullName)
}

function Get-SogouProfileDirs {
    param([string]$LocalLow)
    $dirs = @()
    $main = Join-Path $LocalLow 'SogouPY'
    if (Test-Path $main) { $dirs += $main }
    $users = Join-Path $LocalLow 'SogouPY.users'
    if (Test-Path $users) {
        $dirs += @(Get-ChildItem $users -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
    }
    $dirs
}

function Get-SogouProgramDataRoot {
    $p = Join-Path $env:ProgramData 'SogouInput'
    if (Test-Path $p) { return $p }
    return $null
}

function Get-SogouExeRoots {
    param([string]$InstallRoot)
    $roots = @()
    if ($InstallRoot) { $roots += $InstallRoot }
    foreach ($p in (Join-Path $env:SystemRoot 'SysWOW64\IME\SogouPY'), (Join-Path $env:SystemRoot 'System32\IME\SogouPY')) {
        if (Test-Path $p) { $roots += $p }
    }
    $pd = Get-SogouProgramDataRoot
    if ($pd) { $roots += $pd }
    $roots
}

function Get-SogouWhitelistDirs {
    param([string]$InstallRoot, [string[]]$ProfileDirs)
    $d = @()
    $pd = Get-SogouProgramDataRoot
    if ($pd) {
        $d += (Join-Path $pd 'SGCefCache'), (Join-Path $pd 'Components'), (Join-Path $pd 'SGMBrowser')
    }
    if ($InstallRoot) { $d += (Join-Path $InstallRoot 'Components\SGRender') }
    foreach ($p in $ProfileDirs) { $d += (Join-Path $p 'Components'), (Join-Path $p 'RichInput') }
    $d
}

function Test-SogouWhitelisted {
    param([string]$Path, [string[]]$WhitelistDirs)
    $leaf = Split-Path $Path -Leaf
    foreach ($n in $script:WhitelistNames) { if ($leaf -ieq $n) { return $true } }
    $full = $Path.TrimEnd('\')
    foreach ($w in $WhitelistDirs) {
        $wt = $w.TrimEnd('\')
        if ($full -ieq $wt) { return $true }
        if ($full.StartsWith($wt + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
        if ($wt.StartsWith($full + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Get-SogouLockTargets {
    param([string]$InstallRoot, [string[]]$ProfileDirs)
    $t = @()
    $pd = Get-SogouProgramDataRoot
    if ($pd) { foreach ($n in $script:ProgramDataLockNames) { $t += (Join-Path $pd $n) } }
    if ($InstallRoot) { foreach ($n in $script:InstallComponentLockNames) { $t += (Join-Path $InstallRoot "Components\$n") } }
    foreach ($p in $ProfileDirs) { foreach ($n in $script:ProfileLockNames) { $t += (Join-Path $p $n) } }
    $t
}

# Access-mask bits for Test-EveryoneDeny. Compare bits, not names: 0x20 is both ExecuteFile and Traverse,
# and .NET may print either name for the same ACE.
$script:MaskExecute = 0x20
$script:MaskWriteOrDelete = 0x2 -bor 0x10000
$script:MaskAny = 0x1 -bor 0x2 -bor 0x20 -bor 0x10000

function Test-EveryoneDeny {
    param([string]$Path, [int]$Mask)
    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        foreach ($ace in $acl.Access) {
            if ("$($ace.AccessControlType)" -ne 'Deny') { continue }
            $sid = $null
            try { $sid = $ace.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value } catch { }
            if ($sid -eq 'S-1-1-0' -and (([int]$ace.FileSystemRights -band $Mask) -ne 0)) { return $true }
        }
    } catch { }
    return $false
}

function Read-SogouIni {
    param([string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $enc = 'utf16le'
        $text = [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    } elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $enc = 'utf8bom'
        $text = [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    } else {
        $enc = 'utf8'
        $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    }
    [pscustomobject]@{ Encoding = $enc; Text = $text }
}

function Write-SogouIni {
    param([string]$Path, [string]$Text, [string]$Encoding)
    $Text = ($Text -replace "`r?`n", "`r`n")
    switch ($Encoding) {
        'utf16le' { $body = [System.Text.Encoding]::Unicode.GetBytes($Text); $bom = [byte[]](0xFF, 0xFE) }
        'utf8bom' { $body = [System.Text.Encoding]::UTF8.GetBytes($Text); $bom = [byte[]](0xEF, 0xBB, 0xBF) }
        default { $body = [System.Text.Encoding]::UTF8.GetBytes($Text); $bom = [byte[]]@() }
    }
    $all = New-Object byte[] ($bom.Length + $body.Length)
    [Array]::Copy($bom, 0, $all, 0, $bom.Length)
    [Array]::Copy($body, 0, $all, $bom.Length, $body.Length)
    [System.IO.File]::WriteAllBytes($Path, $all)
}

function Get-IniValue {
    param([string]$Text, [string]$Section, [string]$Key)
    $inSection = $false
    foreach ($line in ($Text -split "`r?`n")) {
        $t = $line.Trim()
        if ($t -match '^\[(.+)\]$') { $inSection = ($Matches[1] -ieq $Section); continue }
        if ($inSection -and $t -match '^([^=]+)=(.*)$' -and $Matches[1].Trim() -ieq $Key) { return $Matches[2].Trim() }
    }
    return $null
}

function Set-IniValues {
    param([string]$Text, [string]$Section, [System.Collections.IDictionary]$Values)
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($l in ($Text -split "`r?`n")) { $lines.Add($l) }
    while ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '') { $lines.RemoveAt($lines.Count - 1) }
    $secStart = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -ieq "[$Section]") { $secStart = $i; break }
    }
    if ($secStart -lt 0) {
        if ($lines.Count -gt 0) { $lines.Add('') }
        $lines.Add("[$Section]")
        $secStart = $lines.Count - 1
    }
    $secEnd = $lines.Count
    for ($i = $secStart + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -match '^\[.+\]$') { $secEnd = $i; break }
    }
    foreach ($key in $Values.Keys) {
        $found = $false
        for ($i = $secStart + 1; $i -lt $secEnd; $i++) {
            if ($lines[$i] -match '^\s*([^=]+?)\s*=' -and $Matches[1] -ieq $key) {
                $lines[$i] = "$key=$($Values[$key])"
                $found = $true
            }
        }
        if (-not $found) {
            $insertAt = $secEnd
            while ($insertAt -gt $secStart + 1 -and $lines[$insertAt - 1].Trim() -eq '') { $insertAt-- }
            $lines.Insert($insertAt, "$key=$($Values[$key])")
            $secEnd++
        }
    }
    ($lines -join "`r`n") + "`r`n"
}

function Get-SogouFirewallIndex {
    # One pass over all rules and all application filters; per-rule association queries take minutes.
    # An application filter shares its InstanceID with the rule it belongs to.
    $rules = @(Get-NetFirewallRule -ErrorAction SilentlyContinue)
    $app = @{}
    foreach ($f in @(Get-NetFirewallApplicationFilter -All -ErrorAction SilentlyContinue)) {
        if ($f.InstanceID) { $app[$f.InstanceID] = "$($f.Program)" }
    }
    [pscustomobject]@{ Rules = $rules; App = $app }
}

function Get-LocalProxyInfo {
    param($User)
    $info = [ordered]@{ SystemProxy = $null; ProxyProcesses = @() }
    if ($User -and $User.HkuRoot) {
        $k = "$($User.HkuRoot)\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
        try {
            $ie = Get-ItemProperty -LiteralPath $k -ErrorAction Stop
            if ((Get-PropText $ie 'ProxyEnable') -eq '1') { $info.SystemProxy = Get-PropText $ie 'ProxyServer' }
            elseif (Get-PropText $ie 'AutoConfigURL') { $info.SystemProxy = 'PAC ' + (Get-PropText $ie 'AutoConfigURL') }
        } catch { }
    }
    $pattern = '^(clash|mihomo|verge|v2ray|xray|sing-box|nekoray|nekobox|hiddify|shadowsocks|ssr|trojan|qv2ray|surge|stash)'
    $info.ProxyProcesses = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $pattern } |
            Select-Object -ExpandProperty ProcessName -Unique)
    [pscustomobject]$info
}

function Enable-TokenPrivilege {
    param([string]$Name)
    if (-not ('SogouDetox.TokenPriv' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace SogouDetox {
    public static class TokenPriv {
        [StructLayout(LayoutKind.Sequential, Pack = 1)]
        struct TokPriv1Luid { public int Count; public long Luid; public int Attr; }
        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool OpenProcessToken(IntPtr process, int access, out IntPtr token);
        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool LookupPrivilegeValue(string host, string name, ref long luid);
        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool AdjustTokenPrivileges(IntPtr token, bool disableAll, ref TokPriv1Luid newState, int len, IntPtr prev, IntPtr relen);
        [DllImport("kernel32.dll")]
        static extern IntPtr GetCurrentProcess();
        public static bool Enable(string privilege) {
            IntPtr token;
            if (!OpenProcessToken(GetCurrentProcess(), 0x28, out token)) return false;
            TokPriv1Luid tp;
            tp.Count = 1; tp.Luid = 0; tp.Attr = 2;
            if (!LookupPrivilegeValue(null, privilege, ref tp.Luid)) return false;
            if (!AdjustTokenPrivileges(token, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero)) return false;
            return Marshal.GetLastWin32Error() == 0;
        }
    }
}
'@
    }
    [SogouDetox.TokenPriv]::Enable($Name)
}

function Grant-AdminsRegistryKey {
    param([Microsoft.Win32.RegistryKey]$Base, [string]$SubPath)
    $admins = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')
    $k = $Base.OpenSubKey($SubPath, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::TakeOwnership)
    if (-not $k) { return }
    $owner = New-Object System.Security.AccessControl.RegistrySecurity
    $owner.SetOwner($admins)
    $k.SetAccessControl($owner)
    $k.Close()
    $k = $Base.OpenSubKey($SubPath, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::ChangePermissions -bor [System.Security.AccessControl.RegistryRights]::ReadPermissions)
    $acl = $k.GetAccessControl()
    foreach ($rule in @($acl.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]))) {
        if ($rule.AccessControlType -eq 'Deny') { [void]$acl.RemoveAccessRuleSpecific($rule) }
    }
    $acl.AddAccessRule((New-Object System.Security.AccessControl.RegistryAccessRule($admins, 'FullControl', 'ContainerInherit', 'None', 'Allow')))
    $k.SetAccessControl($acl)
    $k.Close()
    $k = $Base.OpenSubKey($SubPath, $false)
    $children = @()
    if ($k) { $children = @($k.GetSubKeyNames()); $k.Close() }
    foreach ($c in $children) { Grant-AdminsRegistryKey -Base $Base -SubPath "$SubPath\$c" }
}

function Remove-ProtectedRegistryKey {
    # For keys whose ACL denies Administrators: take ownership, drop deny entries, grant Administrators, delete.
    param([string]$NativeName)
    foreach ($p in 'SeTakeOwnershipPrivilege', 'SeRestorePrivilege', 'SeBackupPrivilege') { [void](Enable-TokenPrivilege $p) }
    $parts = $NativeName -split '\\', 2
    $base = switch ($parts[0]) {
        'HKEY_LOCAL_MACHINE' { [Microsoft.Win32.Registry]::LocalMachine }
        'HKEY_USERS' { [Microsoft.Win32.Registry]::Users }
        'HKEY_CURRENT_USER' { [Microsoft.Win32.Registry]::CurrentUser }
        default { throw "Unsupported hive in $NativeName" }
    }
    Grant-AdminsRegistryKey -Base $base -SubPath $parts[1]
    $base.DeleteSubKeyTree($parts[1], $false)
}
