-- tests de Data : lecture des sacs, types de sacs, icônes, recs réutilisés, objets en attente, V2
local function check(cond, msg) if not cond then error(msg, 2) end end

-- bouchons d'API ----------------------------------------------------------
function CreateFrame()
    local f = { scripts = {}, events = {} }
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    return f
end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function runTimers()
    local list = timers; timers = {}
    for _, fn in ipairs(list) do fn() end
end
geterrorhandler = function() return function(e) error(e) end end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
GetLocale = function() return "frFR" end
GetRealmName = function() return "Forever" end
UnitName = function() return "Ratounet" end
GetMoney = function() return 0 end
InCombatLockdown = function() return false end
time = os.time
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
BACKPACK_CONTAINER, BANK_CONTAINER = 0, -1
Enum = { BankType = { Character = 0 }, BagIndex = { ReagentBag = 5 }, PlayerInteractionType = { Banker = 8 } }
C_Bank = { FetchPurchasedBankTabData = function()
    return { { ID = 6, name = "", icon = 134400 }, { ID = 7, name = "Butin", icon = 5555 } }
end }

-- monde simulé : [bag] = { size, family, items = { [slot] = {id, count, quality, ...} } }
local world = {
    [0] = { size = 4, family = 0, items = {
        [1] = { id = 100, count = 1, quality = 4 },               -- épée épique
        [2] = { id = 200, count = 5, quality = 0 },               -- gris
        [4] = { id = 300, count = 1, quality = 1, quest = true }, -- objet de quête
    } },
    [1] = { size = 2, family = 1, items = {} },          -- carquois
    [2] = { size = 2, family = 32, items = {} },         -- sac d'herbes
    [3] = { size = 2, family = 4 + 0, items = {} },      -- sac d'âmes
    [4] = { size = 2, family = 2048, items = {} },       -- famille inconnue
    [5] = { size = 14, family = 0, items = {} },         -- sac de composants
    [6] = { size = 3, family = 0, items = { [2] = { id = 400, count = 20, quality = 1 } } },
    [7] = { size = 3, family = 0, items = {} },
}
local ITEMS = {
    [100] = { "Épée de feu", 4, 50, 45, "Arme", "Épées", 1, "INVTYPE_WEAPON", 2, 3 },
    [200] = { "Dent cassée", 0, 1, 1, "Divers", "Camelote", 20, "", 15, 0 },
    [300] = { "Lettre scellée", 1, 1, 1, "Quête", "Quête", 1, "", 12, 0 },
    [400] = { "Pacifique", 1, 1, 1, "Artisanat", "Herbe", 200, "", 7, 9 },
    [500] = { "Mystère", 3, 10, 1, "Divers", "Divers", 1, "", 15, 0 },
}
local notReady = {}   -- itemID -> true : GetItemInfo renvoie nil
local function link(id) return "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. ITEMS[id][1] .. "]|h|r" end

C_Container = {
    GetContainerNumSlots = function(bag) return world[bag] and world[bag].size or 0 end,
    GetContainerNumFreeSlots = function(bag)
        local w = world[bag]; if not w then return 0, 0 end
        local n = 0; for _ in pairs(w.items) do n = n + 1 end
        return w.size - n, w.family
    end,
    GetContainerItemInfo = function(bag, slot)
        local it = world[bag] and world[bag].items[slot]
        if not it then return nil end
        return { itemID = it.id, hyperlink = link(it.id), iconFileID = 1000 + it.id, stackCount = it.count,
            quality = it.quality, isLocked = false, isBound = it.id == 100, hasNoValue = false }
    end,
    GetContainerItemQuestInfo = function(bag, slot)
        local it = world[bag].items[slot]
        return { isQuestItem = it.quest or false, questID = it.quest and 77 or nil, isActive = it.quest or false }
    end,
    ContainerIDToInventoryID = function(bag) return 30 + bag end,
    GetBagName = function(bag) return bag == 1 and "Carquois léger" or nil end,
}
GetInventoryItemLink = function(_, inv) return inv == 31 and "|Hitem:9|h[Carquois léger]|h" or nil end
GetInventoryItemTexture = function(_, inv) if inv == 31 then return 4242 end return nil end
C_Item = {
    GetItemInfo = function(l)
        local id = tonumber(l:match("item:(%d+)"))
        if notReady[id] then return nil end
        local t = ITEMS[id]
        return t[1], l, t[2], t[3], t[4], t[5], t[6], t[7], t[8], 1, 10, t[9], t[10]
    end,
    GetItemInfoInstant = function(id)
        local t = ITEMS[id]
        return id, t[5], t[6], t[8], 1000 + id, t[9], t[10]
    end,
    GetItemFamily = function(id) return id == 400 and 32 or 0 end,
    GetDetailedItemLevelInfo = function() return 52 end,
}
C_NewItems = { IsNewItem = function(bag, slot) return bag == 0 and slot == 1 end }

