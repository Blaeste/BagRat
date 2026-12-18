-- Bag Rat 0.3.0 : banque et banque de guilde avec les mêmes fonctions que les sacs ; gris = marchand avec Hammer & Dust
local S = Sim()
local function check(c, m) if not c then error(m, 2) end end
local function said(text)
    for _, m in ipairs(S.chat) do if m:find(text, 1, true) then return true end end
    return false
end
-- faux Hammer & Dust : tissu -> HV, dague -> désenchanter, popo -> marchand
local ADVICE = { [2589] = "ah", [2140] = "de", [118] = "vendor" }
local function FakeHD()
    _G.HammerAndDust = {
        DE = { ItemInfo = function() return { sellPrice = 10 } end,
            Compare = function(_, link) return { best = ADVICE[tonumber(link:match("item:(%d+)"))] } end },
        Merchant = { IsEnchanter = function() return true end }, IsExcluded = function() return false end, On = function() end,
    }
end
local function fresh(saved)
    S.errors, S.chat, S.cursor, S.mouseOver, S.combat = {}, {}, nil, nil, false
    S.atGuild = false
    S:Setup()
    S:SetBag(1001, 98, 0); S:SetBag(1002, 98, 0); S:SetBag(1003, 98, 0)
    S.guildTabs = { { name = "Commun", icon = 133784 }, { name = "Raid", icon = 133785, deposit = false, withdraw = 0 },
        { name = "Officiers", icon = 133786, view = false } }
    S:Put(1001, 5, 2589, 20); S:Put(1001, 17, 4540, 3); S:Put(1001, 40, 3300, 2); S:Put(1001, 60, 2140, 1)
    S:Put(1001, 61, 2589, 5); S:Put(1001, 80, 118, 4); S:Put(1001, 98, 765, 7)
    S:Put(1002, 3, 19019, 1)
    local BR = S:LoadAddon(saved).BR
    S:Login()
    return BR
end
FakeHD()
local BR = fresh()
BagRatDB.settings.saleMode, BagRatDB.settings.view = "color", "single"

---------------------------------------------------------------- 1. gris et marchand pareils
BR.UI:Show("inventory"); S:Advance(0.2)
local junk, vendor = BagRatBag0Item4, BagRatBag0Item2              -- 3300 gris, 118 conseillé « marchand »
check(junk.brMark == "vendor" and vendor.brMark == "vendor", "même icône")
check(junk.brColor and junk.brColor == vendor.brColor, "même fond")
check(not junk._desat and not vendor._desat, "le gris n'est plus terni")
BR.Locks:Toggle(0, 4)
check(junk._desat and not junk.brColor, "gris verrouillé : gardé, donc terni et sans couleur")
BR.Locks:Toggle(0, 4)
BagRatDB.settings.saleMode = "off"; BR.UI:Refresh("inventory", true)
check(junk._desat, "sans les couleurs, le réglage « griser » reprend")
BagRatDB.settings.saleMode = "color"
local hd = HammerAndDust; _G.HammerAndDust = nil
BR.Sale:Clear(); BR.UI:Refresh("inventory", true)
check(junk._desat and junk.brMark == "vendor" and vendor.brMark == nil, "sans Hammer & Dust : comme avant")
_G.HammerAndDust = hd
BR.Sale:Clear(); BR.UI:Refresh("inventory", true)

---------------------------------------------------------------- 2. banque : couleurs et tri par zones
S:OpenBank()
check(BR.UI:IsShown("bank") and not BR.UI:IsShown("guild"), "banque seule")
check(BagRatBag6Item1.brColor == BR.Sale.COLOR.ah, "couleur dans la banque")
BR.Sort:Run("bank"); S:Advance(3)
check(not BR.Sort:IsRunning() and S:Get(6, 1).id == 765 and S:Get(6, 48).id == 2589, "banque triée par zones")
S:CloseBank()

