# -*- coding: utf-8 -*-
# Xiaomi Mi 8 (dipper) fnOS V1.0.0 一键刷机包 - 方案 1（不自动分区 / 不格式化 / 不破坏 Ubuntu 与 Android）
# - 仅替换 sda21 上 /rootfs/var/lib/fnos/rootfs.img（先写 .tmp 并校验，再原子替换）
# - 仅更新 sda20(cache) 上的 fnOS 启动文件与 GRUB 默认标记，保留原有 Ubuntu 菜单与文件
# - 完全不触碰 sda22(userdata) 与 sda23(现有存储池)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Adb = Join-Path $Root 'tools\adb.exe'
$Busybox = Join-Path $Root 'tools\arm64\busybox'
$Sparse = Join-Path $Root 'tools\arm64\mi8-sparse-writer'
$Precheck = Join-Path $Root 'tools\arm64\precheck.sh'
$BackupBootSh = Join-Path $Root 'tools\arm64\backup_boot.sh'
$RestoreSh = Join-Path $Root 'tools\arm64\restore_rootfs.sh'
$InstallBootSh = Join-Path $Root 'tools\arm64\install_boot.sh'
$Payload = Join-Path $Root 'payload'
$RootfsArchive = Join-Path $Payload 'fnos-rootfs.img.gz'
$BootDir = Join-Path $Payload 'boot'
$GrubCfg = Join-Path $Payload 'grub.cfg.mi8'
$BackupRoot = Join-Path $Root 'backup'

function Fail([string]$msg) {
    Write-Host ""
    Write-Host "错误：$msg" -ForegroundColor Red
    Write-Host "安装已终止；如果尚未开始写入，手机不会被改动。"
    Read-Host "按回车退出"
    exit 1
}

function Invoke-Adb {
    param([string[]]$AdbArgs)
    $out = & $Adb -s $script:Serial @AdbArgs 2>&1
    $code = $LASTEXITCODE
    return @{ Code = $code; Out = ($out -join "`n") }
}

function Parse-KeyValues([string]$text) {
    $ht = @{}
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^([A-Z0-9_]+)=(.*)$') { $ht[$Matches[1]] = $Matches[2] }
    }
    return $ht
}

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " 小米 8 (dipper) fnOS V1.0.0 完整刷机包（方案 1：不自动分区、不格式化）" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "本脚本只做三件事："
Write-Host "  1. 把清理后的 fnOS 系统镜像写入 sda21 的 /rootfs/var/lib/fnos/rootfs.img"
Write-Host "     （先写 .tmp 并校验，成功后才替换旧 rootfs.img；不改动 sda21 上的 Ubuntu 文件）"
Write-Host "  2. 更新 sda20(cache) 上的 fnOS 启动文件，并保留原有 Ubuntu 菜单/文件"
Write-Host "  3. 不改动 Android userdata(sda22) 和现有存储池 sda23；不切割、不格式化任何分区"
Write-Host ""
Write-Host "使用前提：" -ForegroundColor Yellow
Write-Host "  * 小米 8 / dipper（不要用于屏幕指纹版、透明探索版等其它机型）"
Write-Host "  * 已解锁 Bootloader，手机已进入 TWRP Recovery，USB 连接电脑且 ADB 可用"
Write-Host "  * 分区布局：sda20(cache) 为 256MiB vfat 启动分区；sda21(PARTNAME=linux, ext4, LABEL=ubuntu) 至少 32GiB；"
Write-Host "    sda21 上保留 Ubuntu 根目录，并以 /rootfs 目录存放 fnOS 镜像（已有可复用或自动创建 /rootfs）"
Write-Host "  * 建议至少 12GiB 可用空间（sda21 当前空闲不足会拒绝写入）"
Write-Host "  * 本包会清空 fnos 系统卷里的个人隐私配置：首次启动后需重新设置 WiFi、创建/导入存储池、修改默认密码"
Write-Host "  * 建议先备份手机中重要数据"
Write-Host ""
$pre = Read-Host "确认已满足以上前提并继续？输入 Y 继续，其他键退出"
if ($pre.Trim().ToUpper() -ne 'Y') { Fail "用户取消" }

