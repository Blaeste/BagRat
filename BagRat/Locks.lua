-- Bag Rat : emplacements et objets verrouillés (le tri ne les touche pas, la vente non plus).
-- Données : BR.char.lockedSlots["bag:slot"] = itemID (true = place vide), BR.char.lockedItems[itemID] = true (propres à CE personnage).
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
    return slots[SlotKey(bag, slot)] ~= nil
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
        slots[key] = itemID or true
    end
    if BR.Fire then BR:Fire("LOCKS_CHANGED", bag, slot) end
end

-- ids des objets verrouillés, où qu'ils soient : { [itemID] = true }
function Locks:IDs()
    local slots, items = Store(false)
    local set = {}
    for _, v in pairs(slots) do if v ~= true then set[v] = true end end
    for id in pairs(items) do set[id] = true end
    return set
end

---------------------------------------------------------------------------
-- Le cadenas suit son objet : quand le joueur déplace un objet verrouillé, le verrou va avec lui.
-- Appelé par le cœur après chaque lecture des sacs, avant l'affichage. Un objet parti d'un côté et arrivé de l'autre
-- peut tomber dans deux lots différents : on accepte une arrivée vieille de FOLLOW secondes.
-- Objet consommé, vendu ou équipé : le cadenas garde la place.
---------------------------------------------------------------------------
local FOLLOW = 2
local seen, known, arrived = {}, {}, {}

function Locks:Follow(dirty)
    local slots = Store(true)
    if not slots or not BR.Data then return end
    local now = GetTime and GetTime() or 0
    for bag in pairs(dirty) do
        local info = BR.Data:GetBag(bag)
        for slot = 1, info and info.size or 0 do
            local rec = info.slots[slot]
            local key, id = SlotKey(bag, slot), rec and rec.itemID or false
            if seen[key] ~= id then
                seen[key] = id
                arrived[key] = known[bag] and now or nil      -- première lecture : rien ne vient « d'arriver »
            end
        end
        if info and info.size > 0 then known[bag] = true end
    end
    local lost
    for key, id in pairs(slots) do
        local cur = seen[key]
        if cur ~= nil and cur ~= id then
            lost = lost or {}
            lost[#lost + 1] = key
        end
    end
    if not lost then return end
    table.sort(lost)
    local ids = {}
    for i, key in ipairs(lost) do ids[i] = slots[key]; slots[key] = nil end
    local moved = false
    for i, key in ipairs(lost) do
        local id, best = ids[i], nil
        if id ~= true then
            for k, at in pairs(arrived) do
                if seen[k] == id and not slots[k] and now - at <= FOLLOW and (not best or at > arrived[best]) then best = k end
            end
        end
        if best then
            slots[best] = id
            moved = true
            lost[i] = false
        end
    end
    for i, key in ipairs(lost) do
        if key and not slots[key] then
            local cur = seen[key]
            -- place reprise par un autre objet : le cadenas l'adopte, mais laisse d'abord le temps au premier de réapparaître
            local adopt = cur and (ids[i] == true or not arrived[key] or now - arrived[key] > FOLLOW)
            slots[key] = adopt and cur or ids[i]
        end
    end
    if moved and BR.Fire then BR:Fire("LOCKS_CHANGED") end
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
