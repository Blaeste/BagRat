-- Bag Rat : niveau d'objet sur les icônes d'équipement (sacs, banque, guilde)
local S = Sim()
local function check(c, m) if not c then error(m, 2) end end
S.items[45] = { "Chemise", 1, 1, 4, 0, "INVTYPE_BODY", 1, 1, 0, "Armure", "Divers", 135009 }
S.items[2947] = { "Petit couteau de lancer", 1, 3, 2, 16, "INVTYPE_THROWN", 200, 1, 0, "Arme", "Lancer", 135426 }
local colors = ITEM_QUALITY_COLORS
_G.ITEM_QUALITY_COLORS = { [1] = { r = 1, g = 1, b = 1 }, [2] = { r = 0.1, g = 1, b = 0 }, [3] = { r = 0, g = 0.4, b = 0.9 }, [5] = { r = 1, g = 0.5, b = 0 } }

S:Setup({ empty = true })
S:Put(0, 1, 6070); S:Put(0, 2, 2140); S:Put(0, 3, 118, 4); S:Put(0, 4, 2589, 20); S:Put(0, 5, 45); S:Put(0, 6, 2947, 50)
S:Put(0, 7, 19019); S.itemsUncached[19019] = true
S:Put(6, 1, 6070)
S:SetBag(1001, 98, 0); S.guildTabs = { { name = "Commun", icon = 133784 } }; S:Put(1001, 5, 2140, 1)
local BR = S:LoadAddon().BR
S:Login()
BR.UI:Show("inventory"); BR.UI:SetView("single"); S:Advance(0.2)

local function level(b) return b.brLevel:IsShown() and b.brLevel:GetText() or nil end
local function anchor(b) return #b.brLevel._points == 1 and (b.brLevel:GetPoint()) end
local function set(v) BagRatDB.settings.itemLevel = v; BR.UI:Refresh("inventory", true) end
local color
local fs = BagRatBag0Item1.brLevel
fs.SetTextColor = function(_, r, g, b) color = { r, g, b } end

check(BagRatDB.settings.itemLevel == "right", "activé par défaut, à droite")
check(level(BagRatBag0Item1) == 24 and level(BagRatBag0Item2) == 12, "armure et arme : niveau affiché")
check(anchor(BagRatBag0Item1) == "BOTTOMRIGHT", "coin bas droit")
BR.ItemButtons:Update(BagRatBag0Item1)
check(color[1] == 0 and color[3] == 0.9, "couleur de la qualité (rare)")
check(not level(BagRatBag0Item3) and not level(BagRatBag0Item4), "consommable et composant : rien")
check(not level(BagRatBag0Item5) and not level(BagRatBag0Item6), "chemise, et pile d'armes de jet : rien")
check(not level(BagRatBag0Item8), "place vide : rien")

-- info en retard : rien, puis le niveau dès que le jeu répond
check(BR.Data:GetItem(0, 7).pending and not level(BagRatBag0Item7), "objet pas encore connu du jeu : rien")
S:CacheItem(19019); S:Advance(0.6)
check(level(BagRatBag0Item7) == 80, "niveau affiché à la réception")

-- options
set("left"); check(anchor(BagRatBag0Item1) == "BOTTOMLEFT", "à gauche")
set("center"); check(anchor(BagRatBag0Item1) == "BOTTOM", "au centre")
set("off"); check(not level(BagRatBag0Item1) and not level(BagRatBag0Item7), "masqué")
set("right"); check(level(BagRatBag0Item1) == 24 and anchor(BagRatBag0Item1) == "BOTTOMRIGHT", "remis à droite")
BR.Options:Toggle()
local n = 0
for _, p in ipairs(BR.Options.frame.pills) do
    if p.key == "itemLevel" then n = n + 1; if p.value == "off" then p._scripts.OnClick(p) end end
end
check(n == 4 and BagRatDB.settings.itemLevel == "off" and not level(BagRatBag0Item1), "choix dans la fenêtre d'options")
set("right"); BR.Options:Toggle()

-- l'objet part : le chiffre aussi ; aucun appel au jeu en plus pour un simple rafraîchissement
local calls, real = 0, C_Item.GetDetailedItemLevelInfo
C_Item.GetDetailedItemLevelInfo = function(x) calls = calls + 1; return real(x) end
C_Container.PickupContainerItem(0, 1); C_Container.PickupContainerItem(0, 10); S:Advance(0.6)
check(not level(BagRatBag0Item1) and level(BagRatBag0Item10) == 24, "le niveau suit l'objet déplacé")
BR.UI:Refresh("inventory", true)
check(calls == 0, "niveau gardé en mémoire : aucun appel de plus")
C_Item.GetDetailedItemLevelInfo = real

S:OpenBank(); S:Advance(0.3)
check(level(BagRatBag6Item1) == 24, "banque")
S:CloseBank()
S:OpenGuild(); S:Advance(0.3)
check(level(BagRatBag1001Item5) == 12, "banque de guilde")
S:CloseGuild()
for _, view in ipairs({ "categories", "single" }) do
    BR.UI:SetView(view)
    check(level(BagRatBag0Item10) == 24, "vue " .. view)
end
S:AssertNoErrors("niveau d'objet")
_G.ITEM_QUALITY_COLORS = colors