$bootFiles = @(
    'Image-71', 'initrd-fnos.gz', 'initrd-fnos-resize.gz', 'dipper-71-cdsp.dtb',
    'dipper-71.dtb', 'config.gz', 'startup.nsh', 'EFI/BOOT/BOOTAA64.EFI',
    'EFI/BOOT/GRUBAA64.EFI', 'grub.cfg.mi8'
)
foreach ($f in @($Adb, $Busybox, $Sparse, $Precheck, $BackupBootSh, $RestoreSh, $InstallBootSh, $RootfsArchive, $GrubCfg)) {
    if (-not (Test-Path -LiteralPath $f)) { Fail "安装包文件缺失：$f" }
}
foreach ($f in $bootFiles) {
    $fp = if ($f -eq 'grub.cfg.mi8') { $GrubCfg } else { Join-Path $BootDir $f }
    if (-not (Test-Path -LiteralPath $fp)) { Fail "启动文件缺失：$fp" }
}

Write-Host "`n[0/7] 校验 payload 文件完整性（SHA256，rootfs 约 3-4GB 稍候）..."
$checksumFile = Join-Path $Payload 'checksums.sha256'
if (Test-Path -LiteralPath $checksumFile) {
    foreach ($line in (Get-Content -LiteralPath $checksumFile)) {
        if ($line -match '^([0-9a-fA-F]{64})\s+(.+)$') {
            $expect = $Matches[1].ToLower()
            $name = $Matches[2].Trim()
            $file = Join-Path $Payload $name
            if (-not (Test-Path -LiteralPath $file)) { Fail "payload 缺少文件：$name" }
            Write-Host "  计算 $name 的 SHA256 ..." -NoNewline
            $actual = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLower()
            if ($actual -ne $expect) {
                Fail "payload 文件校验失败：$name`n期望：$expect`n实际：$actual`n安装包可能未完整解压或已损坏，请重新解压/下载。"
            }
            Write-Host " OK"
        }
    }
    Write-Host "  payload 校验通过。"
} else {
    Fail "payload\checksums.sha256 缺失"
}

Write-Host "`n[1/7] 检查 ADB 设备..."
& $Adb start-server *> $null
$devRaw = & $Adb devices 2>&1
$devices = @()
foreach ($line in $devRaw) {
    if ($line -match '^(\S+)\s+(device|recovery)\s*$') { $devices += $Matches[1] }
}
if ($devices.Count -eq 0) {
    Fail "未检测到 ADB 设备。请确认手机已进入 TWRP Recovery、USB 线已连接，并在设备管理器中能被识别。"
}
if ($devices.Count -gt 1) {
    Fail "检测到多个 ADB 设备，请只保留一台小米 8 连接电脑后重试。"
}
$script:Serial = $devices[0]
Write-Host "  已连接设备：$($script:Serial)"

Write-Host "`n[2/7] 推送安装工具到手机 /tmp ..."
$r = Invoke-Adb @('push', $Busybox, '/tmp/mi8-busybox'); if ($r.Code -ne 0) { Fail "推送 busybox 失败：$($r.Out)" }
$r = Invoke-Adb @('push', $Sparse, '/tmp/mi8-sparse-writer'); if ($r.Code -ne 0) { Fail "推送 sparse-writer 失败：$($r.Out)" }
$r = Invoke-Adb @('push', $Precheck, '/tmp/mi8-precheck.sh'); if ($r.Code -ne 0) { Fail "推送 precheck 失败：$($r.Out)" }
$r = Invoke-Adb @('push', $BackupBootSh, '/tmp/mi8-backup-boot.sh'); if ($r.Code -ne 0) { Fail "推送 backup_boot 失败：$($r.Out)" }
$r = Invoke-Adb @('push', $RestoreSh, '/tmp/mi8-restore-rootfs.sh'); if ($r.Code -ne 0) { Fail "推送 restore 脚本失败：$($r.Out)" }
$r = Invoke-Adb @('push', $InstallBootSh, '/tmp/mi8-install-boot.sh'); if ($r.Code -ne 0) { Fail "推送 install_boot 脚本失败：$($r.Out)" }
$r = Invoke-Adb @('shell', 'chmod 755 /tmp/mi8-busybox /tmp/mi8-sparse-writer /tmp/mi8-precheck.sh /tmp/mi8-backup-boot.sh /tmp/mi8-restore-rootfs.sh /tmp/mi8-install-boot.sh')
if ($r.Code -ne 0) { Fail "设置工具权限失败：$($r.Out)" }

