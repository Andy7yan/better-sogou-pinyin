#Requires -Version 5.1
<#
.SYNOPSIS
    Menu for better-sogou-pinyin. Start it by double-clicking Start-Here.cmd.
    Admin steps open their own elevated window; English learning and phrase sync run as you.
#>
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$Scripts = Join-Path $Root 'scripts'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

# Files downloaded as a ZIP carry the "from the internet" mark, which makes PowerShell refuse them.
Get-ChildItem -LiteralPath $Root -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue

function Pause-Menu { [void](Read-Host "`n按回车返回菜单 / Press Enter to return to the menu") }

function Confirm-Typed {
    param([string]$Word, [string]$Prompt)
    $answer = Read-Host "$Prompt`n输入 $Word 继续，其他任意键取消 / Type $Word to continue, anything else cancels"
    return ($answer -ceq $Word)
}

function Invoke-Elevated {
    param([string]$ScriptName, [string[]]$Arguments = @())
    $path = Join-Path $Scripts $ScriptName
    $argLine = "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$path`" $($Arguments -join ' ')"
    Write-Host "正在打开管理员窗口，请在弹出的 UAC 对话框点'是'。看完结果后关闭那个窗口即可回到这里。" -ForegroundColor Yellow
    Write-Host "Opening an elevated window; accept the UAC prompt, read the result there, then close it to come back." -ForegroundColor Yellow
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argLine -Wait
    } catch {
        Write-Host "没有获得管理员权限，已取消。/ Elevation was declined; nothing was changed." -ForegroundColor Red
    }
}

function Get-Python {
    if (Get-Command py.exe -ErrorAction SilentlyContinue) { return @('py.exe', '-3') }
    $cmd = Get-Command python.exe -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -notmatch '\\WindowsApps\\') { return @($cmd.Source) }
    Write-Host "这一步需要 Python 3，但没有找到。/ This step needs Python 3, which was not found." -ForegroundColor Yellow
    if (Get-Command winget.exe -ErrorAction SilentlyContinue) {
        if (Confirm-Typed 'YES' '要用 winget 安装 Python 3.13 吗？/ Install Python 3.13 with winget?') {
            & winget.exe install -e --id Python.Python.3.13 --accept-package-agreements --accept-source-agreements
            Write-Host "安装完成后请关闭本窗口，重新双击 Start-Here.cmd。/ Close this window and run Start-Here.cmd again." -ForegroundColor Yellow
        }
    } else {
        Write-Host "请从 https://www.python.org/downloads/ 安装，勾选 'Add python.exe to PATH'。/ Install from python.org and tick 'Add python.exe to PATH'."
    }
    return $null
}

function Invoke-Python {
    param([string[]]$Arguments)
    $py = Get-Python
    if (-not $py) { return 1 }
    $exe = $py[0]
    $pre = @()
    if ($py.Count -gt 1) { $pre = $py[1..($py.Count - 1)] }
    Push-Location $Root
    try { & $exe @pre @Arguments | Out-Host; return $LASTEXITCODE } finally { Pop-Location }
}

function Initialize-LocalFile {
    param([string]$Name, [string]$Template)
    $dir = Join-Path $Root 'local'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $path = Join-Path $dir $Name
    if (-not (Test-Path -LiteralPath $path)) {
        if ($Template -and (Test-Path -LiteralPath (Join-Path $Root $Template))) { Copy-Item -LiteralPath (Join-Path $Root $Template) -Destination $path }
        else { Set-Content -LiteralPath $path -Value '# one entry per line' -Encoding UTF8 }
    }
    $path
}

