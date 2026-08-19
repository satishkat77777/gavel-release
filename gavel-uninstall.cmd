@echo off
setlocal enabledelayedexpansion
rem ---------------------------------------------------------------------------
rem Removes Gavel completely. No admin, safe to re-run, no-ops on absent targets.
rem
rem Covers every layout Gavel has ever installed in, because the app name moved:
rem 0.3.0 shipped without productName and became "gavel-client", later builds are
rem "Gavel". A machine can hold both, each with its own stored token.
rem
rem Also clears %APPDATA%, which no NSIS uninstall path did. That folder holds
rem config.json with the backend URL and a plaintext bearer token, and an
rem uninstall that leaves a live credential behind is not an uninstall.
rem ---------------------------------------------------------------------------

echo.
echo Gavel uninstall
echo ---------------

echo.
echo [1/5] Closing Gavel
taskkill /IM Gavel.exe /F >nul 2>&1

rem Run any registered NSIS uninstaller first, and let it finish. Deleting its
rem directory while it is still running is what orphans the Add/Remove entry.
echo.
echo [2/5] NSIS uninstaller, if one is registered
for %%D in ("gavel-client" "Gavel") do (
  if exist "%LOCALAPPDATA%\Programs\%%~D\Uninstall Gavel.exe" (
    echo        running the uninstaller in Programs\%%~D
    start /wait "" "%LOCALAPPDATA%\Programs\%%~D\Uninstall Gavel.exe" /currentuser /S
  )
)
rem Poll rather than sleep: NSIS copies itself to %TEMP% and returns immediately.
for /l %%i in (1,1,30) do (
  if not exist "%LOCALAPPDATA%\Programs\Gavel\Gavel.exe" if not exist "%LOCALAPPDATA%\Programs\gavel-client\Gavel.exe" goto :folders
  ping -n 2 127.0.0.1 >nul
)

:folders
echo.
echo [3/5] Folders, including the stored token
rmdir /s /q "%LOCALAPPDATA%\Programs\Gavel" 2>nul
rmdir /s /q "%LOCALAPPDATA%\Programs\gavel-client" 2>nul
rmdir /s /q "%APPDATA%\Gavel" 2>nul
rmdir /s /q "%APPDATA%\gavel-client" 2>nul
rmdir /s /q "%LOCALAPPDATA%\Gavel-updater" 2>nul
rmdir /s /q "%TEMP%\gavel-setup" 2>nul

echo.
echo [4/5] Shortcuts and any leftover Add/Remove entry
del /f /q "%USERPROFILE%\Desktop\Gavel.lnk" 2>nul
del /f /q "%APPDATA%\Microsoft\Windows\Start Menu\Programs\Gavel.lnk" 2>nul
rem District machines redirect the Desktop into OneDrive, so the obvious path is
rem often the wrong one.
for /d %%d in ("%USERPROFILE%\OneDrive*") do @del /f /q "%%~d\Desktop\Gavel.lnk" 2>nul
rem reg delete /f prompts for nothing, so this cannot stall waiting for input.
for /f "delims=" %%k in ('reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall /s /f Gavel 2^>nul ^| findstr /i "HKEY_"') do @reg delete "%%k" /f >nul 2>&1

echo.
echo [5/5] Verification
set "BAD=0"
for %%P in ("%LOCALAPPDATA%\Programs\Gavel" "%LOCALAPPDATA%\Programs\gavel-client" "%APPDATA%\Gavel" "%APPDATA%\gavel-client" "%LOCALAPPDATA%\Gavel-updater") do (
  if exist %%P (
    echo        LEFTOVER: %%~P
    set "BAD=1"
  )
)
reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall /s /f Gavel 2>nul | findstr /i DisplayName >nul && (
  echo        LEFTOVER: an Add/Remove entry still lists Gavel
  set "BAD=1"
)
if "!BAD!"=="0" (
  echo        CLEAN: no app, no data, no token, no registry entry
) else (
  echo        INCOMPLETE: see above. Close Gavel and re-run.
)

echo.
echo   Portable copies are left alone on purpose. Anything under a OneDrive path
echo   is synced build output: deleting it there removes it from every device.
echo.
echo   Not done here: the bearer token this machine used is still valid on the
echo   server. Revoke it there:
echo     node revoke-token.js --revoke your.name@katyisd.org
echo.