-- chargement --------------------------------------------------------------
local ns = {}
LoadAddonFile("Locale.lua", ns)
LoadAddonFile("Locales/enUS_Core.lua", ns)
LoadAddonFile("Core.lua", ns)
LoadAddonFile("Guild.lua", ns)
LoadAddonFile("Data.lua", ns)
local BR, D = ns.BR, ns.BR.Data
local core = BR.eventFrame
local function event(e, ...) core.scripts.OnEvent(core, e, ...) end

local changes = {}
BR:On("BAGS_CHANGED", function(_, set) local c = {}; for b in pairs(set) do c[b] = true end; changes[#changes + 1] = c end)

BagRatDB = nil
event("ADDON_LOADED", "BagRat")
event("PLAYER_LOGIN")
check(#changes == 1, "un lot au login")

-- types de sacs
check(D:GetBag(0).kind == "backpack", "sac à dos")
check(D:GetBag(1).kind == "quiver", "carquois (famille 1)")
check(D:GetBag(2).kind == "herb", "herbes (famille 32)")
check(D:GetBag(3).kind == "soul", "âmes (famille 4)")
check(D:GetBag(4).kind == "special", "famille inconnue -> special")
check(D:GetBag(5).kind == "reagent", "sac 5 = composants")
check(D:KindOf(2, 0) == "bag", "sac normal")
check(D:KindOf(3, 1024) == "mining" and D:KindOf(3, 512) == "gem" and D:KindOf(3, 8) == "leather", "familles")
check(D:KindOf(3, 64) == "enchant" and D:KindOf(3, 128) == "engineering" and D:KindOf(3, 2) == "ammo", "familles 2")
check(D:KindOf(3, 256) == "keyring", "famille clés")
KEYRING_CONTAINER = -2
check(D:KindOf(-2, 0) == "keyring", "trousseau")
KEYRING_CONTAINER = nil

-- icônes et noms de sacs : jamais nil
for bag = 0, 5 do
    local b = D:GetBag(bag)
    check(b.icon ~= nil and b.icon ~= 134400, "icône du sac " .. bag)
    check(type(b.name) == "string" and b.name ~= "", "nom du sac " .. bag)
end
check(D:GetBag(1).icon == 4242 and D:GetBag(1).name == "Carquois léger", "icône et nom du sac porté")
check(D:GetBag(1).link and D:GetBag(1).link:find("item:9"), "lien du sac porté")
check(D:GetBag(0).name == "Sac à dos", "nom du sac à dos")

-- banque loin du banquier : vide mais jamais nil
local b6 = D:GetBag(6)
check(b6.size == 0 and b6.icon and b6.kind == "bank", "onglet non lu loin de la banque")

-- objets
local r = D:GetItem(0, 1)
check(r and r.itemID == 100 and r.name == "Épée de feu" and r.quality == 4, "rec de l'épée")
check(r.bag == 0 and r.slot == 1 and r.count == 1 and r.icon == 1100, "rec : position, nombre, icône")
check(r.classID == 2 and r.subClassID == 3 and r.equipLoc == "INVTYPE_WEAPON", "rec : classe")
check(r.ilvl == 52, "ilvl détaillé pour l'équipement")
check(r.isBound and r.isNew and not r.isJunk and not r.pending, "rec : lié, nouveau")
check(r.itemType == "Arme" and r.itemSubType == "Épées", "rec : type et sous-type")
check(r.maxStack == 1 and r.sellPrice == 10 and r.reqLevel == 45, "rec : divers")
check(D:GetItem(0, 2).isJunk and D:GetItem(0, 2).count == 5, "gris")
check(D:GetItem(0, 3) == nil, "emplacement vide -> nil")
check(D:GetItem(0, 4).isQuest and D:GetItem(0, 4).questID == 77 and D:GetItem(0, 4).questActive, "quête")
check(D:GetItem(9, 1) == nil, "sac inconnu -> nil")

-- recs réutilisés
local rec01 = D:GetItem(0, 1)
event("BAG_UPDATE", 0); event("BAG_UPDATE_DELAYED")
check(D:GetItem(0, 1) == rec01, "même table rec après un nouveau scan")
world[0].items[3] = { id = 500, count = 2, quality = 3 }
world[0].items[1] = nil
event("BAG_UPDATE", 0); event("BAG_UPDATE_DELAYED")
check(D:GetItem(0, 1) == nil, "emplacement vidé")
world[0].items[1] = { id = 200, count = 3, quality = 0 }
event("BAG_UPDATE", 0); event("BAG_UPDATE_DELAYED")
check(D:GetItem(0, 1) == rec01 and rec01.itemID == 200 and rec01.isJunk, "rec réutilisé pour un autre objet")
check(rec01.ilvl == 1 and rec01.equipLoc == "" and rec01.name == "Dent cassée", "champs remplacés")
check(rec01.classID == 15, "classe remplacée")
runTimers()

-- objet pas encore connu du serveur : pending, puis regroupement
notReady[500] = true
D:ClearInfoCache()
changes = {}
event("BAG_UPDATE", 0); event("BAG_UPDATE_DELAYED")
local r3 = D:GetItem(0, 3)
check(r3.pending and r3.name == "Mystère" and r3.classID == 15, "pending : nom tiré du lien, classe instantanée")
check(D:HasPending(), "objet en attente noté")
runTimers()
changes = {}
notReady[500] = nil
for _ = 1, 20 do event("GET_ITEM_INFO_RECEIVED", 500, true) end   -- pas notre frame : rien
D.eventFrame.scripts.OnEvent(D.eventFrame, "GET_ITEM_INFO_RECEIVED", 999, true)
check(#timers == 0, "objet inconnu de nous : rien")
for _ = 1, 20 do D.eventFrame.scripts.OnEvent(D.eventFrame, "GET_ITEM_INFO_RECEIVED", 500, true) end
check(#changes == 0 and #timers == 1, "rafale regroupée sur un minuteur")
runTimers()
check(#changes == 1 and changes[1][0], "un seul BAGS_CHANGED pour la rafale")
check(not D:GetItem(0, 3).pending and D:GetItem(0, 3).ilvl == 10, "infos complètes après réception")
check(not D:HasPending(), "plus rien en attente")

-- place libre
local free, total, byKind = D:FreeSpace(BR:InventoryBags())
check(total == 4 + 2 + 2 + 2 + 2 + 14, "total : " .. total)
check(free == total - 4, "libre : " .. free)
check(byKind.quiver.free == 2 and byKind.reagent.total == 14 and byKind.backpack.free == 0, "par type de sac")

-- itérateur dans l'ordre physique
local seen = {}
for bag, slot, rec in D:AllSlots({ 0, 1 }) do seen[#seen + 1] = bag .. ":" .. slot .. (rec and "*" or "") end
check(table.concat(seen, " ") == "0:1* 0:2* 0:3* 0:4* 1:1 1:2", "AllSlots : " .. table.concat(seen, " "))
local n = 0
for _ in D:AllSlots({}) do n = n + 1 end
check(n == 0, "AllSlots vide")

-- V2
local c = BagRatDB.chars.Forever.Ratounet
check(c.bags[0].size == 4 and c.bags[0].items[2] == "200;5", "V2 : sac et objet court")
check(c.bags[0].items[1] == "200;3", "V2 : objet remplacé")
check(c.bags[1].family == 1 and c.bags[1].link, "V2 : famille et lien du sac")

-- banque
event("BANKFRAME_OPENED")
local t6 = D:GetBag(6)
check(t6.size == 3 and t6.kind == "bank", "onglet lu à la banque")
check(t6.icon ~= 134400 and t6.icon ~= nil, "onglet sans icône -> icône de sac, pas de « ? »")
check(t6.name == "Onglet 1", "onglet sans nom -> « Onglet 1 »")
check(D:GetBag(7).icon == 5555 and D:GetBag(7).name == "Butin", "vraie icône et vrai nom de l'onglet")
check(D:GetItem(6, 2).itemID == 400 and D:GetItem(6, 2).family == 32, "objet de banque + famille d'objet")
check(c.bank[6].items[2] == "400;20", "V2 : banque")
check(#c.bank.tabs == 2 and c.bank.tabs[1].ID == 6 and c.bank.tabs[1].icon ~= 134400, "V2 : onglets")
event("BANKFRAME_CLOSED")
world[6].items = {}
event("BAG_UPDATE", 6); event("BAG_UPDATE_DELAYED")
check(D:GetItem(6, 2) ~= nil and c.bank[6].items[2] == "400;20", "banque fermée : données gardées")

-- équipement en V2 : lien court
world[2].items[1] = { id = 100, count = 1, quality = 4 }
event("BAG_UPDATE", 2); event("BAG_UPDATE_DELAYED")
check(c.bags[2].items[1] == "item:100::::::::;1", "V2 : lien court pour l'équipement : " .. tostring(c.bags[2].items[1]))

-- sac qui rétrécit
world[5].size = 2
event("BAG_UPDATE", 5); event("BAG_UPDATE_DELAYED")
check(D:GetBag(5).size == 2 and D:GetBag(5).slots[3] == nil, "sac rétréci")