function Edit-LocalFile {
    param([string]$Path)
    Write-Host "正在用记事本打开 $Path ，改完保存并关闭记事本后回到这里。/ Edit it in Notepad, save, close Notepad, then come back." -ForegroundColor Yellow
    Start-Process -FilePath 'notepad.exe' -ArgumentList "`"$Path`"" -Wait
}

function Ensure-Data {
    $need = @('frequency_dictionary_en_82_765.txt', 'en.dict.yaml') | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root "data\$_")) }
    if ($need) { [void](Invoke-Python @('sogou_native\fetch_data.py')) }
}

function Show-FeedMenu {
    $words = Initialize-LocalFile 'words.txt' $null
    Write-Host @"

  教搜狗英文词 / Teach Sogou English words   (词表 / word list: local\words.txt)
  ---------------------------------------------------------------------------
  1  从你自己的文档生成词表草稿 / Draft the list from your own documents
  2  编辑词表 / Edit the list
  3  先试 3 个词 / Probe first: PyTorch, LaTeX, GitHub
  4  开始或继续喂词 / Feed the list (continues where it stopped)
  5  检查学会了哪些 / Check what Sogou has learned

  词表只放你自己会打、而搜狗给不出或给错大小写的词；不相关的词反而会挤掉常用词。
  Only list words you type that Sogou misses or miscapitalises; unrelated words push common ones down.
"@
    $choice = Read-Host '选择 / Choose'
    $feeder = 'sogou_native\feed_sogou_english.py'
    switch ($choice) {
        '1' {
            $src = Read-Host '你写的英文文档所在文件夹（可拖入窗口）/ Folder with your own English writing (drag it here)'
            $src = $src.Trim('"', ' ')
            if ($src -and (Test-Path -LiteralPath $src)) {
                Ensure-Data
                [void](Invoke-Python @('sogou_native\build_wordlist.py', $src, '--top', '300', '--plurals', '--out', $words))
                Edit-LocalFile $words
            } else { Write-Host '路径不存在 / Path not found' -ForegroundColor Red }
        }
        '2' { Edit-LocalFile $words }
        '5' { [void](Invoke-Python @($feeder, '--file', $words, '--verify-only')) }
        { $_ -in '3', '4' } {
            $sel = if ($choice -eq '3') { @('--probe') } else { @('--file', $words) }
            [void](Invoke-Python (@($feeder) + $sel + @('--dry-run')))
            Write-Host @"

接下来会弹出一个小窗口，并模拟键盘逐个敲词。/ A small window opens and the words are typed into it.
  * 在倒计时内点进窗口，把搜狗切到【中文】模式。/ During the countdown click into it and switch Sogou to CHINESE mode.
  * 期间不要碰键盘鼠标；按 Esc、点别处或关窗口会立刻停止，下次会接着打。
    Hands off; Esc, clicking elsewhere or closing it stops at once, and the next run continues.
  * 结束后窗口自动关闭。/ The window closes by itself at the end.
"@ -ForegroundColor Yellow
            if (Confirm-Typed 'GO' '准备好了吗？/ Ready?') { [void](Invoke-Python (@($feeder) + $sel)) }
        }
        default { }
    }
}

function Invoke-PhraseSync {
    $typos = Initialize-LocalFile 'typos.txt' 'examples\typos.example.txt'
    Write-Host @"

添加自定义短语（你自己的错拼自动纠正）/ Add custom phrases (fixes for YOUR typos)
  先把你常打错的英文词写进 local\typos.txt，格式见文件开头。只写你真的常犯、且不是真实单词的错拼。
  First list the typos you really make in local\typos.txt (format at the top of the file).
"@ -ForegroundColor Yellow
    Edit-LocalFile $typos
    Ensure-Data
    $rc = Invoke-Python @('sogou_native\build_curated_phrases.py', '--self-test')
    if ($rc -ne 0) { Write-Host '有条目没通过检查，见 out\curated_phrases_review.txt / Some entries failed; see out\curated_phrases_review.txt' -ForegroundColor Red; return }
    Write-Host @"

  0. 先关掉所有记事本窗口。/ Close every Notepad window first.
  1. 右键托盘里的搜狗图标 > 属性设置 > 高级 > 自定义短语设置 > "直接编辑配置文件"（不同版本文字略有差异）。
     Right-click the Sogou tray icon > Settings > Advanced > Custom phrases > "Edit config file directly".
  2. 记事本会打开 PhraseEdit.txt。先别关它。/ Notepad opens PhraseEdit.txt. Leave it open.
"@ -ForegroundColor Yellow
    [void](Read-Host '记事本已经打开后按回车 / Press Enter once that Notepad is open')
    [void](Invoke-Python @('sogou_native\sync_phrase_edit.py', '--dry-run'))
    if (Confirm-Typed 'YES' '写入这些短语？/ Write these phrases?') {
        $rc = Invoke-Python @('sogou_native\sync_phrase_edit.py')
        if ($rc -eq 0) {
            Write-Host "`n3. 记事本里会自动出现新加的短语，直接关闭它即可（若提示保存，选【不保存】）。搜狗会自动编译新短语。`n   The new lines appear in Notepad by themselves; just close it (if asked to save, choose Don't Save). Sogou compiles them." -ForegroundColor Green
        }
    }
}

function Show-FuzzyList {
    $list = Join-Path $Root 'fuzzy\pinyin-transpositions.tsv'
    Write-Host @"

拼音顺序颠倒的常见错打 / Pinyin syllables often typed with two letters swapped
  列表按"音节常用程度 x 两键是否左右手交替"排序（左右手交替最容易打反）。
  The list is ranked by how common the syllable is and how likely the two keys are to be swapped.
  在搜狗里添加：右键托盘图标 > 属性设置 > 常用 > 模糊音设置，按"错打 = 正确"逐条添加你想要的几对。
  Add the pairs you want in Sogou: tray icon > Settings > 常用 (General) > 模糊音设置 (Fuzzy pinyin).
  只加你自己真的常犯的；模糊音对所有词生效，加太多会让候选变杂。
  Add only the slips you make; fuzzy pairs apply everywhere, so too many make candidates noisy.
"@ -ForegroundColor Yellow
    Start-Process -FilePath 'notepad.exe' -ArgumentList "`"$list`""
}

