-- Bag Rat : actions en un clic. Vendre les gris (chez le marchand, jamais automatique, aucune suppression),
-- déposer les composants (banque), et le petit mot du rat quand il trouve des gris.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Actions = {}
BR.Actions = Actions

local format = string.format
local SELL_STEP = 0.15                          -- un objet toutes les 0,15 s
local DEPOSIT_STEP = 0.1
local BUYBACK = 12                              -- le marchand ne rend que les 12 dernières ventes
local CONFIRM_TIME = 5                          -- secondes pour reconfirmer au-delà de 12

local function Say(msg) if BR.Print then BR.Print(msg) end end
local function Settings() return (BR.db and BR.db.settings) or {} end
local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function Now() return GetTime and GetTime() or 0 end
local function After(sec, fn)
    if BR.After then return BR:After(sec, fn) end
    if C_Timer and C_Timer.After then return C_Timer.After(sec, fn) end
    fn()
end

local function Bags()
    if BR.InventoryBags then return BR:InventoryBags() end
    local list = {}
    for b = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do list[#list + 1] = b end
    return list
end

local function IsLocked(bag, slot, itemID)
    return BR.Locks and BR.Locks:IsLocked(bag, slot, itemID) or false
end

local function AtMerchant()
    if BR.atMerchant ~= nil then return BR.atMerchant end
    return MerchantFrame and MerchantFrame:IsShown() or false
end

---------------------------------------------------------------------------
-- Gris
---------------------------------------------------------------------------
-- objet gris vendable à cet emplacement ? renvoie itemID, prix total
local function JunkAt(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or not info.itemID then return nil end
    if info.quality ~= 0 or info.hasNoValue then return nil end
    if IsLocked(bag, slot, info.itemID) then return nil end
    local price = 0
    if C_Item and C_Item.GetItemInfo then
        price = select(11, C_Item.GetItemInfo(info.hyperlink or info.itemID)) or 0
    end
    return info.itemID, price * (info.stackCount or 1)
end

-- liste des gris non verrouillés : { {bag, slot, itemID, price}, ... }
function Actions:FindJunk()
    local list = {}
    for _, bag in ipairs(Bags()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id, price = JunkAt(bag, slot)
            if id then list[#list + 1] = { bag = bag, slot = slot, itemID = id, price = price } end
        end
    end
    return list
end

local selling                                   -- vente en cours : { queue, i, sold, money }
local confirmUntil                              -- nil = pas de confirmation en attente

function Actions:IsSelling() return selling ~= nil end

local function Money(c)
    if GetCoinTextureString then return GetCoinTextureString(c) end
    return tostring(c)
end

local function EndSell(reason)
    local s = selling
    if not s then return end
    selling = nil
    if s.sold > 0 then
        Say(format(L["Ton rat a vendu %d objets gris pour %s."], s.sold, Money(s.money)))
    end
    if reason then Say(reason) end
    if BR.Fire then BR:Fire("JUNK_SOLD", s.sold, s.money) end
end

local function SellNext()
    local s = selling
    if not s then return end
    if InCombat() then return EndSell(L["Vente interrompue : combat."]) end
    if not AtMerchant() then return EndSell(L["Vente interrompue : le marchand est parti."]) end
    local e = s.queue[s.i]
    if not e then return EndSell() end
    s.i = s.i + 1
    -- revérifie juste avant : l'objet a pu bouger, être verrouillé ou disparaître
    local id, price = JunkAt(e.bag, e.slot)
    if id == e.itemID then
        C_Container.UseContainerItem(e.bag, e.slot)
        s.sold = s.sold + 1
        s.money = s.money + (price or 0)
    end
    After(SELL_STEP, SellNext)
end

function Actions:SellJunk()
    if selling then return Say(L["Ton rat vend déjà, patience."]) end
    if InCombat() then return Say(L["Pas de vente en combat."]) end
    if not AtMerchant() then return Say(L["Il faut un marchand pour vendre."]) end
    local queue = self:FindJunk()
    if #queue == 0 then return Say(L["Aucun objet gris à vendre. Ton rat est déçu."]) end
    if #queue > BUYBACK and (not confirmUntil or Now() > confirmUntil) then
        confirmUntil = Now() + CONFIRM_TIME
        return Say(format(L["%d objets gris : au-delà de %d, le marchand ne pourra plus te les racheter. Reclique pour confirmer."],
            #queue, BUYBACK))
    end
    confirmUntil = nil
    selling = { queue = queue, i = 1, sold = 0, money = 0 }
    SellNext()
end

---------------------------------------------------------------------------
-- Composants vers la banque
---------------------------------------------------------------------------
local depositing

local function IsReagent(itemID)
    if not (C_Item and C_Item.GetItemInfoInstant) then return false end
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemID)
    return classID == 5 or classID == 7
end

function Actions:FindReagents()
    local list, locked = {}, false
    for _, bag in ipairs(Bags()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and IsReagent(info.itemID) then
                if IsLocked(bag, slot, info.itemID) then
                    locked = true
                else
                    list[#list + 1] = { bag = bag, slot = slot, itemID = info.itemID }
                end
            end
        end
    end
    return list, locked
end

local function DepositNext()
    local d = depositing
    if not d then return end
    if InCombat() or not BR.atBank then
        depositing = nil
        return Say(L["Dépôt interrompu."])
    end
    local e = d.queue[d.i]
    if not e then
        depositing = nil
        return Say(format(L["Ton rat a porté %d piles de composants à la banque."], d.done))
    end
    d.i = d.i + 1
    local info = C_Container.GetContainerItemInfo(e.bag, e.slot)
    if info and info.itemID == e.itemID and not IsLocked(e.bag, e.slot, e.itemID) then
        local bankType = Enum and Enum.BankType and Enum.BankType.Character
        C_Container.UseContainerItem(e.bag, e.slot, nil, bankType)
        d.done = d.done + 1
    end
    After(DEPOSIT_STEP, DepositNext)
end

function Actions:DepositReagents()
    if depositing then return end
    if InCombat() then return Say(L["Pas de dépôt en combat."]) end
    if not BR.atBank then return Say(L["Ouvre la banque pour déposer."]) end
    local queue, anyLocked = self:FindReagents()
    -- le dépôt du jeu ignore nos cadenas (et suit les filtres des onglets, donc pas seulement les composants) :
    -- on ne l'utilise que si AUCUN cadenas n'existe ; sinon dépôt un par un, cadenas respectés
    local noLocks = not anyLocked and not (BR.Locks and BR.Locks.Count and BR.Locks:Count() > 0)
    if noLocks and C_Bank and C_Bank.AutoDepositItemsIntoBank and Enum and Enum.BankType then
        C_Bank.AutoDepositItemsIntoBank(Enum.BankType.Character)
        return true
    end
    if #queue == 0 then return Say(L["Aucun composant à déposer."]) end
    depositing = { queue = queue, i = 1, done = 0 }
    DepositNext()
end

---------------------------------------------------------------------------
-- Le petit mot du rat (une fois par session, à l'ouverture des sacs)
---------------------------------------------------------------------------
local greeted = false
function Actions:Greet()
    if greeted or Settings().junkHello == false then return end
    greeted = true
    local n = #self:FindJunk()
    if n == 1 then
        Say(L["Ton rat a trouvé 1 objet gris."])
    elseif n > 1 then
        Say(format(L["Ton rat a trouvé %d objets gris."], n))
    end
end

---------------------------------------------------------------------------
-- Branchements
---------------------------------------------------------------------------
local function RefreshHeaders()
    local UI = BR.UI
    if not UI then return end
    if UI.RefreshHeader then
        UI:RefreshHeader()
    elseif UI.Refresh then
        UI:Refresh("inventory")
    end
end

if BR.On then
    BR:On("LOGIN", function()
        local UI = BR.UI
        if UI and UI.AddHeaderButton then
            UI:AddHeaderButton("sellJunk", {
                icon = "Interface\\Icons\\INV_Misc_Coin_02",
                order = 20,
                where = "inventory",
                shown = function() return AtMerchant() end,
                tooltip = function()
                    local n = #Actions:FindJunk()
                    return L["Vendre les gris"] .. "\n|cffffffff" .. format(L["%d objet(s) gris non verrouillé(s)."], n) .. "|r"
                end,
                onClick = function() Actions:SellJunk() end,
            })
            UI:AddHeaderButton("deposit", {
                icon = "Interface\\Icons\\INV_Misc_Herb_19",
                order = 30,
                where = "bank",
                tooltip = L["Déposer les composants"],
                onClick = function() Actions:DepositReagents() end,
            })
        end
        -- la fenêtre des sacs : BR.UI:Window("inventory").frame (Frame.lua)
        local win = UI and UI.Window and UI:Window("inventory")
        if win and win.frame and win.frame.HookScript then
            win.frame:HookScript("OnShow", function() Actions:Greet() end)
        end
    end)
    BR:On("MERCHANT_OPENED", RefreshHeaders)
    BR:On("MERCHANT_CLOSED", function()
        if selling then EndSell(L["Vente interrompue : le marchand est parti."]) end
        RefreshHeaders()
    end)
    BR:On("COMBAT", function(_, on)
        if on and selling then EndSell(L["Vente interrompue : combat."]) end
        if on then depositing = nil end
    end)
    BR:On("BANK_CLOSED", function() depositing = nil end)
end
