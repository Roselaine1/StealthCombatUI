-- luacheck settings for StealthCombatUI (run: luacheck StealthCombatUI)
-- Finds unused variables and functions, unreachable code and shadowed names.
-- WoW's API is all globals, so globals aren't checked.
std = "lua51"
allow_defined = true
global = false
unused_args = false
max_line_length = false
ignore = { "43", "213", "542" } -- shadowed upvalues, unused loop variables, empty if-branches
exclude_files = { "StealthCombatUI/*Data.lua" }