---------------------------------------------------------------- 3. guilde : ouverture
S:OpenGuild()
S:AssertNoErrors("ouverture de la guilde")
local w = BR.UI.windows.guild
check(BR.UI:IsShown("guild") and BR.UI:IsShown("inventory"), "fenêtres guilde et sacs ouvertes")
check(GuildBankFrame:IsShown() and GuildBankFrame:GetParent() == BR.Blizzard.tiny, "fenêtre du jeu mise de côté, pas fermée")
local function btn(slot, tab) return _G["BagRatBag" .. (1000 + (tab or 1)) .. "Item" .. slot] end
check(btn(5) and btn(5):IsVisible() and btn(5)._count == 20, "contenu reçu après coup et affiché")
check(not btn(5)._isTemplate, "pas le gabarit des sacs")
check(btn(5).brColor == BR.Sale.COLOR.ah and btn(40).brColor == BR.Sale.COLOR.vendor and not btn(17).brColor, "couleurs")
check(#w.bagBar.buttons == 3, "un bouton par onglet")
check(not next(BR.char.bank[1001] or {}) and not BR.char.bags[1001], "rien de la guilde n'est enregistré avec le personnage")
local free, total = BR.Data:FreeSpace(w:Bags())
check(total == 98 and free == 91, "place libre de l'onglet")

---------------------------------------------------------------- 4. clics
btn(5)._scripts.OnEnter(btn(5))
check(S.guildTip[1] == 1 and S.guildTip[2] == 5, "infobulle de guilde")
btn(17)._scripts.OnClick(btn(17), "RightButton")
check(S.guildStored[1] == 1 and S.guildStored[2] == 17, "clic droit : retirer")
btn(17)._scripts.OnClick(btn(17), "LeftButton")
check(S.cursor and S.cursor[1] == 1001, "clic gauche : prendre")
btn(18)._scripts.OnClick(btn(18), "LeftButton"); S:Advance(0.5)
check(not S.cursor and S:Get(1001, 18).id == 4540 and not S:Get(1001, 17), "reposer ailleurs")
C_Container.PickupContainerItem(0, 3)
btn(17)._scripts.OnReceiveDrag(btn(17)); S:Advance(0.5)
check(S:Get(1001, 17) and S:Get(1001, 17).id == 4540 and not S:Get(0, 3), "déposer depuis les sacs")

---------------------------------------------------------------- 5. cadenas, recherche, vue catégories
BR.Locks:Toggle(1001, 17)
check(btn(17).brLock:IsShown(), "cadenas")
BR.UI:SetSearch("q:>=5"); BR.UI:SetSearch("")
BR.UI:SetView("categories"); S:Advance(0.2)
check(w.plan.view == "categories" and #w.plan.sections > 1, "vue catégories")
PickupGuildBankItem(1, 5); BR.Drop.lastBag, BR.Drop.lastSlot = 1001, 5; BR.Drop:Update()
check(w.dropLayer and w.dropLayer:IsShown(), "calque de rangement dans la guilde")
ClearCursor(); BR.Drop:Update()
check(not w.dropLayer:IsShown(), "calque caché")
BR.UI:SetView("single"); S:Advance(0.2)

---------------------------------------------------------------- 6. tri : confirmation, verrou, zones
local function count() local n = 0; for s = 1, 98 do local x = S:Get(1001, s); if x then n = n + x.count end end; return n end
local before = count()
S.guildPicks = 0
BR.Sort:Run("guild")
check(not BR.Sort:IsRunning() and S.guildPicks == 0 and said("Reclique pour confirmer"), "premier clic : avertissement seulement")
BR.Sort:Run("guild"); check(BR.Sort:IsRunning(), "deuxième clic : tri")
S:Advance(30)
S:AssertNoErrors("tri de guilde")
check(not BR.Sort:IsRunning(), "tri fini")
check(count() == before, "rien perdu")
check(S:Get(1001, 17).id == 4540 and BR.Locks:IsSlotLocked(1001, 17), "objet verrouillé resté en place")
check(S:Get(1001, 98).id == 3300 or S:Get(1001, 98).id == 118, "zone à vendre au bout")
check(S:Get(1001, 1) and not S:Get(1001, 50), "places libres au milieu")
S.guildPicks = 0; BR.Sort:Run("guild"); S:Advance(3)
check(S.guildPicks == 0, "déjà trié : rien ne bouge")

---------------------------------------------------------------- 7. onglets et droits
BR.Guild:Select(1003)
check(BR.Guild:Current() == 1001, "onglet interdit : refusé")
BR.Guild:Select(1002); S:Advance(0.6)
check(S.guildTab == 2 and btn(3, 2) and btn(3, 2):IsVisible() and not btn(5):IsVisible(), "changement d'onglet")
check(BR.Locks:IsSlotLocked(1001, 17), "cadenas de l'autre onglet gardé")
BR.Sort:Run("guild"); check(not BR.Sort:IsRunning() and said("pas le droit de ranger"), "pas de tri sans les droits")
for _, b in ipairs(w.bagBar.buttons) do b._scripts.OnEnter(b) end
BR.Guild:Select(1001); S:Advance(0.6)
BR.Sort:Run("guild"); check(not BR.Sort:IsRunning(), "la confirmation ne survit pas au changement d'onglet")

---------------------------------------------------------------- 8. fenêtre du jeu, fermeture, tri coupé
S.guildCloses = 0
BR.Blizzard.ShowGameGuild()
check(S.guildCloses == 0 and BR.atGuild and not BR.UI:IsShown("guild"), "fenêtre du jeu sans quitter le coffre")
check(GuildBankFrame:GetParent() == UIParent, "cadre du jeu rendu")
S:CloseGuild(); S:Advance(0.2)
S:OpenGuild()
check(BR.UI:IsShown("guild") and GuildBankFrame:GetParent() == BR.Blizzard.tiny, "visite suivante : Bag Rat de nouveau")
S:Put(1001, 50, 2589, 1); S:Fire("GUILDBANKBAGSLOTS_CHANGED"); S:Advance(0.2)
BR.Sort:Run("guild"); BR.Sort:Run("guild"); S:Advance(0.15)
S.guildCloses = 0
BR.UI:Hide("guild"); S:Advance(0.2)
check(S.guildCloses == 1 and not BR.atGuild, "fermer notre fenêtre quitte le coffre")
check(not BR.Sort:IsRunning(), "tri coupé à la fermeture")
S:Advance(5)
check(BR.Locks:IsSlotLocked(1001, 17), "cadenas de guilde gardé loin du coffre")
S:AssertNoErrors("fermeture")

---------------------------------------------------------------- 9. Bagnon présent, ou fonctions absentes : on ne prend rien
S.loadedAddons = { Bagnon = true }
BR = fresh(); S:OpenGuild()
check(not BR.UI:IsShown("guild") and GuildBankFrame:GetParent() == UIParent, "Bagnon garde la guilde")
S:CloseGuild()
S.loadedAddons = nil
local q = QueryGuildBankTab; _G.QueryGuildBankTab = nil
BR = fresh(); S:OpenGuild()
check(not BR.UI:IsShown("guild") and not BR.atGuild, "API absente : fenêtre du jeu")
S:CloseGuild(); _G.QueryGuildBankTab = q
S:AssertNoErrors("fin")
_G.HammerAndDust = nil
