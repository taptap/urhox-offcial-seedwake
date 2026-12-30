@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Play.ps1" %*
rem Started with a double click, the window would close before the reason can be read.
if errorlevel 1 if "%~1"=="" pause
