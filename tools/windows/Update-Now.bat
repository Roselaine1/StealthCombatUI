@echo off
rem Pulls the newest StealthCombatUI right now (after Setup-AutoUpdate.ps1 has been run once).
for /f "usebackq delims=" %%D in (`powershell -NoProfile -Command "[Environment]::GetFolderPath('MyDocuments')"`) do set DOCS=%%D
git -C "%DOCS%\StealthCombatUI" pull --ff-only
echo.
echo Updated. Type /reload in game to load it.
pause
