-- tests des catégories (BR.Categories:Get) : pur, sans API
local ns = {}
GetLocale = function() return "enUS" end
LoadAddonFile("Locale.lua", ns)
LoadAddonFile("Locales/enUS_Core.lua", ns)
ns.BR = { db = { settings = { showNew = true } } }
LoadAddonFile("Categories.lua", ns)
local C = ns.BR.Categories

local function check(cond, msg) if not cond then error(msg, 2) end end
local function get(rec) return C:Get(rec) end

-- liste : ordre et clés du contrat
local keys = {}
for i, c in ipairs(C.list) do keys[i] = c.key end
check(table.concat(keys, ",") == "new,equipment,consumable,reagent,quest,ammo,recipe,container,keys,misc,junk",
    "ordre des catégories : " .. table.concat(keys, ","))
check(C.byKey.junk.order == 11, "byKey + order")
check(C:Label("junk") == "Junk" and C:Label("reagent") == "Reagents / trade goods", "libellés anglais")

check(get(nil) == nil, "rec nil")

-- règles de base
check(get({ classID = 2, equipLoc = "INVTYPE_WEAPON", quality = 3 }) == "equipment", "arme")
check(get({ classID = 4, equipLoc = "INVTYPE_HEAD", quality = 2 }) == "equipment", "armure")
check(get({ classID = 4, equipLoc = "", quality = 2 }) == "misc", "armure non équipable -> divers")
check(get({ classID = 4, equipLoc = "INVTYPE_NON_EQUIP_IGNORE" }) == "misc", "jeton d'armure -> divers")
check(get({ classID = 0 }) == "consumable", "consommable")
check(get({ classID = 7 }) == "reagent", "artisanat")
check(get({ classID = 5 }) == "reagent", "composant")
check(get({ classID = 6 }) == "ammo", "munitions")
check(get({ classID = 9 }) == "recipe", "recette")
check(get({ classID = 1 }) == "container", "sac")
check(get({ classID = 13 }) == "keys", "clé")
check(get({ classID = 15 }) == "misc", "divers")
check(get({}) == "misc", "rien de connu -> divers")

-- priorités : nouveau > quête > gris > le reste
check(get({ classID = 12 }) == "quest", "classID 12 = quête")
check(get({ classID = 0, isQuest = true }) == "quest", "isQuest")
check(get({ classID = 2, equipLoc = "INVTYPE_WEAPON", quality = 0, isJunk = true }) == "junk", "arme grise -> gris")
check(get({ classID = 7, isJunk = true, isNew = true }) == "new", "nouveau passe avant gris")
check(get({ classID = 12, isNew = true }) == "new", "nouveau passe avant quête")
check(get({ isQuest = true, isJunk = true }) == "quest", "quête passe avant gris")

-- option « nouveaux objets » coupée
ns.BR.db.settings.showNew = false
check(get({ classID = 7, isNew = true }) == "reagent", "showNew = false : catégorie normale")
ns.BR.db = nil
check(get({ classID = 7, isNew = true }) == "new", "sans base : showNew par défaut")
