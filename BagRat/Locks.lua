-- Bag Rat : emplacements et objets verrouillés (le tri ne les touche pas, la vente non plus).
-- Données : BR.char.lockedSlots["bag:slot"] = true, BR.char.lockedItems[itemID] = true (propres à CE personnage).
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Locks = {}
BR.Locks = Locks

local empty = {}                                -- avant LOGIN, BR.char n'existe pas : rien n'est verrouillé

-- tables du personnage, créées à la demande (write = true) ; sinon une table vide en lecture seule
local function Store(write)
    local char = BR.char
    if not char then
        if write then return nil, nil end
        return empty, empty
    end
    if write then
        char.lockedSlots = char.lockedSlots or {}
        char.lockedItems = char.lockedItems or {}
    end
    return char.lockedSlots or empty, char.lockedItems or empty
end

local function SlotKey(bag, slot) return bag .. ":" .. slot end

local function ItemAt(bag, slot)
    local rec = BR.Data and BR.Data.GetItem and BR.Data:GetItem(bag, slot)
    if rec and rec.itemID then return rec.itemID end
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
end

-- verrou d'emplacement OU d'objet ; itemID facultatif (lu dans le sac s'il manque)
function Locks:IsLocked(bag, slot, itemID)
    local slots, items = Store(false)
    if bag and slot and slots[SlotKey(bag, slot)] then return true end
    if next(items) == nil then return false end
    if itemID == nil and bag and slot then itemID = ItemAt(bag, slot) end
    return itemID ~= nil and items[itemID] == true
end

function Locks:IsSlotLocked(bag, slot)
    local slots = Store(false)
    return slots[SlotKey(bag, slot)] == true
end

function Locks:IsItemLocked(itemID)
    local _, items = Store(false)
    return itemID ~= nil and items[itemID] == true
end

-- byItem = verrouiller l'objet partout (Maj+clic en mode cadenas)
-- Un clic simple sur un emplacement verrouillé seulement par son objet retire le verrou d'objet
-- (sinon on empilerait deux verrous et le joueur ne comprendrait pas pourquoi « ça reste verrouillé »).
function Locks:Toggle(bag, slot, byItem)
    local slots, items = Store(true)
    if not slots then
        if BR.Print then BR.Print(L["Pas encore prêt : réessaie dans un instant."]) end
        return
    end
    local key = SlotKey(bag, slot)
    local itemID = ItemAt(bag, slot)
    if byItem then
        if not itemID then
            if BR.Print then BR.Print(L["Maj+clic sur un objet pour le verrouiller partout ; ici il n'y a rien."]) end
            return
        end
        items[itemID] = (not items[itemID]) or nil
    elseif slots[key] then
        slots[key] = nil
    elseif itemID and items[itemID] then
        items[itemID] = nil
    else
        slots[key] = true
    end
    if BR.Fire then BR:Fire("LOCKS_CHANGED", bag, slot) end
end

function Locks:Count()
    local slots, items = Store(false)
    local n = 0
    for _ in pairs(slots) do n = n + 1 end
    for _ in pairs(items) do n = n + 1 end
    return n
end

-- vrai si au moins un verrou touche l'un de ces sacs (verrou d'objet : présent dans ces sacs)
function Locks:AnyIn(bags)
    local slots, items = Store(false)
    if next(slots) == nil and next(items) == nil then return false end
    local inSet = {}
    for _, b in ipairs(bags) do inSet[b] = true end
    for key in pairs(slots) do
        local b = tonumber(key:match("^(%-?%d+):"))
        if b and inSet[b] then return true end
    end
    if next(items) == nil then return false end
    if not (C_Container and C_Container.GetContainerNumSlots) then return true end
    for _, b in ipairs(bags) do
        for s = 1, C_Container.GetContainerNumSlots(b) or 0 do
            local id = ItemAt(b, s)
            if id and items[id] then return true end
        end
    end
    return false
end

function Locks:Clear()
    local slots, items = Store(true)
    if not slots then return end
    for k in pairs(slots) do slots[k] = nil end
    for k in pairs(items) do items[k] = nil end
    if BR.Fire then BR:Fire("LOCKS_CHANGED") end
end