while ($true) {
    Clear-Host
    Write-Host @"
==============================================================
  better-sogou-pinyin  -  搜狗输入法：断网、去广告、英文与错拼增强
==============================================================
  1  预览：只看会改什么，不做任何修改 / Preview (dry run, changes nothing)
  2  执行断网与去广告 / Apply network isolation and debloat      [admin]
  3  检查效果 / Verify                                           [admin]
  4  教搜狗英文词 / Teach English words
  5  添加你自己的错拼纠正 / Add fixes for your own typos
  6  全部撤销 / Undo everything (rollback)                       [admin]
  7  拼音打反常见列表（模糊音）/ Common swapped-letter pinyin (fuzzy)
  Q  退出 / Quit

  建议顺序 / Suggested order: 1 -> 2 -> 重启电脑 reboot -> 3 -> 4 / 5 / 7
"@
    $c = Read-Host '选择 / Choose'
    switch ($c.ToUpperInvariant()) {
        '1' { Invoke-Elevated 'harden-and-debloat-sogou.ps1' @('-WhatIf'); Pause-Menu }
        '2' {
            Write-Host "`n会修改防火墙、hosts、搜狗文件与设置；每一处都会先备份，可用菜单 6 撤销。`nThis changes the firewall, hosts file and Sogou files/settings. Everything is backed up and menu 6 undoes it." -ForegroundColor Yellow
            if (Confirm-Typed 'YES' '确定执行？/ Apply now?') { Invoke-Elevated 'harden-and-debloat-sogou.ps1' }
            Write-Host "完成后请重启电脑，再回来选 3 检查。/ Reboot afterwards, then come back and choose 3." -ForegroundColor Green
            Pause-Menu
        }
        '3' { Invoke-Elevated 'verify-sogou.ps1'; Pause-Menu }
        '4' { Show-FeedMenu; Pause-Menu }
        '5' { Invoke-PhraseSync; Pause-Menu }
        '6' {
            if (Confirm-Typed 'UNDO' '撤销本工具做过的所有改动？/ Undo every change this tool made?') { Invoke-Elevated 'rollback-sogou.ps1' }
            Pause-Menu
        }
        '7' { Show-FuzzyList; Pause-Menu }
        'Q' { return }
        default { }
    }
}
