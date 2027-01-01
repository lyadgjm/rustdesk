<#
.SYNOPSIS
  定制补丁（第 2 步）：图标替换 + custom.txt 注入 + 少量源码开关。

.DESCRIPTION
  关键事实（来自上游 src/common.rs 的 read_custom_client）：
    custom.txt = base64( sign(JSON) )，且用硬编码公钥验签。
    => 由 RustDesk 官方定制服务签发的 custom.txt 可直接被我们自己编译的开源版接受；
       反之，未经官方签名的自造 custom.txt 会被静默拒绝（日志: Failed to dec custom client config）。
    因此：品牌名/默认服务器/权限开关全部沿用现有签名文件，不在源码里重复实现。

  本脚本负责：
    1) 用 res-custom/ 下的图标覆盖 res/ 中的同名文件（构建前）；
    2) 把 CUSTOM_TXT（GitHub Secrets）写到仓库根，便于 debug 构建读取；
    3) -StageOnly：把 custom.txt 拷到产物目录（exe 同级，发布版读取位置）。
#>
param(
    [string]$ResCustomDir = './res-custom',
    [switch]$StageOnly,
    [switch]$Report,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Get-Location).Path
$buildOut = Join-Path $repoRoot 'flutter/build/windows/x64/runner/Release'

$iconTargets = @(
    'res/icon.ico',
    'res/icon.png',
    'res/32x32.png',
    'res/64x64.png',
    'res/128x128.png',
    'res/128x128@2x.png',
    'res/tray-icon.ico'
)

function Notice([string]$m) { Write-Host "[custom] $m" }
function Warn([string]$m) { Write-Host "[custom][WARN] $m" }

function Show-Report {
    Notice '==== 定制相关源码位置报告 ===='
    $pats = @(
        @{ p = 'APP_NAME';        f = 'src' },
        @{ p = 'RS_PUB_KEY';      f = 'src' },
        @{ p = 'allow-auto-update'; f = 'libs/base/src/config/keys.rs' },
        @{ p = 'custom.txt';      f = 'src/common.rs' }
    )
    foreach ($x in $pats) {
        if (Test-Path $x.f) {
            Select-String -Path (Join-Path $x.f '*') -Pattern $x.p -ErrorAction SilentlyContinue |
                Select-Object -First 5 | ForEach-Object { Notice "$($_.Path):$($_.LineNumber): $($_.Line.Trim())" }
        }
    }
    Notice '==== 报告结束 ===='
}

function Copy-Icons {
    $src = Join-Path $ResCustomDir 'res'
    if (-not (Test-Path $src)) { Warn "未找到图标目录: $src（可用 -ResCustomDir 指定）"; return }
    foreach ($t in $iconTargets) {
        $name = Split-Path $t -Leaf
        $from = Join-Path $src $name
        if (-not (Test-Path $from)) { Warn "缺少图标: $name（跳过）"; continue }
        if (-not (Test-Path $t)) { Warn "仓库里没有目标文件: $t（跳过）"; continue }
        if ($DryRun) { Notice "DRY  copy $name -> $t"; continue }
        Copy-Item -Path $from -Destination $t -Force
        Notice "图标已替换: $t"
    }
    # Windows 版 exe 的图标来自 Flutter runner 资源，不是 res/icon.ico
    $runnerIco = 'flutter/windows/runner/resources/app_icon.ico'
    $srcIco = Join-Path $src 'icon.ico'
    if ((Test-Path $srcIco) -and (Test-Path $runnerIco)) {
        if ($DryRun) { Notice "DRY  icon.ico -> $runnerIco" }
        else { Copy-Item -Path $srcIco -Destination $runnerIco -Force; Notice "图标已替换: $runnerIco" }
    } else { Warn "跳过 runner 图标（缺少 $srcIco 或 $runnerIco）" }
}

function Get-AppNameFromCustomTxt([string]$Path) {
    if (-not (Test-Path $Path)) { return $null }
    try {
        $b64 = ([IO.File]::ReadAllText($Path)).Trim()
        # 用 Latin1 解码，避免签名段里的二进制字节把 UTF8 解码打断
        $raw = [Text.Encoding]::GetEncoding(28591).GetString([Convert]::FromBase64String($b64))
    } catch { return $null }
    $m = [regex]::Match($raw, '"app-name"\s*:\s*"([^"]*)"')
    if ($m.Success -and $m.Groups[1].Value) { return $m.Groups[1].Value }
    return $null
}

# 安装器按 custom.txt 的 app-name 拼装目标 exe 路径（src/platform/windows.rs: get_default_install_info），
# 而编译产物固定叫 rustdesk.exe => 安装后启动会报 "Windows cannot find ...\<app-name>.exe"。
# 上游只在 update 流程里做 rename（rename_exe_cmd），首次安装不会做，所以这里在产物目录内直接改名。
function Rename-ProductExe([string]$Dir) {
    $appName = Get-AppNameFromCustomTxt (Join-Path $Dir 'custom.txt')
    if (-not $appName) { Warn 'custom.txt 中未取到 app-name，跳过 exe 改名（安装阶段会找不到目标 exe）'; return }
    $target = Join-Path $Dir "$appName.exe"
    if (Test-Path $target) { Notice "产物 exe 已是 $appName.exe（跳过改名）"; return }
    $src = Join-Path $Dir 'rustdesk.exe'
    if (-not (Test-Path $src)) { Warn "未找到 $src，跳过改名"; return }
    if ($DryRun) { Notice "DRY  rename rustdesk.exe -> $appName.exe"; return }
    Move-Item -Path $src -Destination $target -Force
    Notice "产物 exe 已改名: $appName.exe"
}

function Write-CustomTxt {
    param([string]$TargetDir)
    if (-not $env:CUSTOM_TXT) { Warn '未提供 CUSTOM_TXT（Secrets），跳过 custom.txt'; return }
    if (-not (Test-Path $TargetDir)) { Warn "目标目录不存在: $TargetDir"; return }
    $dst = Join-Path $TargetDir 'custom.txt'
    if ($DryRun) { Notice "DRY  写 custom.txt -> $dst"; return }
    Set-Content -Path $dst -Value $env:CUSTOM_TXT.Trim() -NoNewline -Encoding ascii
    Notice "custom.txt 已写入 $dst"
}

if ($Report) { Show-Report; return }

if ($StageOnly) {
    if (-not (Test-Path $buildOut)) { throw "产物目录不存在: $buildOut" }
    Write-CustomTxt -TargetDir $buildOut
    Rename-ProductExe -Dir $buildOut
    $stage = Join-Path $ResCustomDir 'stage'
    if (Test-Path $stage) { Copy-Item -Path (Join-Path $stage '*') -Destination $buildOut -Recurse -Force; Notice 'stage/* 已拷贝到产物目录' }
    Notice '收尾完成'
    return
}

Copy-Icons
Write-CustomTxt -TargetDir $repoRoot

# ---------- 源码开关（按需放开，先用 -Report 确认行号与写法） ----------
# 关自动更新：上游键名 allow-auto-update（libs/base/src/config/keys.rs: OPTION_ALLOW_AUTO_UPDATE）
# 若需要彻底禁用，可在 Get-Option 默认值处改成 "N"，或直接在设备/机器上写入配置：
#   HKCU\Software\<AppName>\config 下 allow-auto-update = N（Windows 首次运行后可设）
Notice '定制完成（图标 + custom.txt）；源码开关见注释'