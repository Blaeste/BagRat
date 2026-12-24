-- Bag Rat : cœur de l'addon. Base de données, messages internes, liste des sacs,
-- et surtout le REGROUPEMENT des événements de sacs (c'est lui qui empêche le jeu de figer au loot).
local ADDON, ns = ...
local L = ns.L

local BR = {}
ns.BR = BR

BR.VERSION = "0.4.1"
BR.IsForever = (WOW_PROJECT_ID == 18)
BR.atBank = false
BR.atMerchant = false
BR.inCombat = false

---------------------------------------------------------------------------
-- Petits outils
---------------------------------------------------------------------------
function BR.Print(msg)
    local text = "|cffc9a66bBag Rat|r : " .. tostring(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(text)
    else
        print(text)
    end
end

-- Une erreur dans un abonné ne doit jamais casser les autres : on la confie au gestionnaire
-- d'erreurs du jeu (BugSack, etc.) sans interrompre la diffusion.
local function report(err)
    local h = geterrorhandler and geterrorhandler()
    if h then pcall(h, err) else BR.Print(tostring(err)) end
end

local wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
BR.wipe = wipe

---------------------------------------------------------------------------
-- Messages internes (BR:On / BR:Fire)
---------------------------------------------------------------------------
local handlers = {}   -- [message] = { fn, fn, ... }

function BR:On(message, fn)
    local list = handlers[message]
    if not list then list = {}; handlers[message] = list end
    list[#list + 1] = fn
end

-- Appel direct et synchrone, dans l'ordre d'abonnement.
function BR:Fire(message, ...)
    local list = handlers[message]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], message, ...)
        if not ok then report(err) end
    end
end

-- C_Timer.After protégé : une erreur dans un minuteur affiche UN message, une seule fois par session.
local timerErrorShown = false
function BR:After(sec, fn)
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(sec, function()
        local ok, err = pcall(fn)
        if not ok then
            if not timerErrorShown then
                timerErrorShown = true
                BR.Print(L["Une erreur s'est glissée dans un minuteur (détails dans le journal d'erreurs)."])
            end
            report(err)
        end
    end)
end

---------------------------------------------------------------------------
-- Liste des sacs
---------------------------------------------------------------------------
local BACKPACK = BACKPACK_CONTAINER or 0
-- Forever : le trousseau porte le numéro -1 (celui de l'ancienne banque) ; on demande au jeu, on ne devine pas
function BR:Keyring()
    if KEYRING_CONTAINER ~= nil then return KEYRING_CONTAINER end
    return Enum and Enum.BagIndex and Enum.BagIndex.Keyring or nil
end
local function BankContainer()
    local bank = BANK_CONTAINER or -1
    if bank == BR:Keyring() then return nil end
    return bank
end

-- dernier sac porté : 5 sur Forever (sac 5 = sac de composants moderne), sinon NUM_BAG_SLOTS
function BR:LastInventoryBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

function BR:HasKeyring()
    local bag = self:Keyring()
    if bag == nil then return false end
    if HasKey and HasKey() then return true end
    local C = C_Container                                 -- HasKey absent ou muet : on regarde s'il y a une clé
    for slot = 1, self:KeyringSize() do
        if C and C.GetContainerItemID and C.GetContainerItemID(bag, slot) then return true end
    end
    return false
end

-- GetContainerNumSlots peut répondre 0 pour le trousseau : GetKeyRingSize fait foi quand elle existe
function BR:KeyringSize()
    local bag = self:Keyring()
    if bag == nil then return 0 end
    local n = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
    local k = GetKeyRingSize and GetKeyRingSize() or 0
    return math.max(n or 0, k or 0)
end

function BR:InventoryBags()
    local list = {}
    for bag = BACKPACK, self:LastInventoryBag() do list[#list + 1] = bag end
    if self:HasKeyring() then list[#list + 1] = self:Keyring() end   -- toujours en dernier
    return list
end

-- vrai si l'API des onglets de banque modernes est là
function BR:HasBankTabs()
    return C_Bank and C_Bank.FetchPurchasedBankTabData and Enum and Enum.BankType
        and Enum.BankType.Character ~= nil and true or false
end

-- Données des onglets achetés : { {ID, name, icon, depositFlags}, ... } ou nil si l'API manque
function BR:BankTabData()
    if not self:HasBankTabs() then return nil end
    local ok, data = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Character)
    if ok and type(data) == "table" then return data end
    return nil
end

function BR:BankBags()
    local list = {}
    if self:HasBankTabs() then
        local data = self:BankTabData()
        if data and #data > 0 then
            for _, tab in ipairs(data) do
                if tab.ID then list[#list + 1] = tab.ID end
            end
        elseif not self.atBank and self.char and self.char.bank and self.char.bank.tabs then
            -- loin de la banque, l'API peut répondre vide : on reprend les onglets vus la dernière fois
            for _, tab in ipairs(self.char.bank.tabs) do
                if tab.ID then list[#list + 1] = tab.ID end
            end
        end
        table.sort(list)
        return list
    end
    -- repli : ancienne banque (conteneur principal + sacs de banque)
    if C_Container and C_Container.GetContainerNumSlots then
        list[1] = BankContainer()
        local first = self:LastInventoryBag() + 1
        for i = 0, (NUM_BANKBAGSLOTS or 0) - 1 do list[#list + 1] = first + i end
    end
    return list
end

function BR:IsBankBag(bag)
    if type(bag) ~= "number" then return false end
    if bag == self:Keyring() or self:IsGuildBag(bag) then return false end
    if bag == BankContainer() or (REAGENTBANK_CONTAINER and bag == REAGENTBANK_CONTAINER) then return true end
    return bag > self:LastInventoryBag()
end

---------------------------------------------------------------------------
-- Base de données
---------------------------------------------------------------------------
BR.DEFAULTS = {
    version = 1,
    settings = {
        view = "categories",
        showNew = true,
        dimJunk = true,
        sortMode = "addon",
        reverseSort = false,
        sortReagentBag = true,    -- le tri range aussi le sac de composants (sac 5)
        columns = 10, iconSize = 37, scale = 1,
        lang = "auto", minimap = true, minimapAngle = 200,
        replaceBags = true, replaceBank = true,
        questDrawer = false, keyDrawer = false, saleIcons = true, saleMode = "off", questVerdict = true, ratSound = true, showTracking = true,
        itemLevel = "right",      -- niveau sur l'équipement, en bas de l'icône : right | center | left | off
        sellGuard = true, showBagBar = true, junkHello = true,       -- bankColumns : absent = columns + 4 (Frame.lua)
        collapsed = {},
        pos = {},
    },
    chars = {},
}

local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end

-- complète dst avec les valeurs de src qui manquent (sans écraser les choix du joueur)
local function fill(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            dst[k] = copy(v)
        elseif type(v) == "table" and type(dst[k]) == "table" then
            fill(dst[k], v)
        end
    end
end
BR.FillDefaults = fill

local CHAR_DEFAULTS = {
    bags = {},
    bank = { tabs = {} },
    lockedSlots = {},
    lockedItems = {},
    tracked = {},                       -- { itemID, ... } objets suivis en bas du sac
    place = {},                         -- [itemID] = catégorie choisie par le joueur
    order = {},                         -- [catégorie] = { itemID, ... } ordre choisi
    pins = { inventory = {}, bank = {}, guild = {} },  -- [itemID] = { key, index } : place d'un objet verrouillé (vue catégories)
}

-- BagRatDB.chars[royaume][nom] : créé au besoin
function BR:LoadChar()
    local realm = GetRealmName and GetRealmName() or "?"
    local name = UnitName and UnitName("player") or "?"
    if not realm or realm == "" then realm = "?" end
    if not name or name == "" then name = "?" end
    local chars = self.db.chars
    chars[realm] = chars[realm] or {}
    local c = chars[realm][name] or {}
    chars[realm][name] = c
    fill(c, CHAR_DEFAULTS)
    self.char = c
    self.charRealm, self.charName = realm, name
    return c
end

-- infos du perso (classe, faction, niveau, argent) : à PLAYER_LOGIN, quand elles sont sûres
function BR:UpdateCharInfo()
    local c = self.char
    if not c then return end
    if UnitClass then local _, class = UnitClass("player"); c.class = class or c.class end
    if UnitFactionGroup then c.faction = UnitFactionGroup("player") or c.faction end
    if UnitLevel then c.level = UnitLevel("player") or c.level end
    if GetMoney then c.money = GetMoney() end
    c.updated = time and time() or c.updated
end

function BR:InitDB()
    if type(BagRatDB) ~= "table" then BagRatDB = {} end
    fill(BagRatDB, self.DEFAULTS)
    self.db = BagRatDB
    if self.db.settings.saleSections ~= nil then                  -- 0.2.1 : case à cocher, remplacée par saleMode
        if self.db.settings.saleSections then self.db.settings.saleMode = "color" end
        self.db.settings.saleSections = nil
    end
    if self.db.settings.sortMode == "auto" then self.db.settings.sortMode = "addon" end   -- 0.1.0 : « auto » n'existe plus
    if ns.SetLanguage then ns.SetLanguage(self.db.settings.lang) end
    self:LoadChar()
end

---------------------------------------------------------------------------
-- Regroupement des événements de sacs (anti-figement)
---------------------------------------------------------------------------
-- BAG_UPDATE ne fait QUE marquer le sac sale. Un seul BAGS_CHANGED est diffusé par lot :
-- au BAG_UPDATE_DELAYED du jeu, ou au pire 0,05 s après le premier sac sali.
-- Deux tables alternent pour qu'un sac sali PENDANT la diffusion parte au lot suivant.
local dirty, spare = {}, {}
local flushScheduled = false
BR.loggedIn = false

function BR:Flush()
    if not self.loggedIn or not next(dirty) then return end
    local set = dirty
    dirty, spare = spare, set
    local Data = self.Data
    for bag in pairs(set) do
        -- un sac de banque ne se relit qu'à la banque (sinon on effacerait ce qu'on sait de lui)
        if (self:IsBankBag(bag) and not self.atBank) or (self:IsGuildBag(bag) and not self.atGuild) then
            set[bag] = nil
        elseif Data and Data.ScanBag then
            local ok, err = pcall(Data.ScanBag, Data, bag)
            if not ok then report(err) end
        end
    end
    if next(set) then
        if self.Locks and self.Locks.Follow then
            local ok, err = pcall(self.Locks.Follow, self.Locks, set)
            if not ok then report(err) end
        end
        self:Fire("BAGS_CHANGED", set)
    end
    wipe(set)
end

local function timerFlush()
    flushScheduled = false
    BR:Flush()
end

function BR:MarkDirty(bag)
    if bag == nil then return end
    dirty[bag] = true
    if not flushScheduled then
        flushScheduled = true
        self:After(0.05, timerFlush)
    end
end

function BR:MarkAllDirty(withBank)
    for _, bag in ipairs(self:InventoryBags()) do self:MarkDirty(bag) end
    if withBank and self.atBank then
        for _, bag in ipairs(self:BankBags()) do self:MarkDirty(bag) end
    end
end

function BR:MarkBankDirty()
    if not self.atBank then return end
    for _, bag in ipairs(self:BankBags()) do self:MarkDirty(bag) end
end

function BR:IsDirty(bag) return dirty[bag] == true end

---------------------------------------------------------------------------
-- Banque
---------------------------------------------------------------------------
function BR:OpenBank()
    if self.atBank then return end
    self.atBank = true
    -- lecture immédiate de la banque, puis annonce : l'interface trouve des données fraîches
    self:MarkAllDirty(true)
    self:Flush()
    self:Fire("BANK_OPENED")
end

function BR:CloseBank()
    if not self.atBank then return end
    self.atBank = false
    self:Fire("BANK_CLOSED")
end

local function isBankerType(kind)
    return Enum and Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.Banker
end

---------------------------------------------------------------------------
-- Événements du jeu
---------------------------------------------------------------------------
local ev = {}

ev.ADDON_LOADED = function(name)
    if name ~= ADDON then return end
    BR:InitDB()
end

ev.PLAYER_LOGIN = function()
    if not BR.db then BR:InitDB() end
    BR:LoadChar()   -- le nom du perso est sûr maintenant
    BR:UpdateCharInfo()
    BR.inCombat = InCombatLockdown and InCombatLockdown() or false
    BR.loggedIn = true
    BR:Fire("LOGIN")
    -- premier scan complet, tout de suite
    BR:MarkAllDirty(false)
    BR:Flush()
end

ev.BAG_UPDATE = function(bag) BR:MarkDirty(bag) end
ev.BAG_UPDATE_DELAYED = function() BR:Flush() end
ev.BAG_CONTAINER_UPDATE = function() BR:MarkAllDirty(true) end   -- un sac a été posé / retiré

ev.ITEM_LOCK_CHANGED = function(bag, slot)
    if slot then BR:Fire("ITEM_LOCK", bag, slot) end   -- slot nil = emplacement d'équipement : pas pour nous
end

ev.CURRENCY_DISPLAY_UPDATE = function() BR:Fire("CURRENCY") end
ev.CURSOR_CHANGED = function() BR:Fire("CURSOR") end
ev.BAG_UPDATE_COOLDOWN = function() BR:Fire("COOLDOWNS") end
ev.BAG_NEW_ITEMS_UPDATED = function() BR:Fire("NEW_ITEMS") end

ev.PLAYER_MONEY = function()
    if BR.char and GetMoney then BR.char.money = GetMoney() end
    BR:Fire("MONEY")
end

local function questChanged() BR:MarkAllDirty(true); BR:Fire("QUESTS") end
ev.QUEST_ACCEPTED = questChanged
ev.QUEST_REMOVED = questChanged
-- (pas UNIT_QUEST_LOG_CHANGED : il tombe à chaque progression de quête, donc à chaque monstre tué en quête ;
--  relire tous les sacs à ce rythme, c'est justement le figement qu'on évite)

ev.BANKFRAME_OPENED = function() BR:OpenBank() end
ev.BANKFRAME_CLOSED = function() BR:CloseBank() end
ev.PLAYER_INTERACTION_MANAGER_FRAME_SHOW = function(kind) if isBankerType(kind) then BR:OpenBank() end end
ev.PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(kind) if isBankerType(kind) then BR:CloseBank() end end

local function bankChanged() BR:MarkBankDirty() end
ev.PLAYERBANKSLOTS_CHANGED = bankChanged
ev.PLAYERBANKBAGSLOTS_CHANGED = bankChanged
ev.BANK_TABS_CHANGED = bankChanged
ev.BANK_TAB_SETTINGS_UPDATED = bankChanged

ev.MERCHANT_SHOW = function()
    if BR.atMerchant then return end
    BR.atMerchant = true
    BR:Fire("MERCHANT_OPENED")
end
ev.MERCHANT_CLOSED = function()
    if not BR.atMerchant then return end
    BR.atMerchant = false
    BR:Fire("MERCHANT_CLOSED")
end

ev.PLAYER_REGEN_DISABLED = function() BR.inCombat = true; BR:Fire("COMBAT", true) end
ev.PLAYER_REGEN_ENABLED = function() BR.inCombat = false; BR:Fire("COMBAT", false) end

ev.PLAYER_LOGOUT = function() BR:Fire("LOGOUT"); if BR.char and time then BR.char.updated = time() end end

BR.events = ev   -- visible pour les tests

local frame = CreateFrame("Frame")
BR.eventFrame = frame
frame:SetScript("OnEvent", function(_, event, ...)
    local fn = ev[event]
    if fn then fn(...) end
end)
-- un événement inconnu de ce client lève une erreur : on enregistre chacun sous pcall
for event in pairs(ev) do pcall(frame.RegisterEvent, frame, event) end