Write-Host "`n[3/7] 读取设备与分区信息（只读预检）..."
$r = Invoke-Adb @('shell', 'sh /tmp/mi8-precheck.sh')
$pc = Parse-KeyValues $r.Out
if (-not $pc.ContainsKey('PRECHECK_DONE')) { Fail "分区预检查失败：`n$($r.Out)" }
$modelText = "$($pc['DEVICE']) $($pc['DEVICE_VENDOR']) $($pc['BUILD_PRODUCT']) $($pc['MODEL']) $($pc['BOARD']) $($pc['DT_MODEL'])"
$isDipper = ($modelText -match '(?i)dipper')
if (-not $isDipper) {
    if (($modelText -notmatch '(?i)MI\s*8') -or ($modelText -match '(?i)Explorer|UD|Pro|equuleus|ursa|指纹|探索|透明|screen')) {
        Fail "当前设备不是小米 8 / dipper（识别到：$modelText）。本包仅适用于小米 8 dipper，不适用于屏幕指纹版/透明探索版。"
    }
}
if ($pc['UID'] -ne '0') { Fail "TWRP 中没有 root 权限（uid=$($pc['UID'])），无法恢复镜像。" }
$bootDev = $pc['BOOTDEV']; $rootDev = $pc['ROOTDEV']
if (-not $bootDev) { Fail "未找到 sda20/cache 启动分区。" }
if (-not $rootDev) { Fail "未找到 sda21/linux ext4 根分区（PARTNAME=linux, ext4）。" }
if ($pc['BOOT_PARTNAME'] -ne 'cache') { Fail "启动分区 $bootDev 的 PARTNAME 为 '$($pc['BOOT_PARTNAME'])'，不是 cache；已拒绝。" }
if ($pc['BOOT_VFAT'] -ne '1') { Fail "启动分区 $bootDev 不是 vfat（BOOT_VFAT=$($pc['BOOT_VFAT'])）。" }
if ($pc['ROOT_PARTNAME'] -ne 'linux') { Fail "根分区 $rootDev 的 PARTNAME 为 '$($pc['ROOT_PARTNAME'])'，不是 linux；已拒绝。" }
if ($pc['ROOT_EXT4'] -ne '1') { Fail "根分区 $rootDev 不是 ext4（ROOT_EXT4=$($pc['ROOT_EXT4'])）。" }
$rootGiB = 0.0; $bootMiB = 0.0
if ($pc['ROOT_SECTORS']) { $rootGiB = [math]::Round(([double]$pc['ROOT_SECTORS'] * 512) / 1GB, 2) }
if ($pc['BOOT_SECTORS']) { $bootMiB = [math]::Round(([double]$pc['BOOT_SECTORS'] * 512) / 1MB, 1) }
if ($rootGiB -lt 32.0) {
    Fail ("根分区 sda21 容量仅 {0} GiB，不足以容纳 24GiB fnOS rootfs 镜像与 Ubuntu（建议 >= 48 GiB）。" -f $rootGiB)
}
if ($rootGiB -lt 48.0) { Write-Host ("  警告：sda21 容量仅 {0} GiB，空间偏紧；建议 >= 48 GiB。" -f $rootGiB) -ForegroundColor Yellow }
$tmpFreeKb = 0; if ($pc['TMP_FREE_KB']) { $tmpFreeKb = [int]$pc['TMP_FREE_KB'] }
if ($tmpFreeKb -lt 131072) { Fail ("TWRP /tmp 空闲仅 {0} KiB，至少需要约 128 MiB 用于启动文件与工具。" -f $tmpFreeKb) }
Write-Host "  设备识别：$modelText"
Write-Host "  启动分区(cache)：$bootDev  ($bootMiB MiB, vfat)"
Write-Host "  根分区(sda21)  ：$rootDev  ($rootGiB GiB, ext4)"
Write-Host "  /tmp 空闲      ：$([math]::Round($tmpFreeKb/1024.0,1)) MiB"

