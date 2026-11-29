@echo off
setlocal DisableDelayedExpansion
rem GK-CLI managed CMD entry v2.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -File "%~dp0gk.ps1" %*
exit /b %ERRORLEVEL%
