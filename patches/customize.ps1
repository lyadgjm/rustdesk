<#
.SYNOPSIS
  定制补丁骨架（在 rustdesk 仓库根执行）。

.DESCRIPTION
  1) 品牌/默认服务器：以文本替换方式施加，全部带存在性判断，版本漂移时只会告警不会中断构建；
  2) 图标：把 res-custom/ 下的同名文件覆盖到 res/ 对应位置；
  3) custom.txt：从环境变量 CUSTOM_TXT（GitHub Secrets）写入仓库根，构建后拷到产物目录；
  4) -StageOnly：只做“产物目录”的收尾（custom.txt + res-custom/stage/*）。

.EXAMPLE
  ./patches/customize.ps1 -ResCustomDir ./res-custom
  ./patches/customize.ps1 -ResCustomDir ./res-custom -StageOnly
#>
param(
    [string]$ResCustomDir = './res-custom',
    [switch]$StageOnly,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Get-Location).Path
$buildOut = Join-Path $repoRoot 'flutter/build/windows/x64/runner/Release'

function Notice([string]$m) { Write-Host "[custom] $m" }
function Warn([string]$m) { Write-Host "[custom][WARN] $m" }

function Set-InFileText {
    param([string]$Path, [string]$Pattern, [string]$Replacement)
    if (-not (Test-Path $Path)) { Warn "跳过（文件不存在）: $Path"; return }
    $text = Get-Content -Raw -Path $Path
    if ($text -notmatch $Pattern) { Warn "跳过（未匹配）: $Path <- $Pattern"; return }
    if ($DryRun) { Notice "DRY  $Path : $Pattern -> $Replacement"; return }
    $new = [regex]::Replace($text, $Pattern, $Replacement)
    Set-Content -Path $Path -Value $new -NoNewline
    Notice "已替换 $Path : $Pattern -> $Replacement"
}

function Copy-Icons {
    param([string]$From)
    if (-not (Test-Path $From)) { Warn "图标目录不存在: $From"; return }
    Get-ChildItem -Path $From -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring((Resolve-Path $From).Path.Length).TrimStart('\', '/')
        if ($rel -like 'stage\*' -or $rel -like 'stage/*') { return }
        $dst = Join-Path $repoRoot (Join-Path 'res' $rel)
        if (-not (Test-Path $dst)) { Warn "res 下没有同名文件，跳过: res/$rel"; return }
        if ($DryRun) { Notice "DRY  copy $($_.FullName) -> $dst"; return }
        Copy-Item -Path $_.FullName -Destination $dst -Force
        Notice "图标已替换: res/$rel"
    }
}

function Write-CustomTxt {
    param([string]$TargetDir)
    $content = $env:CUSTOM_TXT
    if (-not $content) {
        Warn '未提供 CUSTOM_TXT（GitHub Secrets），跳过 custom.txt'
        return
    }
    if (-not (Test-Path $TargetDir)) { Warn "目标目录不存在: $TargetDir"; return }
    $dst = Join-Path $TargetDir 'custom.txt'
    if ($DryRun) { Notice "DRY  写 custom.txt -> $dst"; return }
    Set-Content -Path $dst -Value $content -NoNewline -Encoding ascii
    Notice "custom.txt 已写入 $dst"
}

if ($StageOnly) {
    if (-not (Test-Path $buildOut)) { throw "产物目录不存在: $buildOut" }
    Write-CustomTxt -TargetDir $buildOut
    $stageDir = Join-Path $ResCustomDir 'stage'
    if (Test-Path $stageDir) {
        Copy-Item -Path (Join-Path $stageDir '*') -Destination $buildOut -Recurse -Force
        Notice "已拷贝 stage/* -> $buildOut"
    }
    Notice '收尾完成'
    return
}

# ---------- 1. 图标 ----------
Copy-Icons -From $ResCustomDir

# ---------- 2. 品牌与默认服务器 ----------
# 说明：以下条目是骨架，先用 -DryRun 看命中情况，再按需放开。
# 上游文件名可能随版本变化，所以每条都做了存在性判断。
#
# 例：应用名（先 grep 确认实际位置，再填 Pattern/Replacement）
# grep -rn 'RustDesk' libs/hbb_common/src/config.rs | head
# Set-InFileText -Path 'libs/hbb_common/src/config.rs' -Pattern '"RustDesk"' -Replacement '"TiangonixRemoteManagerV2"'
#
# 例：默认 ID/中继服务器
# Set-InFileText -Path 'libs/hbb_common/src/config.rs' -Pattern 'rs-ny\.rustdesk\.com' -Replacement 'rd.tgoim.com'
#
# 例：关闭自动更新（避免被官方版本覆盖，定制丢失）
# Set-InFileText -Path 'libs/hbb_common/src/config.rs' -Pattern 'pub const ALLOW_AUTO_UPDATE: bool = true' -Replacement 'pub const ALLOW_AUTO_UPDATE: bool = false'

# ---------- 3. custom.txt（构建前放仓库根，便于打包进产物） ----------
Write-CustomTxt -TargetDir $repoRoot

# ---------- 4. TODO：隧道自动化（P1） ----------
# 目标：--port-forward 参数自动填表并启动，改动点参考：
#   flutter/lib/main.dart                         （解析 --port-forward 的 4 个参数）
#   flutter/lib/desktop/pages/port_forward_page.dart （initState 自动 add + start）
#   src/port_forward.rs                           （引擎，无需改动）
Notice '骨架执行完毕（品牌/服务器替换条目需按 TODO 手动放开）'