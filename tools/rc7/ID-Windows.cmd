@echo off
setlocal
chcp 65001 >nul
pushd "%~dp0" || exit /b 1
set PYTHONUTF8=1
where py >nul 2>&1
if errorlevel 1 (
  python box_id.py
) else (
  py -3 box_id.py
)
set result=%errorlevel%
if not "%result%"=="0" echo If Python is missing, install Python 3.11 or 3.12 from python.org.
popd
pause
exit /b %result%
