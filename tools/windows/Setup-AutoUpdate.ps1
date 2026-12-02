# StealthCombatUI - automatic updates from GitHub (Windows)
#
# What this does (safe to run again; it repairs a broken setup):
#   1. Clones the repository to %LOCALAPPDATA%\StealthCombatUI (needs Git for Windows).
#      Not Documents: on many PCs Documents is synced by OneDrive, which can leave files
#      "online only" where the game can't read them.
#   2. Moves your current AddOns\StealthCombatUI folder aside (to StealthCombatUI.old).
#      Your settings are safe: they live in the WTF folder, not in the addon folder.
#   3. Links AddOns\StealthCombatUI to the addon folder inside the clone, so the game
#      always loads whatever the clone has, and checks the addon can be read there.
#   4. Adds a scheduled task that pulls the newest version when you log in to Windows
#      and every hour after that.
#
# Run it from PowerShell:
#   powershell -ExecutionPolicy Bypass -File Setup-AutoUpdate.ps1
# If your game isn't in the default place, add:  -WowPath "D:\Games\World of Warcraft\_forever_"
# To go back to a plain copied folder:         -Undo
# Restart the game completely afterwards (a /reload doesn't pick up a changed addon folder).

param(
    [string]$WowPath = "C:\Program Files (x86)\World of Warcraft\_forever_",
    [string]$RepoUrl = "https://github.com/Roselaine1/StealthCombatUI.git",
    [string]$ClonePath = (Join-Path $env:LOCALAPPDATA "StealthCombatUI"),
    [switch]$Undo
)

$ErrorActionPreference = "Stop"

$addOns = Join-Path $WowPath "Interface\AddOns"
if (-not (Test-Path $addOns)) {
    Write-Host "Can't find $addOns. Run again with -WowPath pointing at your _forever_ folder." -ForegroundColor Red
    exit 1
}
$target = Join-Path $addOns "StealthCombatUI"
$source = Join-Path $ClonePath "StealthCombatUI"

# Removes only the link, never the files it points to.
function Remove-Link($path) { cmd /c rmdir "$path" | Out-Null }
function Is-Link($path) {
    $i = Get-Item $path -Force -ErrorAction SilentlyContinue
    return $i -and ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

if ($Undo) {
    if (Is-Link $target) { Remove-Link $target }
    Unregister-ScheduledTask -TaskName "StealthCombatUI update" -Confirm:$false -ErrorAction SilentlyContinue
    if (Test-Path $source) {
        Copy-Item $source $target -Recurse -Force
        Write-Host "AddOns\StealthCombatUI is a plain folder again (copied from the clone). Updates are off." -ForegroundColor Green
    } elseif (Test-Path (Join-Path $addOns "StealthCombatUI.old")) {
        Move-Item (Join-Path $addOns "StealthCombatUI.old") $target
        Write-Host "Put your old copy back. Updates are off." -ForegroundColor Green
    }
    exit 0
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "Git isn't installed. Get it from https://git-scm.com/download/win, then run this again." -ForegroundColor Red
    exit 1
}

# 1. Clone (or update an existing clone).
if (Test-Path (Join-Path $ClonePath ".git")) {
    Write-Host "Clone already there, updating it..."
    git -C $ClonePath pull --ff-only
} else {
    Write-Host "Cloning to $ClonePath ..."
    git clone $RepoUrl $ClonePath
}
if (-not (Test-Path (Join-Path $source "StealthCombatUI_Forever.toc"))) {
    Write-Host "The clone at $ClonePath has no StealthCombatUI\StealthCombatUI_Forever.toc. The download went wrong." -ForegroundColor Red
    exit 1
}

# 2 + 3. Replace the AddOns folder with a link into the clone (re-linking an old or broken link).
if (Is-Link $target) {
    Remove-Link $target
} elseif (Test-Path $target) {
    $backup = Join-Path $addOns "StealthCombatUI.old"
    if (Test-Path $backup) { Remove-Item $backup -Recurse -Force }
    Move-Item $target $backup
    Write-Host "Moved your old copy to AddOns\StealthCombatUI.old (delete it once everything works)."
}
New-Item -ItemType Junction -Path $target -Target $source | Out-Null

# Is the addon's .toc readable through the link, the way the game reads it?
$toc = Join-Path $target "StealthCombatUI_Forever.toc"
if (Test-Path $toc) {
    $line = Select-String -Path $toc -Pattern "^## Version: (.+)$" | Select-Object -First 1
    $version = if ($line) { $line.Matches[0].Groups[1].Value.Trim() } else { "?" }
    Write-Host "Linked AddOns\StealthCombatUI -> $source (version $version)."
} else {
    Write-Host "Linked, but $toc can't be read. Run this again with -Undo." -ForegroundColor Red
    exit 1
}

# 4. Pull at logon and every hour.
$action = New-ScheduledTaskAction -Execute "git.exe" -Argument "-C `"$ClonePath`" pull --ff-only"
$atLogon = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$hourly = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Hours 1)
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -Hidden
Register-ScheduledTask -TaskName "StealthCombatUI update" -Action $action -Trigger $atLogon, $hourly `
    -Settings $settings -Description "Pulls the newest StealthCombatUI from GitHub" -Force | Out-Null
Write-Host "Scheduled task 'StealthCombatUI update' set (at logon and every hour)."

Write-Host ""
Write-Host "Done. Restart the game completely (not just /reload) to see the addon." -ForegroundColor Green
