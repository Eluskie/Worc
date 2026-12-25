@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Wurk 1.3 - WoW Forever
set "WURK_SOURCE=%~dp0Wurk"
set "WURK_TARGET=%ProgramFiles(x86)%\World of Warcraft\_forever_\Interface\AddOns"
echo Wurk 1.3 - WoW Forever
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "try {" ^
  "$source = $env:WURK_SOURCE;" ^
  "$target = $env:WURK_TARGET;" ^
  "$installed = Join-Path $target 'Wurk';" ^
  "if (-not (Test-Path -LiteralPath (Join-Path $source 'Wurk.toc') -PathType Leaf)) {" ^
  "throw 'Extract the whole ZIP first, then open Install-Wurk.cmd from the extracted folder.';" ^
  "};" ^
  "if (-not (Test-Path -LiteralPath $target -PathType Container)) {" ^
  "Write-Host $target;" ^
  "throw 'WoW Forever was not found here. Copy the Wurk folder into your live _forever_\Interface\AddOns folder.';" ^
  "};" ^
  "foreach ($path in @($source, $installed, (Join-Path $source 'Media'), (Join-Path $installed 'Media'))) {" ^
  "if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {" ^
  "throw 'Wurk is a linked folder. Check its location before copying it manually.';" ^
  "};" ^
  "};" ^
  "$files = @(Get-ChildItem -LiteralPath $source -Recurse -Force -File);" ^
  "if ($files.Count -ne 31) { throw 'Incomplete or modified folder. Extract a fresh copy of the ZIP.' };" ^
  "$hashes = @{};" ^
  "foreach ($file in $files) {" ^
  "$key = $file.FullName.Substring($source.Length+1);" ^
  "$hashes[$key] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash;" ^
  "};" ^
  "function Test-WurkFiles {" ^
  "foreach ($key in $hashes.Keys) {" ^
  "$file = Join-Path $installed $key;" ^
  "if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return $false };" ^
  "try { if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $hashes[$key]) { return $false } } catch { return $false };" ^
  "};" ^
  "return $true;" ^
  "};" ^
  "Write-Host $installed;" ^
  "if (-not (Test-WurkFiles)) {" ^
  "$shell = New-Object -ComObject Shell.Application;" ^
  "$folder = $shell.NameSpace($target);" ^
  "if ($null -eq $folder) { throw 'Cannot open the AddOns folder in Explorer.' };" ^
  "Write-Host 'Copying Wurk. Check for a Windows permission prompt.';" ^
  "$folder.CopyHere($source, 0);" ^
  "$deadline = (Get-Date).AddSeconds(90);" ^
  "while (-not (Test-WurkFiles)) {" ^
  "if ((Get-Date) -ge $deadline) { throw 'Copy incomplete. Check the Windows prompt or copy the Wurk folder manually.' };" ^
  "Start-Sleep -Milliseconds 500;" ^
  "};" ^
  "};" ^
  "Write-Host 'Wurk 1.3 installed. All 31 files verified.' -ForegroundColor Green;" ^
  "Write-Host 'Restart WoW Forever and type /wurk in chat.';" ^
  "exit 0;" ^
  "} catch {" ^
  "Write-Host $_.Exception.Message -ForegroundColor Yellow;" ^
  "exit 1;" ^
  "};"
set "result=%ERRORLEVEL%"
echo.
pause
exit /b %result%
