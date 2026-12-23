-- Bag Rat : catégories. Get(rec) est pur et rapide : aucune API, seulement les champs de rec.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Categories = {}
BR.Categories = Categories

-- ordre d'affichage ; label = clé française, traduite à l'affichage par L[label]
Categories.list = {
    { key = "new",        label = "Nouveaux" },
    { key = "equipment",  label = "Équipement" },
    { key = "consumable", label = "Consommables" },
    { key = "reagent",    label = "Composants / métiers" },
    { key = "quest",      label = "Quête" },
    { key = "ammo",       label = "Munitions" },
    { key = "recipe",     label = "Recettes" },
    { key = "container",  label = "Sacs" },
    { key = "keys",       label = "Clés" },
    { key = "misc",       label = "Divers" },
    { key = "junk",       label = "Gris" },
}

-- accès direct par clé : Categories.byKey.junk.label, Categories.byKey.junk.order
Categories.byKey = {}
for i, c in ipairs(Categories.list) do
    c.order = i
    Categories.byKey[c.key] = c
end

-- libellé traduit d'une catégorie
function Categories:Label(key)
    local c = self.byKey[key]
    return c and L[c.label] or tostring(key)
end

-- classID -> catégorie (Enum.ItemClass : 0 consommable, 1 sac, 5 composant, 6 projectile,
-- 7 artisanat, 9 recette, 12 quête, 13 clé)
local BY_CLASS = {
    [0] = "consumable",
    [1] = "container",
    [5] = "reagent",
    [6] = "ammo",
    [7] = "reagent",
    [9] = "recipe",
    [12] = "quest",
    [13] = "keys",
}

local function showNew()
    local db = BR.db
    if not db or not db.settings then return true end
    return db.settings.showNew ~= false
end

local function isEquipLoc(loc)
    return loc ~= nil and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
end

-- arme, armure ou bijou que l'on peut porter
function Categories:IsGear(rec)
    return rec ~= nil and (rec.classID == 2 or rec.classID == 4) and isEquipLoc(rec.equipLoc)
end

-- asOld = ignorer la marque « nouveau » (objet verrouillé)
function Categories:Get(rec, asOld)
    if not rec then return nil end
    if rec.isNew and not asOld and showNew() then return "new" end
    if rec.isQuest or rec.questID or rec.startsQuest or rec.classID == 12 then return "quest" end
    if rec.isJunk then return "junk" end
    if self:IsGear(rec) then return "equipment" end
    return BY_CLASS[rec.classID] or "misc"
end
