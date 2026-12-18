-- Bag Rat : tri fiable.
--  * Sort:Plan(snapshot)  -> moves   planificateur PUR (aucun appel d'API), testé hors jeu (tests/test_sort.lua)
--  * Sort:Start(which)               exécuteur pas à pas, avec toutes les sécurités
--  * Sort:Run(which)                 choisit tri serveur ou tri Bag Rat selon settings.sortMode et les verrous
-- Règles du plan : piles partielles complétées, ordre (classe, sous-classe, qualité desc., ilvl desc., nom, id),
-- sacs spéciaux remplis d'abord avec ce qui y a droit (et JAMAIS autre chose), verrous immobiles et intouchables.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Sort = {}
BR.Sort = Sort

local floor, format, max = math.floor, string.format, math.max

---------------------------------------------------------------------------
-- Outils purs
---------------------------------------------------------------------------
-- ET binaire sans dépendre de la lib bit (le jeu l'a, mais le planificateur reste pur)
local function band(a, b)
    if bit and bit.band then return bit.band(a, b) end
    local r, p = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + p end
        a, b, p = floor(a / 2), floor(b / 2), p * 2
    end
    return r
end

-- un objet peut-il aller dans un sac de cette famille ? (0 = sac normal : tout y va)
local function Compatible(itemFamily, bagFamily)
    if not bagFamily or bagFamily == 0 then return true end
    return band(itemFamily or 0, bagFamily) ~= 0
end
Sort.Compatible = Compatible

-- clé d'ordre : classe, sous-classe, qualité décroissante, ilvl décroissant, nom (l'id départage ensuite)
function Sort.MakeKey(classID, subClassID, quality, ilvl, name)
    return format("%03d|%03d|%d|%04d|%s",
        classID or 99, subClassID or 99, 9 - (quality or 1), 9999 - (ilvl or 0), (name or ""):lower())
end

local function Before(a, b)
    if a.key ~= b.key then return a.key < b.key end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    if a.count ~= b.count then return a.count > b.count end   -- piles pleines d'abord, la partielle à la fin
    return a.pos < b.pos                                       -- stable : l'ordre physique départage
end

local function Same(a, b)
    return a and b and a.itemID == b.itemID and a.count == b.count and a.key == b.key
end

---------------------------------------------------------------------------
-- Planificateur
-- snapshot = { {bag, slot, family, itemID, count, maxStack, itemFamily, key, locked}, ... } dans l'ordre physique
--   family = famille du SAC (0 = normal) ; itemFamily = famille de l'OBJET (0 pour un sac rangé dans un sac !)
-- opts.reverse = remplir depuis la fin (places libres au début)
-- Renvoie moves = { {fromBag, fromSlot, toBag, toSlot}, ... } et le nombre d'objets impossibles à placer.
-- Un mouvement = « prendre la source, poser sur la cible » : échange si la cible est occupée,
-- fusion si c'est le même objet en pile partielle.
---------------------------------------------------------------------------
function Sort:Plan(snapshot, opts)
    opts = opts or {}
    local slots, cur = {}, {}
    for i, s in ipairs(snapshot) do
        slots[i] = { bag = s.bag, slot = s.slot, family = s.family or 0, locked = s.locked and true or false }
        if s.itemID then
            cur[i] = {
                itemID = s.itemID, count = max(1, s.count or 1), maxStack = max(1, s.maxStack or 1),
                itemFamily = s.itemFamily or 0, key = s.key or "",
            }
        else
            cur[i] = false
        end
    end
    local n = #slots
    local moves = {}
    local function Emit(a, b)
        moves[#moves + 1] = { fromBag = slots[a].bag, fromSlot = slots[a].slot, toBag = slots[b].bag, toSlot = slots[b].slot }
    end
    local function Free(i) return not slots[i].locked end

    -- 1) compléter les piles partielles (de la dernière vers la première, hors verrous)
    local partials = {}
    for i = 1, n do
        local it = cur[i]
        if it and Free(i) and it.maxStack > 1 and it.count < it.maxStack then
            local list = partials[it.itemID]
            if not list then list = {}; partials[it.itemID] = list end
            list[#list + 1] = i
        end
    end
    for _, list in pairs(partials) do
        local a, b = 1, #list
        while a < b do
            local dst, src = cur[list[a]], cur[list[b]]
            local give = math.min(src.count, dst.maxStack - dst.count)
            Emit(list[b], list[a])
            dst.count = dst.count + give
            src.count = src.count - give
            if src.count == 0 then cur[list[b]] = false; b = b - 1 end
            if dst.count >= dst.maxStack then a = a + 1 end
        end
    end

    -- 2) où doit aller chaque objet ?
    local items = {}
    for i = 1, n do
        if cur[i] and Free(i) then
            cur[i].pos = i
            items[#items + 1] = cur[i]
        end
    end
    table.sort(items, Before)
    local special, normal = {}, {}
    for i = 1, n do
        if Free(i) then
            local list = (slots[i].family ~= 0) and special or normal
            list[#list + 1] = i
        end
    end
    if opts.reverse then
        local function Flip(t) for a = 1, floor(#t / 2) do t[a], t[#t + 1 - a] = t[#t + 1 - a], t[a] end end
        Flip(special); Flip(normal)
    end
    local target, used = {}, {}
    for _, t in ipairs(special) do                      -- sacs spéciaux d'abord, objets compatibles seulement
        for k, it in ipairs(items) do
            if not used[k] and it.itemFamily ~= 0 and Compatible(it.itemFamily, slots[t].family) then
                target[t], used[k] = it, true
                break
            end
        end
    end
    local order, g = {}, 1
    for _, t in ipairs(special) do if target[t] then order[#order + 1] = t end end
    local stuck = 0
    for k, it in ipairs(items) do
        if not used[k] then
            local t = normal[g]
            if t then
                target[t] = it
                order[#order + 1] = t
                g = g + 1
            else
                stuck = stuck + 1                       -- ne devrait pas arriver (objet hors-la-loi dans un sac spécial)
            end
        end
    end

    -- 3) mouvements : on place chaque cible dans l'ordre ; une place réglée n'est plus jamais touchée
    local done = {}
    for i = 1, n do if not Free(i) then done[i] = true end end
    local function Swap(a, b)
        Emit(a, b)
        cur[a], cur[b] = cur[b], cur[a]
    end
    for _, t in ipairs(order) do
        local want = target[t]
        if not Same(cur[t], want) then
            local s
            for i = 1, n do
                if not done[i] and i ~= t and Same(cur[i], want) then s = i; break end
            end
            if s then
                local x = cur[t]
                if x and not Compatible(x.itemFamily, slots[s].family) then
                    -- l'objet chassé n'a pas le droit d'aller dans le sac de la source : détour par une place vide
                    local e
                    for i = 1, n do
                        if not done[i] and i ~= s and i ~= t and not cur[i] and Compatible(x.itemFamily, slots[i].family) then
                            e = i; break
                        end
                    end
                    if e then
                        Swap(t, e)
                        Swap(s, t)
                        done[t] = true
                    else
                        stuck = stuck + 1
                    end
                else
                    Swap(s, t)
                    done[t] = true
                end
            else
                stuck = stuck + 1
            end
        else
            done[t] = true
        end
    end
    return moves, stuck
end

---------------------------------------------------------------------------
-- Instantané du jeu (lecture directe de l'API : les données de Data peuvent avoir un lot de retard pendant le tri)
---------------------------------------------------------------------------
local function BagFamily(bag)
    if bag == 0 or not (C_Container and C_Container.GetContainerNumFreeSlots) then return 0 end
    local _, family = C_Container.GetContainerNumFreeSlots(bag)
    return family or 0
end

local function ItemFamily(itemID, classID)
    -- un sac, carquois ou giberne RANGÉ renvoie la famille de ce qu'il contient (flèches, balles) : piège.
    -- Conteneurs = classID 1, carquois / gibernes = classID 11 sur ce client.
    if classID == 1 or classID == 11 then return 0 end
    local f = (C_Item and C_Item.GetItemFamily) and C_Item.GetItemFamily(itemID) or (GetItemFamily and GetItemFamily(itemID))
    return f or 0
end

-- renvoie snapshot, pending (nombre d'objets dont le jeu n'a pas encore les infos)
function Sort:Snapshot(bags)
    local snap, pending = {}, 0
    local Locks = BR.Locks
    -- sac de composants moderne (emplacement 5) : il n'accepte que certains composants et le jeu ne donne pas de
    -- famille fiable pour le savoir. Le tri Bag Rat n'y touche donc pas (ni sortie, ni entrée) : aucun refus possible.
    local reagentBag = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    for _, bag in ipairs(bags) do
        local family = BagFamily(bag)
        local frozen = reagentBag ~= nil and bag == reagentBag
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local e = { bag = bag, slot = slot, family = family }
            if info and info.itemID then
                local id = info.itemID
                local name, _, quality, ilvl, _, _, _, maxStack, _, _, _, classID, subClassID
                if C_Item and C_Item.GetItemInfo then
                    name, _, quality, ilvl, _, _, _, maxStack, _, _, _, classID, subClassID = C_Item.GetItemInfo(info.hyperlink or id)
                end
                if not name then
                    pending = pending + 1
                    if C_Item and C_Item.GetItemInfoInstant then
                        local _, _, _, _, _, c, sc = C_Item.GetItemInfoInstant(id)
                        classID, subClassID = c, sc
                    end
                    maxStack = info.stackCount                 -- inconnu : on ne fusionne pas cette pile
                end
                e.itemID = id
                e.count = info.stackCount or 1
                e.maxStack = maxStack or info.stackCount or 1
                e.itemFamily = ItemFamily(id, classID)
                e.key = Sort.MakeKey(classID, subClassID, quality or info.quality, ilvl, name)
            end
            e.locked = frozen or (Locks and Locks:IsLocked(bag, slot, e.itemID)) or false
            snap[#snap + 1] = e
        end
    end
    return snap, pending
end

---------------------------------------------------------------------------
-- Exécuteur pas à pas
---------------------------------------------------------------------------
local MAX_TIME = 20                                     -- secondes
local STEP = 0.05                                       -- cadence de vérification
local SERVER_COOLDOWN = 3                               -- anti-rebond du tri serveur

local run                                               -- état du tri en cours (nil = rien)
local runner = CreateFrame and CreateFrame("Frame")     -- OnUpdate posé seulement pendant un tri
local lastServer = {}

local function Settings() return (BR.db and BR.db.settings) or {} end

local function Say(msg) if BR.Print then BR.Print(msg) end end

local function BagsFor(which)
    local bags = {}
    local list = (which == "bank") and (BR.BankBags and BR:BankBags()) or (BR.InventoryBags and BR:InventoryBags())
    if not list then
        list = {}
        local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
        if which ~= "bank" then for b = 0, last do list[#list + 1] = b end end
    end
    for _, b in ipairs(list) do
        if b ~= KEYRING_CONTAINER and b ~= -2 then bags[#bags + 1] = b end   -- le trousseau ne se trie pas
    end
    return bags
end

local function SlotBusy(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    return info and info.isLocked
end

local function CursorBusy() return GetCursorInfo and GetCursorInfo() ~= nil end

function Sort:IsRunning() return run ~= nil end

local function Finish(msg)
    if not run then return end
    local r = run
    run = nil
    if runner then runner:SetScript("OnUpdate", nil) end
    if ClearCursor then ClearCursor() end
    if msg then Say(msg) end
    if BR.Fire then BR:Fire("SORT_DONE", r.which, r.total) end
end

function Sort:Stop(msg) Finish(msg or L["Tri arrêté."]) end

local function Replan()
    local snap, pending = Sort:Snapshot(run.bags)
    if pending > 0 and run.waitInfo < 10 then           -- le jeu charge encore des noms : on patiente un peu
        run.waitInfo = run.waitInfo + 1
        run.wait = 0.2
        return nil
    end
    run.slots = #snap
    run.cap = run.cap or 2 * #snap
    local moves = Sort:Plan(snap, { reverse = Settings().reverseSort })
    return moves
end

local function Step(_, elapsed)
    local r = run
    if not r then return end
    r.clock = r.clock + elapsed
    r.acc = r.acc + elapsed
    if InCombatLockdown and InCombatLockdown() then return Finish(L["Tri interrompu : combat. Ton rat se cache sous une botte."]) end
    if r.which == "bank" and BR.atBank == false then return Finish(L["Tri interrompu : la banque est fermée."]) end
    if r.clock > MAX_TIME then return Finish(L["Tri arrêté : trop long (20 s). Relance-le si besoin."]) end
    if r.acc < (r.wait or STEP) then return end
    r.acc, r.wait = 0, nil

    -- on attend que les deux emplacements du dernier mouvement soient libérés par le serveur
    if r.last then
        if CursorBusy() or SlotBusy(r.last.fromBag, r.last.fromSlot) or SlotBusy(r.last.toBag, r.last.toSlot) then return end
        r.last = nil
    end

    if not r.moves or r.index > #r.moves then
        local moves = Replan()
        if not moves then return end
        if #moves == 0 then
            if r.total == 0 then return Finish(L["Déjà rangé. Ton rat est fier de toi."]) end
            return Finish(format(L["Rangé ! %d déplacements."], r.total))
        end
        -- garde-fou : si une passe complète ne réduit pas le travail restant deux fois de suite, on lâche
        if r.prev and #moves >= r.prev then
            r.stall = r.stall + 1
            if r.stall >= 2 then return Finish(L["Tri arrêté : ça ne bouge plus (un objet récalcitrant ?)."]) end
        else
            r.stall = 0
        end
        r.prev = #moves
        r.moves, r.index = moves, 1
    end

    local m = r.moves[r.index]
    r.index = r.index + 1
    if r.total >= r.cap then return Finish(L["Tri arrêté : trop de déplacements, par sécurité."]) end
    if CursorBusy() then return Finish(L["Tri arrêté : le curseur tient un objet."]) end
    C_Container.PickupContainerItem(m.fromBag, m.fromSlot)
    C_Container.PickupContainerItem(m.toBag, m.toSlot)
    r.total = r.total + 1
    if CursorBusy() then                                -- le jeu a refusé : on repose et on arrête net
        return Finish(L["Tri arrêté : le jeu a refusé un déplacement."])
    end
    r.last = m
end

-- tri Bag Rat (respecte les verrous) ; which = "inventory" | "bank"
function Sort:Start(which)
    which = which or "inventory"
    if run then return Say(L["Ton rat trie déjà, patience."]) end
    if InCombatLockdown and InCombatLockdown() then return Say(L["Pas de tri en combat."]) end
    if CursorBusy() then return Say(L["Lâche d'abord l'objet que tu tiens."]) end
    if which == "bank" and not BR.atBank then return Say(L["Ouvre la banque pour la trier."]) end
    if not (C_Container and C_Container.PickupContainerItem) or not runner then return end
    run = { which = which, bags = BagsFor(which), clock = 0, acc = STEP, total = 0, index = 1, stall = 0, waitInfo = 0 }
    runner:SetScript("OnUpdate", Step)
end

-- tri du serveur : un clic = un appel, jamais relancé tout seul
function Sort:Server(which)
    which = which or "inventory"
    if run then return Say(L["Ton rat trie déjà, patience."]) end
    local now = GetTime and GetTime() or 0
    if lastServer[which] and now - lastServer[which] < SERVER_COOLDOWN then
        return Say(L["Doucement : le serveur range encore."])
    end
    if InCombatLockdown and InCombatLockdown() then return Say(L["Pas de tri en combat."]) end
    if CursorBusy() then return Say(L["Lâche d'abord l'objet que tu tiens."]) end
    local C = C_Container or {}
    if which == "bank" then
        if not BR.atBank then return Say(L["Ouvre la banque pour la trier."]) end
        if C.SortBank and Enum and Enum.BankType then
            C.SortBank(Enum.BankType.Character)
        elseif C.SortBankBags then
            C.SortBankBags()
        else
            return Sort:Start(which)
        end
    else
        if not C.SortBags then return Sort:Start(which) end
        C.SortBags()
    end
    lastServer[which] = now
    return true
end

-- point d'entrée du bouton « Trier » et de /bagrat sort
-- auto : serveur s'il n'y a aucun verrou dans ces sacs, sinon Bag Rat. server : idem (le serveur ignore les verrous,
-- on ne trahit pas un cadenas). addon : toujours Bag Rat.
function Sort:Run(which)
    which = which or "inventory"
    local mode = Settings().sortMode or "auto"
    if mode ~= "addon" then
        local locked = BR.Locks and BR.Locks:AnyIn(BagsFor(which))
        if not locked and not Settings().reverseSort then return Sort:Server(which) end
        if locked and mode == "server" then Say(L["Des verrous sont posés : tri Bag Rat pour les respecter."]) end
    end
    return Sort:Start(which)
end

---------------------------------------------------------------------------
-- Bouton d'en-tête « Trier » (clic droit : menu court)
---------------------------------------------------------------------------
local function SortMenu(owner)
    local s = Settings()
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(L["Tri"])
            root:CreateCheckbox(L["Sens inverse (places libres en premier)"],
                function() return s.reverseSort end,
                function() s.reverseSort = not s.reverseSort end)
            root:CreateButton(L["Forcer le tri Bag Rat"], function() Sort:Start(owner.which or "inventory") end)
        end)
    else
        s.reverseSort = not s.reverseSort
        Say(s.reverseSort and L["Tri en sens inverse."] or L["Tri dans le sens normal."])
    end
end

if BR.On then
    BR:On("LOGIN", function()
        if not (BR.UI and BR.UI.AddHeaderButton) then return end
        BR.UI:AddHeaderButton("sort", {
            icon = "Interface\\Icons\\INV_Pet_Broom",
            order = 10,
            where = "both",
            tooltip = function()
                return L["Trier"] .. "\n|cffffffff" .. L["Clic droit : options du tri"] .. "|r"
            end,
            onClick = function(self, btn, which)
                if btn == "RightButton" then
                    self.which = which
                    return SortMenu(self)
                end
                Sort:Run(which)
            end,
        })
    end)
    BR:On("COMBAT", function(_, on) if on and run then Finish(L["Tri interrompu : combat. Ton rat se cache sous une botte."]) end end)
    BR:On("BANK_CLOSED", function() if run and run.which == "bank" then Finish(L["Tri interrompu : la banque est fermée."]) end end)
end