Write-Host "`n即将执行以下写入：" -ForegroundColor Cyan
Write-Host "  * 在 $rootDev 的 /rootfs/var/lib/fnos/rootfs.img.tmp 写入清理后的系统镜像（约 24GiB 稀疏文件，实际占用约 8.5GiB）"
Write-Host "  * 校验成功后替换 /rootfs/var/lib/fnos/rootfs.img（旧镜像在此之前保持不变）"
Write-Host "  * 备份并更新 $bootDev 上的 fnOS 启动文件（Image-71/initrd/dtb/EFI）与 GRUB 默认项，保留 Ubuntu 菜单和文件"
Write-Host "  * 不修改 sda22(userdata)、不修改 sda23(存储池)、不格式化任何分区"
Write-Host ""
$final = Read-Host "最后确认：即将覆盖 fnos 系统卷并更新启动文件，输入 YES 开始写入"
if ($final -cne 'YES') { Fail "用户未确认 YES，已取消。" }

Write-Host "`n[4/7] 备份原启动分区文件与分区信息..."
$ts = Get-Date -Format 'yyyyMMdd-HHmmss'
$bdir = Join-Path $BackupRoot $ts
New-Item -ItemType Directory -Force -Path $bdir | Out-Null
$r = Invoke-Adb @('shell', "sh /tmp/mi8-backup-boot.sh $bootDev")
$bootBackupOut = $r.Out
if ($r.Code -ne 0 -or $r.Out -notmatch 'BACKUP_OK') {
    Fail "备份启动分区失败：$($r.Out)。尚未写入任何数据。"
}
$precheckOut = $r.Out
$bootBackupLocal = Join-Path $bdir 'sda20-cache-before.tar.gz'
$r = Invoke-Adb @('pull', '/tmp/mi8-boot-backup.tar.gz', $bootBackupLocal)
if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath $bootBackupLocal) -or ((Get-Item -LiteralPath $bootBackupLocal).Length -lt 1MB)) {
    Fail "拉取启动分区备份失败，已停止，未写入任何数据。"
}
Set-Content -LiteralPath (Join-Path $bdir 'precheck.txt') -Value $precheckOut -Encoding UTF8
try {
    $pinv = Invoke-Adb @('shell', 'ls -l /dev/block/by-name 2>/dev/null; echo ---; cat /proc/partitions 2>/dev/null')
    Set-Content -LiteralPath (Join-Path $bdir 'partitions.txt') -Value $pinv.Out -Encoding UTF8
} catch {}
Write-Host "  备份已保存：$bdir"

Write-Host "`n[5/7] 推送 fnOS 启动文件到手机 /tmp/mi8-boot ..."
$r = Invoke-Adb @('shell', 'rm -rf /tmp/mi8-boot && mkdir -p /tmp/mi8-boot/EFI/BOOT')
if ($r.Code -ne 0) { Fail "创建 /tmp/mi8-boot 失败：$($r.Out)" }
foreach ($f in $bootFiles) {
    $src = if ($f -eq 'grub.cfg.mi8') { $GrubCfg } else { Join-Path $BootDir $f }
    $r = Invoke-Adb @('push', $src, "/tmp/mi8-boot/$f")
    if ($r.Code -ne 0) { Fail "推送启动文件失败：$f : $($r.Out)" }
}
Write-Host "  启动文件已推送。"

