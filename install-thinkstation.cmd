@echo off
setlocal enabledelayedexpansion
rem ---------------------------------------------------------------------------
rem Gavel ThinkStation backend installer.
rem
rem Extract the bundle anywhere and run this from the folder it created. No
rem admin, no registry, no absolute paths written anywhere: the backend finds
rem BoardCorpus-mcp beside the ThinkStation folder on its own.
rem
rem The corpus cache is the one thing that cannot live here. The 13 corpus tools
rem read %USERPROFILE%\boardai-cache, so it is copied there for whichever account
rem runs the service.
rem ---------------------------------------------------------------------------

set "ROOT=%~dp0..\.."
pushd "%ROOT%" || exit /b 1
set "ROOT=%CD%"
popd

echo.
echo Gavel ThinkStation install
echo --------------------------
echo   source: %ROOT%
echo   cache:  %USERPROFILE%\boardai-cache
echo.

echo [1/5] Checking prerequisites
where node >nul 2>&1 || goto :no_node
where python >nul 2>&1 || goto :no_python
for /f "delims=" %%v in ('node --version') do echo        node %%v
for /f "delims=" %%v in ('python --version') do echo        %%v

echo.
echo [2/5] Backend dependencies
pushd "%ROOT%\ThinkStation\backend" || goto :bad_layout
call npm install --silent
if errorlevel 1 goto :npm_failed
popd
echo        ok

echo.
echo [3/5] Python environment
pushd "%ROOT%\BoardCorpus-mcp" || goto :bad_layout
if not exist ".venv\Scripts\python.exe" (
  python -m venv .venv
  if errorlevel 1 goto :venv_failed
)
.venv\Scripts\python.exe -m pip install --quiet --upgrade pip
.venv\Scripts\python.exe -m pip install --quiet -r requirements.txt
if errorlevel 1 goto :pip_failed
popd
echo        ok

rem A stale cache is the failure that looks like a bug: the code is correct, the
rem corpus is old, and Gavel confidently names the wrong most-recent meeting.
rem Copied fresh every install for that reason.
echo.
echo [4/5] Corpus cache
if not exist "%ROOT%\boardai-cache" goto :no_cache
robocopy "%ROOT%\boardai-cache" "%USERPROFILE%\boardai-cache" /E /NJH /NJS /NDL /NFL /NP >nul
if errorlevel 8 goto :copy_failed
for /f %%c in ('dir /b /s "%USERPROFILE%\boardai-cache\kisd\*.json" 2^>nul ^| find /c /v ""') do echo        %%c agendas cached

echo.
echo [5/5] Verifying the corpus tools
pushd "%ROOT%\BoardCorpus-mcp"
.venv\Scripts\python.exe -c "import sys; sys.path.insert(0,'.'); from tools.agendas import list_meetings; m=list_meetings(); print('        %d meetings, newest %s' % (len(m), m[0]['date_iso']))"
if errorlevel 1 goto :tools_failed
popd

echo.
echo Done. Start the backend with:
echo     cd %ROOT%\ThinkStation\backend
echo     node server.js
echo.
echo Then check it from this machine:
echo     curl http://127.0.0.1:3000/health
echo Expect mcp:true and tools:13. Testers register in the panel with their
echo @katyisd.org email; no token needs to be issued by hand.
goto :eof

:no_node
echo   FAILED: node is not on PATH. Install Node.js LTS and reopen the terminal.
exit /b 1
:no_python
echo   FAILED: python is not on PATH. Install Python 3.11+ with "Add python.exe to PATH".
exit /b 1
:bad_layout
echo   FAILED: expected ThinkStation\backend and BoardCorpus-mcp under %ROOT%
echo   Run this script from the tools folder of an extracted bundle.
exit /b 1
:npm_failed
popd
echo   FAILED: npm install. Check network or proxy settings.
exit /b 1
:venv_failed
popd
echo   FAILED: could not create the virtual environment.
exit /b 1
:pip_failed
popd
echo   FAILED: pip install. Check network or proxy settings.
exit /b 1
:no_cache
echo   FAILED: no boardai-cache folder in the bundle. This build shipped without
echo   the corpus; every query will answer "not found".
exit /b 1
:copy_failed
echo   FAILED: could not copy the cache to %USERPROFILE%\boardai-cache
exit /b 1
:tools_failed
popd
echo   FAILED: the corpus tools did not import. The venv or the cache is incomplete.
exit /b 1
