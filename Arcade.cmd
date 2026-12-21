@echo off
setlocal DisableDelayedExpansion
if not defined RECOMPLAUNCHER_DATA exit /b 1
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if defined PROCESSOR_ARCHITEW6432 set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%PS%" -NoProfile -ExecutionPolicy Bypass -STA -File "%RECOMPLAUNCHER_DATA%\HOTDEX-PC\HOTDEX_Recomp\hotdex-launcher.ps1"
exit /b %ERRORLEVEL%
