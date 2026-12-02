@echo off
rem Pulls the newest StealthCombatUI right now (after Setup-AutoUpdate.ps1 has been run once).
git -C "%LOCALAPPDATA%\StealthCombatUI" pull --ff-only
echo.
echo Updated. Type /reload in game to load it.
pause
