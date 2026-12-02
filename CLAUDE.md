# Notes for Claude (from Rose)

These apply to every chat that works on this repository.

- **Rose updates her addons with GitHub Desktop** (Fetch origin, then Pull origin, then `/reload` or a game restart). There is no automatic updater, and she doesn't want one.
- **Never add anything that runs on its own or runs downloaded code**: no scheduled tasks, no background updaters, no `Invoke-RestMethod`/`irm` piped into `scriptblock`/`iex`, no hidden PowerShell, no `-ExecutionPolicy Bypass` installers. On 2026-12-01 an hourly updater built that way was blocked by Windows Defender as a Trojan, and it was removed from all three repos (ArtisanLedger, StealthCombatUI, TidesAloft).
- **Keep the addon installable from a GitHub Desktop clone.** The addon lives in the `StealthCombatUI/` subfolder. Rose's clone is at `%LOCALAPPDATA%\StealthCombatUI`, and `tools/windows/Link-Addon.ps1` links `AddOns\StealthCombatUI` to that subfolder once. Keep the addon folder name and that layout, or update the script.
- **Other chats push here too.** Fetch before you push, rebase your commits on top, and never force-push over someone else's work. The release workflow may add "Version x.y.z [skip ci]" commits after a push.
