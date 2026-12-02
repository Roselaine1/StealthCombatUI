# StealthCombatUI — automatic updates from GitHub (Windows)
#
# What this does, once:
#   1. Clones the repository to Documents\StealthCombatUI (needs Git for Windows).
#   2. Moves your current AddOns\StealthCombatUI folder aside (to StealthCombatUI.old).
#      Your settings are safe: they live in the WTF folder, not in the addon folder.
#   3. Links AddOns\StealthCombatUI to the addon folder inside the clone, so the game
#      always loads whatever the clone has.
#   4. Adds a scheduled task that pulls the newest version when you log in to Windows
#      and every hour after that.
#
# Run it from PowerShell:
#   powershell -ExecutionPolicy Bypass -File Setup-AutoUpdate.ps1
# If your game isn't in the default place, add:  -WowPath "D:\Games\World of Warcraft\_forever_"

param(
    [string]$WowPath = "C:\Program Files (x86)\World of Warcraft\_forever_",
    [string]$RepoUrl = "https://github.com/Roselaine1/StealthCombatUI.git",
    [string]$ClonePath = (Join-Path ([Environment]::GetFolderPath("MyDocuments")) "StealthCombatUI")
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "Git isn't installed. Get it from https://git-scm.com/download/win, then run this again." -ForegroundColor Red
    exit 1
}

$addOns = Join-Path $WowPath "Interface\AddOns"
if (-not (Test-Path $addOns)) {
    Write-Host "Can't find $addOns. Run again with -WowPath pointing at your _forever_ folder." -ForegroundColor Red
    exit 1
}

# 1. Clone (or update an existing clone). The first time, Git asks you to sign in to GitHub
#    in a browser window, because the repository is private; it remembers you after that.
if (Test-Path (Join-Path $ClonePath ".git")) {
    Write-Host "Clone already there, updating it..."
    git -C $ClonePath pull --ff-only
} else {
    Write-Host "Cloning to $ClonePath ..."
    git clone $RepoUrl $ClonePath
}

# 2 + 3. Replace the AddOns folder with a link into the clone.
$target = Join-Path $addOns "StealthCombatUI"
$source = Join-Path $ClonePath "StealthCombatUI"
$item = Get-Item $target -ErrorAction SilentlyContinue
if ($item -and $item.LinkType -eq "Junction") {
    Write-Host "AddOns\StealthCombatUI is already linked."
} else {
    if ($item) {
        $backup = Join-Path $addOns "StealthCombatUI.old"
        if (Test-Path $backup) { Remove-Item $backup -Recurse -Force }
        Move-Item $target $backup
        Write-Host "Moved your old copy to AddOns\StealthCombatUI.old (delete it once everything works)."
    }
    New-Item -ItemType Junction -Path $target -Target $source | Out-Null
    Write-Host "Linked AddOns\StealthCombatUI -> $source"
}

# 4. Pull at logon and every hour.
$action = New-ScheduledTaskAction -Execute "git.exe" -Argument "-C `"$ClonePath`" pull --ff-only"
$atLogon = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$hourly = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Hours 1)
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -Hidden
Register-ScheduledTask -TaskName "StealthCombatUI update" -Action $action -Trigger $atLogon, $hourly `
    -Settings $settings -Description "Pulls the newest StealthCombatUI from GitHub" -Force | Out-Null
Write-Host "Scheduled task 'StealthCombatUI update' added (at logon and every hour)."

Write-Host ""
Write-Host "Done. In game, type /reload after an update to load it." -ForegroundColor Green
