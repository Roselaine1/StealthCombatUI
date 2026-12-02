# StealthCombatUI - load the addon from your GitHub Desktop clone (Windows, run once)
#
# The addon sits in the StealthCombatUI\ subfolder of this repository, so GitHub Desktop can't
# clone it straight into AddOns. Instead:
#   1. In GitHub Desktop: File > Clone repository > Roselaine1/StealthCombatUI, and set Local path to
#      %LOCALAPPDATA%\StealthCombatUI  (not Documents: OneDrive can leave files "online only",
#      where the game can't read them).
#   2. Run this once. It moves your current AddOns\StealthCombatUI aside (to StealthCombatUI.old)
#      and links AddOns\StealthCombatUI to the addon folder inside the clone.
#   3. To update: GitHub Desktop > Fetch origin > Pull origin, then /reload in game.
#
# It also removes the old automatic-update tasks ("StealthCombatUI update" and
# "Rose's WoW addons update") if an earlier setup added them. Nothing runs on a schedule.
#
# Run it from PowerShell:
#   powershell -ExecutionPolicy Bypass -File Link-Addon.ps1
# If your game isn't in the default place, add:  -WowPath "D:\Games\World of Warcraft\_forever_"
# To go back to a plain copied folder:         -Undo
# Your settings are safe either way: they live in the WTF folder, not in the addon folder.
# Restart the game completely afterwards (a /reload doesn't pick up a changed addon folder).

param(
    [string]$WowPath = "C:\Program Files (x86)\World of Warcraft\_forever_",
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
    if (Test-Path $source) {
        Copy-Item $source $target -Recurse -Force
        Write-Host "AddOns\StealthCombatUI is a plain folder again (copied from the clone)." -ForegroundColor Green
    } elseif (Test-Path (Join-Path $addOns "StealthCombatUI.old")) {
        Move-Item (Join-Path $addOns "StealthCombatUI.old") $target
        Write-Host "Put your old copy back." -ForegroundColor Green
    }
    exit 0
}

# Old automatic-update tasks from earlier setups: remove them
foreach ($task in "StealthCombatUI update", "Rose's WoW addons update") {
    if (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $task -Confirm:$false
        Write-Host "Removed the old scheduled task '$task'."
    }
}

# 1. The GitHub Desktop clone has to be there first.
if (-not (Test-Path (Join-Path $source "StealthCombatUI_Forever.toc"))) {
    Write-Host "No clone at $ClonePath yet." -ForegroundColor Yellow
    Write-Host "In GitHub Desktop: File > Clone repository > Roselaine1/StealthCombatUI, Local path $ClonePath"
    Write-Host "Then run this again. (Cloned somewhere else? Add -ClonePath ""that folder"".)"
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

Write-Host ""
Write-Host "Done. Restart the game completely (not just /reload) to see the addon." -ForegroundColor Green
Write-Host "To update later: GitHub Desktop > Fetch origin > Pull origin, then /reload in game."