Write-Host "`n[6/7] 流式传输并写入 fnOS 系统镜像（约 3-4GB，请勿断开数据线）..."
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $Adb
$psi.Arguments = "-s $($script:Serial) shell -T `"sh /tmp/mi8-restore-rootfs.sh $rootDev`""
$psi.UseShellExecute = $false
$psi.RedirectStandardInput = $true
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$psi.CreateNoWindow = $true
$proc = New-Object System.Diagnostics.Process
$proc.StartInfo = $psi
[void]$proc.Start()
$outTask = $proc.StandardOutput.ReadToEndAsync()
$errTask = $proc.StandardError.ReadToEndAsync()
$fs = [System.IO.File]::OpenRead($RootfsArchive)
$total = $fs.Length
$buf = New-Object byte[] (4MB)
$sent = 0
$lastTime = Get-Date
$streamOk = $true
try {
    while (($n = $fs.Read($buf, 0, $buf.Length)) -gt 0) {
        $proc.StandardInput.BaseStream.Write($buf, 0, $n)
        $sent += $n
        if (((Get-Date) - $lastTime).TotalSeconds -ge 1) {
            $pct = [math]::Round(($sent / $total) * 100, 1)
            Write-Host ("`r  传输进度：{0}%  ({1:N1}/{2:N1} MiB)" -f $pct, ($sent/1MB), ($total/1MB)) -NoNewline
            $lastTime = Get-Date
        }
    }
    $proc.StandardInput.BaseStream.Flush()
} catch {
    $streamOk = $false
    $streamErr = $_.Exception.Message
} finally {
    $fs.Close()
    try { $proc.StandardInput.Close() } catch {}
}
Write-Host ""
$proc.WaitForExit()
$scriptOut = $outTask.Result
$scriptErr = $errTask.Result
if ($scriptOut) { Write-Host $scriptOut }
if ($scriptErr) { Write-Host $scriptErr -ForegroundColor DarkYellow }
if (-not $streamOk) { Fail "向手机传输 rootfs 时出错：$streamErr（启动文件尚未写入）" }
if ($proc.ExitCode -ne 0 -or $scriptOut -notmatch 'ROOTFS_IMAGE_OK') {
    Fail "fnOS 系统镜像写入失败（exit=$($proc.ExitCode)）。原 rootfs.img 仍保持不变，启动文件尚未修改。"
}
Write-Host "  系统镜像写入完成。" -ForegroundColor Green

Write-Host "`n[7/7] 安装 fnOS 启动文件（保留 Ubuntu 菜单）..."
$r = Invoke-Adb @('shell', "sh /tmp/mi8-install-boot.sh $bootDev")
if ($r.Out) { Write-Host $r.Out }
if ($r.Code -ne 0 -or $r.Out -notmatch 'BOOT_INSTALL_OK') {
    Fail "写入启动文件失败：$($r.Out)。系统镜像已替换；可用备份 $bootBackupLocal 恢复原 cache 启动分区。"
}
Invoke-Adb @('shell', 'rm -rf /tmp/mi8-boot /tmp/mi8-boot-backup.tar.gz /tmp/mi8-restore-rootfs.sh /tmp/mi8-install-boot.sh /tmp/mi8-backup-boot.sh /tmp/mi8-precheck.sh /tmp/mi8-busybox /tmp/mi8-sparse-writer /tmp/mi8-write.out') | Out-Null
Write-Host "  启动文件已写入。" -ForegroundColor Green

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host " 小米 8 fnOS 系统安装完成！" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host "备份位置：$bdir"
Write-Host "  - 原 sda20(cache) 启动分区备份：$bootBackupLocal"
Write-Host ""
Write-Host "下一步：" -ForegroundColor Yellow
Write-Host "  1. 在 TWRP 中选择重启系统（Reboot -> System）；本包已设置 GRUB 默认进入 fnOS。"
Write-Host "  2. 首次启动会自动生成唯一设备 ID、SSH 主机密钥并从本机 modem 分区生成本机 rmtfs 数据，约需 1-5 分钟。"
Write-Host "  3. 浏览器访问 http://<手机IP>:5666 或 :5667；默认账号：admin，默认密码：admin1234567891011（首次登录后请立即修改）。"
Write-Host "  4. 首次启动后需重新连接 WiFi；系统卷隐私数据已清理，原有 sda23 存储池数据未动，"
Write-Host "     如页面未自动识别存储池，请在【存储空间】中尝试导入/挂载已有存储池（不要格式化 sda23）。"
Write-Host "  5. Ubuntu 菜单与 sda21 上的 Ubuntu 文件、Android userdata 均未改动。"
Write-Host ""
Read-Host "按回车退出"