-- tests du cœur : base de données, messages, regroupement des événements, banque
local function check(cond, msg) if not cond then error(msg, 2) end end

-- bouchons d'API ----------------------------------------------------------
local frames = {}
local KNOWN = { BAG_CONTAINER_UPDATE = false }   -- false = événement inconnu de ce client
function CreateFrame()
    local f = { scripts = {}, events = {} }
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:RegisterEvent(e)
        if KNOWN[e] == false then error("Attempt to register unknown event \"" .. e .. "\"") end
        self.events[e] = true
    end
    frames[#frames + 1] = f
    return f
end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function runTimers()
    local list = timers; timers = {}
    for _, fn in ipairs(list) do fn() end
end
local errors = {}
geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
GetLocale = function() return "frFR" end
GetRealmName = function() return "Forever" end
UnitName = function() return "Ratounet" end
UnitClass = function() return "Voleur", "ROGUE" end
UnitFactionGroup = function() return "Alliance" end
UnitLevel = function() return 42 end
GetMoney = function() return 12345 end
InCombatLockdown = function() return false end
time = os.time
WOW_PROJECT_ID = 18
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
BACKPACK_CONTAINER, BANK_CONTAINER = 0, -1
C_Container = { GetContainerNumSlots = function() return 16 end }
Enum = { BankType = { Character = 0 }, PlayerInteractionType = { Banker = 8, Merchant = 5 } }
local tabs = { { ID = 6, name = "Onglet 1", icon = 134400 }, { ID = 7, name = "Butin", icon = 1234 } }
C_Bank = { FetchPurchasedBankTabData = function(t) assert(t == 0) return tabs end }

-- chargement --------------------------------------------------------------
local ns = {}
LoadAddonFile("Locale.lua", ns)
LoadAddonFile("Locales/enUS_Core.lua", ns)
LoadAddonFile("Core.lua", ns)
LoadAddonFile("Guild.lua", ns)
local BR = ns.BR
check(BR and BR.VERSION == "0.4.1" and BR.IsForever == true, "BR créé, VERSION, IsForever")
local f = BR.eventFrame
check(f.events.BAG_UPDATE and f.events.BAG_UPDATE_DELAYED and f.events.PLAYER_LOGIN, "événements enregistrés")
check(not f.events.BAG_CONTAINER_UPDATE, "événement inconnu ignoré sans erreur")

local scans = {}
BR.Data = { ScanBag = function(_, bag) scans[#scans + 1] = bag end }

local fired = {}
local function listen(msg)
    BR:On(msg, function(m, a, ...)
        -- le lot est vidé après la diffusion : on en garde une copie
        if type(a) == "table" then local c = {}; for k, v in pairs(a) do c[k] = v end; a = c end
        fired[#fired + 1] = { m, a, ... }
    end)
end
for _, m in ipairs({ "LOGIN", "BAGS_CHANGED", "ITEM_LOCK", "COOLDOWNS", "NEW_ITEMS", "MONEY", "BANK_OPENED",
    "BANK_CLOSED", "MERCHANT_OPENED", "MERCHANT_CLOSED", "COMBAT" }) do listen(m) end
local function count(msg)
    local n = 0
    for _, e in ipairs(fired) do if e[1] == msg then n = n + 1 end end
    return n
end
local function last(msg)
    for i = #fired, 1, -1 do if fired[i][1] == msg then return fired[i] end end
end
local function event(e, ...) f.scripts.OnEvent(f, e, ...) end

-- base de données : défauts sans écraser les choix existants
BagRatDB = { settings = { columns = 14, collapsed = { junk = true } } }
event("ADDON_LOADED", "AutreAddon")
check(BR.db == nil, "ADDON_LOADED d'un autre addon ignoré")
event("ADDON_LOADED", "BagRat")
check(BR.db == BagRatDB and BagRatDB.version == 1, "BR.db = BagRatDB")
check(BagRatDB.settings.columns == 14 and BagRatDB.settings.iconSize == 37, "défauts complétés, choix gardés")
check(BagRatDB.settings.collapsed.junk == true and type(BagRatDB.settings.pos) == "table", "tables de réglages")
check(BagRatDB.settings.view == "categories" and BagRatDB.settings.sortMode == "addon", "défauts")
check(BR.char == BagRatDB.chars.Forever.Ratounet, "BR.char = chars[royaume][nom]")
check(type(BR.char.lockedSlots) == "table" and type(BR.char.lockedItems) == "table", "verrous du perso")
check(type(BR.char.bank.tabs) == "table" and type(BR.char.bags) == "table", "structure V2")

-- avant le login : aucun lot diffusé
event("BAG_UPDATE", 1)
event("BAG_UPDATE_DELAYED")
check(count("BAGS_CHANGED") == 0, "rien avant PLAYER_LOGIN")

-- login : LOGIN puis un scan complet, un seul BAGS_CHANGED
event("PLAYER_LOGIN")
check(fired[1][1] == "LOGIN", "LOGIN diffusé d'abord")
check(count("BAGS_CHANGED") == 1, "un seul BAGS_CHANGED au login")
check(#scans == 6, "6 sacs lus au login (0..5) : " .. #scans)
check(BR.char.class == "ROGUE" and BR.char.level == 42 and BR.char.money == 12345, "infos du perso")
check(BR.char.faction == "Alliance" and BR.char.updated, "faction + date")

-- liste des sacs
local inv = BR:InventoryBags()
check(#inv == 6 and inv[1] == 0 and inv[6] == 5, "InventoryBags 0..5")
KEYRING_CONTAINER = -2
HasKey = function() return true end
inv = BR:InventoryBags()
check(#inv == 7 and inv[7] == -2, "trousseau en dernier")
HasKey = function() return false end
check(#BR:InventoryBags() == 6, "pas de trousseau sans clé")
HasKey, KEYRING_CONTAINER = nil, nil

-- rafale de BAG_UPDATE : un seul lot
fired, scans = {}, {}
for _ = 1, 50 do
    event("BAG_UPDATE", 0); event("BAG_UPDATE", 1); event("BAG_UPDATE", 2)
end
check(count("BAGS_CHANGED") == 0 and #scans == 0, "BAG_UPDATE ne fait que marquer")
check(BR:IsDirty(1), "sac 1 sale")
event("BAG_UPDATE_DELAYED")
check(count("BAGS_CHANGED") == 1, "un seul BAGS_CHANGED par lot")
check(#scans == 3, "chaque sac sale lu une fois : " .. #scans)
local set = last("BAGS_CHANGED")[2]
check(type(set) == "table", "le lot est passé aux abonnés")
check(not BR:IsDirty(1), "lot vidé")
runTimers()   -- le minuteur de secours ne rediffuse rien
check(count("BAGS_CHANGED") == 1, "minuteur de secours sans effet après le lot")

-- secours : pas de BAG_UPDATE_DELAYED -> minuteur 0,05 s
fired = {}
event("BAG_UPDATE", 3); event("BAG_UPDATE", 3)
check(#timers == 1, "un seul minuteur programmé")
runTimers()
check(count("BAGS_CHANGED") == 1 and last("BAGS_CHANGED")[2][3], "lot diffusé par le minuteur")

-- sac sali pendant la diffusion : part au lot suivant
fired = {}
local reentered = false
BR:On("BAGS_CHANGED", function(_, s)
    if s[4] and not reentered then reentered = true; BR:MarkDirty(0) end
end)
event("BAG_UPDATE", 4); event("BAG_UPDATE_DELAYED")
check(count("BAGS_CHANGED") == 1 and BR:IsDirty(0), "sac sali pendant la diffusion gardé")
event("BAG_UPDATE_DELAYED")
check(count("BAGS_CHANGED") == 2 and last("BAGS_CHANGED")[2][0] and not last("BAGS_CHANGED")[2][4], "lot suivant")
runTimers()

-- banque fermée : les sacs de banque ne sont pas relus
fired, scans = {}, {}
event("BAG_UPDATE", 6); event("BAG_UPDATE_DELAYED")
check(count("BAGS_CHANGED") == 0 and #scans == 0, "sac de banque ignoré loin du banquier")
runTimers()

-- banque : onglets modernes
local bb = BR:BankBags()
check(#bb == 2 and bb[1] == 6 and bb[2] == 7, "BankBags = onglets achetés")
check(BR:IsBankBag(6) and BR:IsBankBag(-1) and not BR:IsBankBag(5) and not BR:IsBankBag(0), "IsBankBag")
event("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Merchant)
check(not BR.atBank, "autre interaction ignorée")
fired, scans = {}, {}
event("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Banker)
event("BANKFRAME_OPENED")
check(BR.atBank and count("BANK_OPENED") == 1, "BANK_OPENED une seule fois")
check(#scans == 8, "inventaire + 2 onglets lus à l'ouverture : " .. #scans)
check(fired[1][1] == "BAGS_CHANGED" and fired[2][1] == "BANK_OPENED", "données fraîches avant BANK_OPENED")
fired, scans = {}, {}
event("PLAYERBANKSLOTS_CHANGED"); event("BANK_TABS_CHANGED"); event("BAG_UPDATE_DELAYED")
check(count("BAGS_CHANGED") == 1 and #scans == 2, "événements de banque -> onglets sales")
event("BANKFRAME_CLOSED"); event("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Banker)
check(not BR.atBank and count("BANK_CLOSED") == 1, "BANK_CLOSED une seule fois")
runTimers()

-- loin de la banque, l'API vide : onglets mémorisés
BR.char.bank.tabs = { { ID = 6 }, { ID = 7 }, { ID = 8 } }
local saved = tabs
tabs = {}
check(#BR:BankBags() == 3, "onglets mémorisés loin de la banque")
tabs = saved

-- repli : pas d'API d'onglets -> ancienne banque
local savedBank = C_Bank
C_Bank = nil
NUM_BANKBAGSLOTS = 7
bb = BR:BankBags()
check(bb[1] == -1 and bb[2] == 6 and #bb == 8, "repli anciens sacs de banque")
C_Bank = savedBank

-- divers messages
fired = {}
event("ITEM_LOCK_CHANGED", 1, 4)
event("ITEM_LOCK_CHANGED", 16)   -- emplacement d'équipement
check(count("ITEM_LOCK") == 1 and last("ITEM_LOCK")[2] == 1 and last("ITEM_LOCK")[3] == 4, "ITEM_LOCK")
event("BAG_UPDATE_COOLDOWN"); event("BAG_NEW_ITEMS_UPDATED")
check(count("COOLDOWNS") == 1 and count("NEW_ITEMS") == 1, "COOLDOWNS / NEW_ITEMS")
GetMoney = function() return 99 end
event("PLAYER_MONEY")
check(count("MONEY") == 1 and BR.char.money == 99, "MONEY")
event("MERCHANT_SHOW"); event("MERCHANT_SHOW")
check(BR.atMerchant and count("MERCHANT_OPENED") == 1, "marchand ouvert")
event("MERCHANT_CLOSED")
check(not BR.atMerchant and count("MERCHANT_CLOSED") == 1, "marchand fermé")
event("PLAYER_REGEN_DISABLED")
check(BR.inCombat and last("COMBAT")[2] == true, "combat")
event("PLAYER_REGEN_ENABLED")
check(not BR.inCombat and last("COMBAT")[2] == false, "hors combat")
fired, scans = {}, {}
event("UNIT_QUEST_LOG_CHANGED", "target")
check(not BR:IsDirty(0), "quête d'une autre unité ignorée")
event("QUEST_ACCEPTED", 123); event("BAG_UPDATE_DELAYED")
check(#scans == 6, "quête -> tous les sacs portés sales")
runTimers()

-- un abonné qui plante n'empêche pas les autres
local after = false
BR:On("TEST", function() error("boum") end)
BR:On("TEST", function() after = true end)
BR:Fire("TEST")
check(after and #errors == 1, "erreur d'un abonné isolée")

-- BR:After : erreur signalée une seule fois dans le chat
chat = {}
BR:After(1, function() error("a") end)
BR:After(1, function() error("b") end)
runTimers()
check(#chat == 1, "un seul message d'erreur de minuteur")

-- BR.Print
chat = {}
BR.Print("coucou")
check(chat[1] == "|cffc9a66bBag Rat|r : coucou", "BR.Print")
