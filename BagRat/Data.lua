-- Bag Rat : lecture des sacs. Une table « rec » par emplacement, RÉUTILISÉE d'un scan à l'autre
-- (aucune création de table au loot), et un cache des infos d'objet par lien.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Data = {}
BR.Data = Data

local wipe = BR.wipe
local band = bit and bit.band

-- Icônes de repli : un sac ne s'affiche JAMAIS avec un « ? ».
-- (134400 est justement le point d'interrogation : on ne l'utilise pas comme repli.)
local ICON_BAG      = "Interface\\Icons\\INV_Misc_Bag_08"
local ICON_BACKPACK = "Interface\\Buttons\\Button-Backpack-Up"
local ICON_KEYRING  = "Interface\\ContainerFrame\\KeyRing-Bag-Icon"
local ICON_BANK     = "Interface\\Icons\\INV_Misc_Bag_10_Blue"
local ICON_REAGENT  = "Interface\\Icons\\INV_Misc_Bag_10_Green"
local ICON_QUESTION = 134400
Data.ICON_BAG = ICON_BAG

-- Familles de sacs (bits renvoyés par GetContainerNumFreeSlots), dans l'ordre de test
local FAMILY_KINDS = {
    { 1,    "quiver" },
    { 2,    "ammo" },
    { 4,    "soul" },
    { 8,    "leather" },
    { 32,   "herb" },
    { 64,   "enchant" },
    { 128,  "engineering" },
    { 256,  "keyring" },
    { 512,  "gem" },
    { 1024, "mining" },
}

