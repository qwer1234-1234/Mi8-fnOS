@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo 正在合并分卷为 Mi8-fnOS-V1.0.0-flashpkg.zip ...
copy /b "Mi8-fnOS-V1.0.0-flashpkg.zip.001" + "Mi8-fnOS-V1.0.0-flashpkg.zip.002" "Mi8-fnOS-V1.0.0-flashpkg.zip"
if errorlevel 1 (
  echo 合并失败，请确认分卷 .001 和 .002 与本脚本位于同一目录。
  pause
  exit /b 1
)
echo 合并完成，正在计算 SHA256（应等于 2a4cdd8461c56e72994248465f82c44d56031f33ca5ec677cd34fb8e4f984fce）...
certutil -hashfile "Mi8-fnOS-V1.0.0-flashpkg.zip" SHA256
pause