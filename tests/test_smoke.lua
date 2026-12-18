-- vérifie que le lanceur marche et que la locale se charge
local ns = {}
GetLocale = function() return "frFR" end
LoadAddonFile("Locale.lua", ns)
assert(ns.L["Bonjour"] == "Bonjour", "clé FR renvoyée telle quelle")