-- Libellés des types de sacs (clé FR, traduits à l'affichage par L[...])
Data.KIND_LABEL = {
    backpack = "Sac à dos", bag = "Sac", quiver = "Carquois", ammo = "Giberne", soul = "Sac d'âmes",
    herb = "Sac d'herboriste", enchant = "Sac d'enchanteur", engineering = "Sac d'ingénieur",
    mining = "Sac de mineur", leather = "Sac de travailleur du cuir", gem = "Sac de gemmes",
    keyring = "Trousseau", reagent = "Sac de composants", bank = "Banque", special = "Sac spécial",
}

local function reagentBagIndex()
    return Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
end

-- type d'un sac à partir de son numéro et de sa famille
function Data:KindOf(bag, family)
    if bag == (BACKPACK_CONTAINER or 0) then return "backpack" end
    if BR.Keyring and bag == BR:Keyring() then return "keyring" end
    if bag == 5 and reagentBagIndex() == 5 then return "reagent" end
    family = tonumber(family) or 0
    if family ~= 0 and band then
        for _, fk in ipairs(FAMILY_KINDS) do
            if band(family, fk[1]) ~= 0 then return fk[2] end
        end
        return "special"
    end
    if BR:IsBankBag(bag) or BR:IsGuildBag(bag) then return "bank" end
    return "bag"
end

---------------------------------------------------------------------------
-- Accès prudents à l'API
---------------------------------------------------------------------------
local C = C_Container or {}

local function numSlots(bag)
    if BR.Keyring and bag == BR:Keyring() then return BR:KeyringSize() end
    return BR:NumSlots(bag)
end

local function freeSlots(bag)
    if BR:IsGuildBag(bag) then
        local n = 0
        for slot = 1, BR:NumSlots(bag) do if not BR:SlotID(bag, slot) then n = n + 1 end end
        return n, 0
    end
    if C.GetContainerNumFreeSlots then
        local free, family = C.GetContainerNumFreeSlots(bag)
        return free or 0, family or 0
    end
    return 0, 0
end

local function itemInfo(link)
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(link) end
    if GetItemInfo then return GetItemInfo(link) end
end

local function itemInfoInstant(id)
    if C_Item and C_Item.GetItemInfoInstant then return C_Item.GetItemInfoInstant(id) end
    if GetItemInfoInstant then return GetItemInfoInstant(id) end
end

local function itemFamily(id)
    if C_Item and C_Item.GetItemFamily then return C_Item.GetItemFamily(id) end
    if GetItemFamily then return GetItemFamily(id) end
end

local function detailedIlvl(link)
    if C_Item and C_Item.GetDetailedItemLevelInfo then return C_Item.GetDetailedItemLevelInfo(link) end
    if GetDetailedItemLevelInfo then return GetDetailedItemLevelInfo(link) end
end

-- infos de quête : table moderne {isQuestItem, questID, isActive} ou trois valeurs (ancien client)
local function questInfo(bag, slot)
    if BR:IsGuildBag(bag) or not C.GetContainerItemQuestInfo then return false, nil, false end
    local a, b, c = C.GetContainerItemQuestInfo(bag, slot)
    if type(a) == "table" then return a.isQuestItem and true or false, a.questID, a.isActive and true or false end
    return a and true or false, b, c and true or false
end

local function isNewItem(bag, slot)
    if not BR:IsGuildBag(bag) and C_NewItems and C_NewItems.IsNewItem then return C_NewItems.IsNewItem(bag, slot) and true or false end
    return false
end

---------------------------------------------------------------------------
-- Cache des infos statiques d'un objet (par lien) : GetItemInfo n'est appelé qu'une fois par objet
---------------------------------------------------------------------------

-- « Cet objet permet de lancer une quête » : lu dans l'infobulle, au cas où le jeu ne donne pas de numéro de quête
local function startsQuest(itemID)
    if not (ITEM_STARTS_QUEST and itemID and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return false end
    local ok, found = pcall(function()
        local tip = C_TooltipInfo.GetItemByID(itemID)
        for _, line in ipairs(tip and tip.lines or {}) do
            if line.leftText == ITEM_STARTS_QUEST then return true end
        end
        return false
    end)
    return ok and found or false
end

local infoCache = {}   -- [link] = { name, quality, ilvl, reqLevel, itemType, itemSubType, maxStack, equipLoc, sellPrice, classID, subClassID, family }

local function staticInfo(link, itemID)
    local s = infoCache[link]
    if s then return s end
    local name, _, quality, ilvl, reqLevel, itemType, itemSubType, maxStack, equipLoc, _, sellPrice, classID, subClassID = itemInfo(link)
    if not name then return nil end
    if classID == 2 or classID == 4 then
        local d = detailedIlvl(link)
        if d and d > 0 then ilvl = d end
    end
    s = {
        name = name, quality = quality, ilvl = ilvl, reqLevel = reqLevel, itemType = itemType,
        itemSubType = itemSubType, maxStack = maxStack, equipLoc = equipLoc or "", sellPrice = sellPrice,
        classID = classID, subClassID = subClassID, family = itemFamily(itemID) or 0,
        starts = startsQuest(itemID),
    }
    infoCache[link] = s
    return s
end

function Data:ClearInfoCache() wipe(infoCache) end

---------------------------------------------------------------------------
-- Objets en attente (GetItemInfo pas encore prêt) : regroupés
---------------------------------------------------------------------------
local pendingItems = {}   -- [itemID] = { [bag] = true }

-- un objet que le serveur ne connaît pas renverrait sans fin « pas encore d'infos » : au plus MAX_TRIES relectures
local MAX_TRIES = 3
local tries = {}

local function addPending(itemID, bag)
    if not itemID then return end
    if (tries[itemID] or 0) >= MAX_TRIES then return end
    local set = pendingItems[itemID]
    if not set then set = {}; pendingItems[itemID] = set end
    set[bag] = true
end

-- GET_ITEM_INFO_RECEIVED arrive souvent en rafale : on ne fait que salir les sacs concernés,
-- Core diffuse un seul BAGS_CHANGED pour tout le lot.
function Data:OnItemInfoReceived(itemID, success)
    local set = itemID and pendingItems[itemID]
    if not set then return end
    pendingItems[itemID] = nil
    if success == false then
        tries[itemID] = MAX_TRIES                     -- échec définitif : on garde ce qu'on a, plus de relecture
        return
    end
    tries[itemID] = (tries[itemID] or 0) + 1
    for bag in pairs(set) do BR:MarkDirty(bag) end
end

function Data:HasPending() return next(pendingItems) ~= nil end

---------------------------------------------------------------------------
-- Sacs
---------------------------------------------------------------------------
local bags = {}   -- [bag] = info du sac (réutilisée)
local pool = {}   -- [bag][slot] = rec (réutilisé même quand l'emplacement se vide)

local function bankTabInfo(bag)
    local data = BR:BankTabData()
    if not data then return nil end
    for _, tab in ipairs(data) do
        if tab.ID == bag then return tab end
    end
end

local function goodIcon(icon)
    if icon == nil or icon == ICON_QUESTION or icon == 0 or icon == "" then return nil end
    return icon
end

-- nom, icône et lien du sac lui-même
local function bagLook(info, bag, kind)
    local name, icon, link
    if kind == "backpack" then
        name, icon = L["Sac à dos"], ICON_BACKPACK
    elseif kind == "keyring" then
        name, icon = L["Trousseau"], ICON_KEYRING
    elseif BR:IsGuildBag(bag) then
        local tabName, tabIcon = BR.Guild:TabInfo(bag)
        name, icon = tabName, goodIcon(tabIcon)
        if not name or name == "" then name = L["Onglet %d"]:format(bag - BR.Guild.BASE) end
    elseif bag == (BANK_CONTAINER or -1) then
        name, icon = L["Banque"], ICON_BANK
    else
        local tab = BR:IsBankBag(bag) and bankTabInfo(bag)
        if tab then
            name, icon = tab.name, goodIcon(tab.icon)
            if not name or name == "" then name = L["Onglet %d"]:format(bag - BR:LastInventoryBag()) end
        else
            local inv = C.ContainerIDToInventoryID and C.ContainerIDToInventoryID(bag)
            if inv and GetInventoryItemLink then
                link = GetInventoryItemLink("player", inv)
                icon = goodIcon(GetInventoryItemTexture and GetInventoryItemTexture("player", inv))
            end
            if C.GetBagName then name = C.GetBagName(bag) end
            if (not name or name == "") and link then name = link:match("%[(.-)%]") end
        end
    end
    if not icon then icon = (kind == "reagent" and ICON_REAGENT) or (kind == "bank" and ICON_BANK) or ICON_BAG end
    info.name = name or L[Data.KIND_LABEL[kind] or "Sac"]
    info.icon = icon
    info.link = link
end

local function emptyBag(bag)
    return { bag = bag, size = 0, family = 0, free = 0, kind = "bag", icon = ICON_BAG, name = "", slots = {} }
end

-- format court V2 : "itemID;count", ou "item:...;count" pour l'équipement (garde suffixes et bonus)
local function shortItem(rec)
    if (rec.classID == 2 or rec.classID == 4) and rec.link then
        local s = rec.link:match("|H(item:[^|]+)|h")
        if s then return s .. ";" .. (rec.count or 1) end
    end
    return (rec.itemID or 0) .. ";" .. (rec.count or 1)
end

local function saveV2(info)
    local char = BR.char
    if not char or BR:IsGuildBag(info.bag) then return end   -- la guilde n'appartient pas au personnage
    local isBank = BR:IsBankBag(info.bag)
    local root = isBank and char.bank or char.bags
    if not root then return end
    local entry = root[info.bag]
    if not entry then entry = { items = {} }; root[info.bag] = entry end
    entry.size, entry.family, entry.link = info.size, info.family, info.link
    entry.items = entry.items or {}
    local items = wipe(entry.items)
    for slot = 1, info.size do
        local rec = info.slots[slot]
        if rec then items[slot] = shortItem(rec) end
    end
    if isBank then
        local data = BR:BankTabData()
        if data and #data > 0 then
            local tabs = wipe(char.bank.tabs or {})
            char.bank.tabs = tabs
            for i, tab in ipairs(data) do
                tabs[i] = { ID = tab.ID, name = tab.name, icon = goodIcon(tab.icon) or ICON_BAG }
            end
        end
    end
    if time then char.updated = time() end
end

-- remplit rec pour (bag, slot) ; renvoie false si l'emplacement est vide
local function fillRec(rec, bag, slot, family)
    local ci = BR:SlotInfo(bag, slot)
    if not ci or not (ci.itemID or ci.hyperlink) then return false end
    local link, itemID = ci.hyperlink, ci.itemID
    rec.bag, rec.slot = bag, slot
    rec.itemID, rec.link = itemID, link
    rec.icon = ci.iconFileID or ICON_QUESTION
    rec.count = ci.stackCount or 1
    rec.locked = ci.isLocked and true or false
    rec.isBound = ci.isBound and true or false
    rec.noValue = ci.hasNoValue and true or false
    rec.readable = ci.isReadable and true or false
    rec.bagFamily = family

    local s = link and staticInfo(link, itemID)
    if s then
        rec.pending = false
        rec.name, rec.ilvl, rec.reqLevel = s.name, s.ilvl, s.reqLevel
        rec.itemType, rec.itemSubType = s.itemType, s.itemSubType
        rec.maxStack, rec.equipLoc, rec.sellPrice = s.maxStack, s.equipLoc, s.sellPrice
        rec.classID, rec.subClassID, rec.family = s.classID, s.subClassID, s.family
        rec.quality = ci.quality or s.quality
    else
        -- infos pas encore reçues du serveur : on garde ce qu'on sait tout de suite, et on attend
        rec.pending = true
        addPending(itemID, bag)
        local _, iType, iSub, equipLoc, _, classID, subClassID
        if itemID then _, iType, iSub, equipLoc, _, classID, subClassID = itemInfoInstant(itemID) end
        rec.name = link and link:match("%[(.-)%]") or nil
        rec.ilvl, rec.reqLevel, rec.maxStack, rec.sellPrice = nil, nil, nil, nil
        rec.itemType, rec.itemSubType = iType, iSub
        rec.equipLoc = equipLoc or ""
        rec.classID, rec.subClassID = classID, subClassID
        rec.family = itemID and itemFamily(itemID) or 0
        rec.quality = ci.quality
    end

    local isQ, questID, active = questInfo(bag, slot)
    rec.isQuest = isQ or rec.classID == 12
    rec.questID, rec.questActive = questID, active
    rec.startsQuest = ((questID and not active) or (s and s.starts and not active)) and true or false
    rec.isNew = isNewItem(bag, slot)
    rec.isJunk = (rec.quality == 0) and not rec.noValue
    return true
end

-- lecture directe d'un emplacement, sans passer par la mémoire (le tri a besoin de l'état exact) ; nil = vide
function Data:ReadItem(bag, slot)
    local rec = {}
    return fillRec(rec, bag, slot, 0) and rec or nil
end

function Data:ScanBag(bag)
    local info = bags[bag]
    if not info then info = emptyBag(bag); bags[bag] = info end
    local recs = pool[bag]
    if not recs then recs = {}; pool[bag] = recs end

    local size = numSlots(bag)
    local free, family = freeSlots(bag)
    local kind = self:KindOf(bag, family)
    info.bag, info.size, info.free, info.family, info.kind = bag, size, free, family, kind
    bagLook(info, bag, kind)

    local slots = info.slots
    for slot = 1, size do
        local rec = recs[slot]
        if not rec then rec = {}; recs[slot] = rec end
        slots[slot] = fillRec(rec, bag, slot, family) and rec or false
    end
    for slot = size + 1, #slots do slots[slot] = nil end   -- le sac a rétréci (changé de sac)

    saveV2(info)
    return info
end

function Data:GetBag(bag)
    local info = bags[bag]
    if info then return info end
    -- jamais lu : on lit maintenant, sauf la banque loin du banquier (vide mais jamais nil)
    if (BR:IsBankBag(bag) and not BR.atBank) or (BR:IsGuildBag(bag) and not BR.atGuild) then
        info = emptyBag(bag)
        info.kind = "bank"
        bagLook(info, bag, "bank")
        info.size = 0
        bags[bag] = info
        return info
    end
    return self:ScanBag(bag)
end

function Data:GetItem(bag, slot)
    local info = bags[bag]
    local rec = info and info.slots[slot]
    return rec or nil
end

-- itérateur (bag, slot, rec|nil) dans l'ordre physique des sacs donnés
function Data:AllSlots(list)
    local i, slot, info = 1, 0, nil
    return function()
        while true do
            if not info then
                local bag = list and list[i]
                if bag == nil then return nil end
                info = self:GetBag(bag)
                slot = 0
            end
            slot = slot + 1
            if slot <= info.size then
                return info.bag, slot, info.slots[slot] or nil
            end
            info = nil
            i = i + 1
        end
    end
end

-- place libre : free, total, et le détail par type de sac
function Data:FreeSpace(list)
    local free, total, byKind = 0, 0, {}
    for _, bag in ipairs(list or {}) do
        local info = self:GetBag(bag)
        if info.size > 0 then
            local f = 0
            for slot = 1, info.size do
                if not info.slots[slot] then f = f + 1 end
            end
            if info.kind ~= "keyring" then free, total = free + f, total + info.size end   -- on n'y range que des clés
            local k = byKind[info.kind]
            if not k then k = { free = 0, total = 0 }; byKind[info.kind] = k end
            k.free, k.total = k.free + f, k.total + info.size
        end
    end
    return free, total, byKind
end

---------------------------------------------------------------------------
-- Événements propres à Data
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, itemID, success)
    if event == "GET_ITEM_INFO_RECEIVED" then Data:OnItemInfoReceived(itemID, success) end
end)
pcall(frame.RegisterEvent, frame, "GET_ITEM_INFO_RECEIVED")
Data.eventFrame = frame
