@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Worc 1.3 - WoW Forever
set "WURK_SOURCE=%~dp0Wurk"
set "WURK_TARGET=%ProgramFiles(x86)%\World of Warcraft\_forever_\Interface\AddOns"
echo Worc 1.3 - WoW Forever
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
  "$media = Join-Path $source 'Media';" ^
  "$expected = 'Core.lua Directory.lua Events.lua Media\Back.tga Media\Circle.tga Media\Close.tga Media\Field.tga Media\Hammer.tga Media\Lens.tga Media\Lip.tga Media\Mark.tga Media\Marker.tga Media\Next.tga Media\Pill.tga Media\Pin.tga Media\Shell.tga Media\Skill129.tga Media\Skill164.tga Media\Skill165.tga Media\Skill171.tga Media\Skill185.tga Media\Skill186.tga Media\Skill197.tga Media\Skill202.tga Media\Skill333.tga Media\Switch.tga MeetMap.lua NOTICE.txt Orders.lua Phone.lua Recipes.lua Wurk.toc'.Split(' ');" ^
  "$entries = @(Get-ChildItem -LiteralPath $source,$media -Force);" ^
  "$files = @($entries | Where-Object { $_.FullName -ne $media });" ^
  "if ($files.Count -ne 32) { throw 'Incomplete or modified folder. Extract a fresh copy of the ZIP.' };" ^
  "$hashes = @{};" ^
  "foreach ($file in $files) {" ^
  "$key = $file.FullName.Substring($source.Length+1);" ^
  "if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $key -notin $expected) { throw 'Unexpected file or link. Extract a fresh copy of the ZIP.' };" ^
  "$dest = Join-Path $installed $key;" ^
  "if (Test-Path -LiteralPath $dest) {" ^
  "$item = Get-Item -LiteralPath $dest -Force;" ^
  "if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw ('Check the existing path before updating: ' + $dest) };" ^
  "};" ^
  "$hashes[$key] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash;" ^
  "};" ^
  "if ((Test-Path -LiteralPath $installed) -and (Get-ChildItem -LiteralPath $installed -Force | Select-Object -First 1)) {" ^
  "$toc = Join-Path $installed 'Wurk.toc';" ^
  "if (-not (Test-Path -LiteralPath $toc -PathType Leaf) -or [IO.File]::ReadAllText($toc) -notmatch '(?im)^## SavedVariablesPerCharacter:\s*WurkDB\s*$') { throw 'The existing Wurk folder is unrecognized. Check it before installing.' };" ^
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
  "Write-Host 'Copying Worc. Check for a Windows permission prompt.';" ^
  "$folder.CopyHere($source, 0);" ^
  "$deadline = (Get-Date).AddSeconds(90);" ^
  "while (-not (Test-WurkFiles)) {" ^
  "if ((Get-Date) -ge $deadline) { throw 'Copy incomplete. Check the Windows prompt or copy the Wurk folder manually.' };" ^
  "Start-Sleep -Milliseconds 500;" ^
  "};" ^
  "};" ^
  "Write-Host ('Worc 1.3 installed. All ' + $hashes.Count + ' files verified.') -ForegroundColor Green;" ^
  "Write-Host 'Restart WoW Forever and type /worc in chat.';" ^
  "exit 0;" ^
  "} catch {" ^
  "Write-Host $_.Exception.Message -ForegroundColor Yellow;" ^
  "exit 1;" ^
  "};"
set "result=%ERRORLEVEL%"
echo.
if not defined WURK_BATCH pause
exit /b %result%
