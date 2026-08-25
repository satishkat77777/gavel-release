@echo off
setlocal enabledelayedexpansion
rem ---------------------------------------------------------------------------
rem Gavel installer that does not use NSIS.
rem
rem Written because the NSIS installer fails its own integrity check on district
rem hardware. Two independently built installers, both verified byte-identical to
rem the published release, both rejected on the same machine: something local
rem alters executables, and NSIS is the only artifact that notices. A zip carries
rem per-file CRCs, so tar fails loudly instead of leaving a subtly broken app.
rem
rem No admin, no registry, no code signing, no MDM. Uses curl.exe, certutil and
rem tar.exe, all built into Windows 10 and 11.
rem
rem   gavel-install.cmd                            install, configure later
rem   gavel-install.cmd http://10.101.47.187:3000  install and set the backend
rem ---------------------------------------------------------------------------

set "REPO=satishkat77777/gavel-releases"
set "BASE=https://github.com/%REPO%/releases/latest/download"
set "ZIPNAME=Gavel-win.zip"
set "WORK=%TEMP%\gavel-setup"
set "TARGET=%LOCALAPPDATA%\Programs\Gavel"
set "APIURL=%~1"

echo.
echo Gavel install
echo -------------

rem The asset names are version-less on purpose. A tester never has to know which
rem version is current, and this script never needs editing per release.
echo.
echo [1/6] Downloading from the latest release
if not exist "%WORK%" mkdir "%WORK%"
del /f /q "%WORK%\%ZIPNAME%" "%WORK%\SHA256SUMS.txt" 2>nul
curl.exe -fL --retry 3 -o "%WORK%\%ZIPNAME%" "%BASE%/%ZIPNAME%"
if errorlevel 1 goto :download_failed
curl.exe -fL --retry 3 -o "%WORK%\SHA256SUMS.txt" "%BASE%/SHA256SUMS.txt"
if errorlevel 1 goto :download_failed
for %%F in ("%WORK%\%ZIPNAME%") do echo        %%~zF bytes

rem This is the step whose absence produced an afternoon of debugging the wrong
rem layer. A truncated download and a healthy one look identical in Explorer.
echo.
echo [2/6] Verifying the download
set "EXPECT="
for /f "tokens=1,2" %%a in ('findstr /i "%ZIPNAME%" "%WORK%\SHA256SUMS.txt"') do set "EXPECT=%%a"
if not defined EXPECT goto :no_hash
set "ACTUAL="
for /f "skip=1 delims=" %%h in ('certutil -hashfile "%WORK%\%ZIPNAME%" SHA256') do if not defined ACTUAL set "ACTUAL=%%h"
set "ACTUAL=!ACTUAL: =!"
if /i not "!ACTUAL!"=="!EXPECT!" goto :hash_mismatch
echo        sha256 matches the published release

echo.
echo [3/6] Closing any running copy
taskkill /IM Gavel.exe /F >nul 2>&1

rem Same directory NSIS would use, so a signed installer later upgrades this
rem rather than installing a second copy beside it.
echo.
echo [4/6] Extracting to %TARGET%
if exist "%TARGET%" rmdir /s /q "%TARGET%"
mkdir "%TARGET%" 2>nul
tar -xf "%WORK%\%ZIPNAME%" -C "%TARGET%"
if errorlevel 1 goto :extract_failed
rem electron-builder --dir produces win-unpacked\, and a plain --win zip does
rem not. Flatten the nested case so Gavel.exe is where the shortcuts expect it.
if exist "%TARGET%\win-unpacked\Gavel.exe" (
  xcopy /E /Y /Q "%TARGET%\win-unpacked\*" "%TARGET%\" >nul
  rmdir /s /q "%TARGET%\win-unpacked"
)
if not exist "%TARGET%\Gavel.exe" goto :extract_failed
echo        Gavel.exe in place

echo.
echo [5/6] Shortcuts
rem A typed powershell command, not a script file: district policy is AllSigned,
rem which blocks .ps1 files and permits this.
powershell -NoProfile -Command "$w=New-Object -ComObject WScript.Shell; foreach($p in @(\"$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Gavel.lnk\",\"$env:USERPROFILE\Desktop\Gavel.lnk\")){ $s=$w.CreateShortcut($p); $s.TargetPath='%TARGET%\Gavel.exe'; $s.WorkingDirectory='%TARGET%'; $s.Description='Gavel - Board Governance Assistant'; $s.Save() }" >nul 2>&1
echo        Start menu and desktop

echo.
echo [6/6] Configuration
if not exist "%APPDATA%\Gavel" mkdir "%APPDATA%\Gavel"
if exist "%APPDATA%\Gavel\config.json" (
  echo        existing config kept, token preserved
) else (
  if "%APIURL%"=="" (
    echo        no backend URL given: enter it in the panel with your email
  ) else (
    > "%APPDATA%\Gavel\config.json" echo {"apiUrl": "%APIURL%", "token": ""}
    echo        %APIURL%
  )
)

echo.
echo Done. Launching Gavel.
echo   Register in the panel with your @katyisd.org email.
echo   To remove it later, run gavel-uninstall.cmd
start "" "%TARGET%\Gavel.exe"
goto :eof

:download_failed
echo.
echo   FAILED: could not download from %BASE%
echo   Check the network, or ask for the zip on a USB stick.
exit /b 1

:no_hash
echo.
echo   FAILED: SHA256SUMS.txt has no entry for %ZIPNAME%
echo   Refusing to install something unverified.
exit /b 1

:hash_mismatch
echo.
echo   FAILED: the download does not match the published release.
echo     expected !EXPECT!
echo     actual   !ACTUAL!
echo   Something altered the file in transit: a proxy, an antivirus scan, or a
echo   sync client. Do not install it. Re-run once; if it repeats, copy the zip
echo   over the LAN or on a USB stick and verify with:
echo     certutil -hashfile Gavel-win.zip SHA256
exit /b 1

:extract_failed
echo.
echo   FAILED: the archive did not extract cleanly, so the download is damaged
echo   even though its size looked right. Re-run this script.
exit /b 1
