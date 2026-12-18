-- Bag Rat : banque de guilde.
-- Chaque onglet devient un « faux sac » numéroté 1000 + onglet : vues, recherche, couleurs, cadenas et tri marchent
-- sans rien savoir de la guilde. Les accès aux emplacements passent par BR:NumSlots / SlotInfo / SlotID / PickupSlot.
-- Un seul onglet à la fois, comme dans le jeu : chacun a ses droits, et passer un objet d'un onglet à l'autre
-- compterait comme un retrait. Argent, journal et achat d'onglets : fenêtre du jeu, à un clic.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Guild = { BASE = 1000, SIZE = 98 }
BR.Guild = Guild
BR.atGuild = false

local BASE = Guild.BASE

function BR:IsGuildBag(bag) return type(bag) == "number" and bag > BASE end
local function Tab(bag) return bag - BASE end

function Guild:Available()
    return GetGuildBankItemInfo and GetGuildBankItemLink and PickupGuildBankItem and GetGuildBankTabInfo
        and GetCurrentGuildBankTab and QueryGuildBankTab and true or false
end

-- nom, icône, visible, dépôt permis, retraits par jour (-1 = sans limite), retraits restants
function Guild:TabInfo(bag)
    if not (BR.atGuild and self:Available()) then return nil end
    return GetGuildBankTabInfo(Tab(bag))
end

function Guild:Current() return BASE + (self.tab or 1) end
function Guild:Tabs()
    local list = {}
    for i = 1, BR.atGuild and GetNumGuildBankTabs and GetNumGuildBankTabs() or 0 do list[i] = BASE + i end
    return list
end
function BR:GuildBags() return { Guild:Current() } end

-- infobulle d'un onglet : nom et droits
function Guild:TabTooltip(owner, bag)
    local name, _, viewable, canDeposit, withdrawals, left = self:TabInfo(bag)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText((name and name ~= "") and name or L["Onglet %d"]:format(Tab(bag)), 1, 0.82, 0)
    if not viewable then
        GameTooltip:AddLine(L["Onglet fermé pour ton rang."], 1, 0.5, 0.4)
    else
        if not canDeposit then GameTooltip:AddLine(L["Dépôt interdit pour ton rang."], 0.8, 0.8, 0.8) end
        if withdrawals == 0 then
            GameTooltip:AddLine(L["Retrait interdit pour ton rang."], 0.8, 0.8, 0.8)
        elseif (withdrawals or -1) > 0 and bag == self:Current() then
            GameTooltip:AddLine((L["Retraits restants aujourd'hui : %d"]):format(left or 0), 1, 1, 1)
        end
    end
    GameTooltip:Show()
end

-- droit de ranger un onglet : y déposer ET en retirer
function Guild:CanSort()
    local _, _, viewable, canDeposit, withdrawals = self:TabInfo(self:Current())
    return viewable and canDeposit and (withdrawals or 0) ~= 0 and true or false
end

---------------------------------------------------------------------------
-- Accès commun aux emplacements : sacs, banque, guilde
---------------------------------------------------------------------------
function BR:NumSlots(bag)
    if self:IsGuildBag(bag) then
        local _, _, viewable = Guild:TabInfo(bag)
        return viewable and Guild.SIZE or 0
    end
    return C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag) or 0
end

-- même table que C_Container.GetContainerItemInfo ; nil = vide
function BR:SlotInfo(bag, slot)
    if not self:IsGuildBag(bag) then
        return C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
    end
    if not (self.atGuild and Guild:Available()) then return nil end
    local link = GetGuildBankItemLink(Tab(bag), slot)
    if not link then return nil end
    local icon, count, locked, _, quality = GetGuildBankItemInfo(Tab(bag), slot)
    return { hyperlink = link, itemID = tonumber(link:match("item:(%d+)")), iconFileID = icon,
        stackCount = (count and count > 0) and count or 1, isLocked = locked and true or false, quality = quality }
end

function BR:SlotID(bag, slot)
    if self:IsGuildBag(bag) then
        local info = self:SlotInfo(bag, slot)
        return info and info.itemID
    end
    return C_Container and C_Container.GetContainerItemID and C_Container.GetContainerItemID(bag, slot)
end

function BR:PickupSlot(bag, slot)
    if self:IsGuildBag(bag) then return PickupGuildBankItem(Tab(bag), slot) end
    return C_Container.PickupContainerItem(bag, slot)
end

function BR:ShowSlotTooltip(bag, slot)
    if self:IsGuildBag(bag) then
        if GameTooltip.SetGuildBankItem then GameTooltip:SetGuildBankItem(Tab(bag), slot) end
    elseif GameTooltip.SetBagItem then
        GameTooltip:SetBagItem(bag, slot)
    end
end

---------------------------------------------------------------------------
-- Bouton d'une case de guilde. Pas le gabarit des sacs : son clic viserait un vrai sac du joueur.
---------------------------------------------------------------------------
function Guild:CreateButton(name, parent, bag, slot)
    local ok, b = pcall(CreateFrame, "ItemButton", name, parent)
    if not ok or not b then b = CreateFrame("Button", name, parent, "ItemButtonTemplate") end
    local tab = Tab(bag)
    local function Pick()
        PickupGuildBankItem(tab, slot)
        if BR.Drop then
            BR.Drop.lastBag, BR.Drop.lastSlot = bag, slot
            BR.Drop:Update()
        end
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b.SplitStack = function(_, n) SplitGuildBankItem(tab, slot, n) end      -- appelé par la fenêtre « diviser » du jeu
    b:SetScript("OnClick", function(self, btn)
        local link = GetGuildBankItemLink(tab, slot)
        if link and HandleModifiedItemClick and HandleModifiedItemClick(link) then return end
        local held = GetCursorInfo()
        if held == "money" or held == "guildbankmoney" then return end      -- l'argent : fenêtre du jeu seulement
        if IsModifiedClick("SPLITSTACK") then
            local info = BR:SlotInfo(bag, slot)
            if info and not held and not info.isLocked and info.stackCount > 1 and StackSplitFrame then
                StackSplitFrame:OpenStackSplitFrame(info.stackCount, self, "BOTTOMLEFT", "TOPLEFT")
            end
        elseif btn == "RightButton" then
            if link and AutoStoreGuildBankItem then AutoStoreGuildBankItem(tab, slot) end
        else
            Pick()
        end
    end)
    b:SetScript("OnDragStart", Pick)
    b:SetScript("OnReceiveDrag", Pick)
    b:SetScript("OnEnter", function(self)
        if not GetGuildBankItemLink(tab, slot) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        BR:ShowSlotTooltip(bag, slot)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

---------------------------------------------------------------------------
-- Ouverture, fermeture, onglets
---------------------------------------------------------------------------
local function Load(tab)
    Guild.tab = tab
    QueryGuildBankTab(tab)                                 -- le contenu arrive plus tard : GUILDBANKBAGSLOTS_CHANGED
    BR:MarkDirty(BASE + tab)
    BR:Flush()
end

function Guild:Open()
    if BR.atGuild or not self:Available() then return end
    BR.atGuild = true
    local tab = GetCurrentGuildBankTab() or 0
    local function Visible(i) return i > 0 and (select(3, GetGuildBankTabInfo(i))) end
    if not Visible(tab) then
        tab = 1
        for i = 1, GetNumGuildBankTabs and GetNumGuildBankTabs() or 0 do
            if Visible(i) then tab = i; break end
        end
        if SetCurrentGuildBankTab then SetCurrentGuildBankTab(tab) end
    end
    Load(tab)
    BR:Fire("GUILD_OPENED")
end

function Guild:Close()
    if not BR.atGuild then return end
    BR.atGuild = false
    BR:Fire("GUILD_CLOSED")
end

function Guild:Select(bag)
    local _, _, viewable = self:TabInfo(bag)
    if not viewable or bag == self:Current() then return end
    if GetCursorInfo() then return BR.Print(L["Lâche d'abord l'objet que tu tiens."]) end
    BR:Fire("GUILD_TAB")
    if SetCurrentGuildBankTab then SetCurrentGuildBankTab(Tab(bag)) end   -- les dépôts par clic droit vont dans cet onglet
    Load(Tab(bag))
    if BR.UI then BR.UI:Refresh("guild", true) end
end

-- met fin à la discussion avec le coffre (fermeture de notre fenêtre)
function Guild:Leave()
    if not BR.atGuild then return end
    if CloseGuildBankFrame then
        CloseGuildBankFrame()
    elseif C_PlayerInteractionManager and C_PlayerInteractionManager.ClearInteraction then
        C_PlayerInteractionManager.ClearInteraction(Enum.PlayerInteractionType.GuildBanker)
    end
end

local function Changed()
    if not BR.atGuild then return end
    local tab = GetCurrentGuildBankTab() or 0
    if tab > 0 and tab ~= Guild.tab then                    -- onglet changé depuis la fenêtre du jeu
        BR:Fire("GUILD_TAB")
        Guild.tab = tab
        if BR.UI then BR.UI:Refresh("guild", true) end
    end
    BR:MarkDirty(Guild:Current())
end

local function IsGuild(kind)
    local t = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
    return t ~= nil and kind == t
end

local ev = {
    GUILDBANKFRAME_OPENED = function() Guild:Open() end,
    GUILDBANKFRAME_CLOSED = function() Guild:Close() end,
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = function(kind) if IsGuild(kind) then Guild:Open() end end,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(kind) if IsGuild(kind) then Guild:Close() end end,
    GUILDBANKBAGSLOTS_CHANGED = Changed,
    GUILDBANK_ITEM_LOCK_CHANGED = Changed,
    GUILDBANK_UPDATE_TABS = Changed,
    GUILDBANK_UPDATE_MONEY = function() if BR.atGuild then BR:Fire("MONEY") end end,
}
local frame = CreateFrame and CreateFrame("Frame")
if not frame then return end                              -- tests hors jeu
frame:SetScript("OnEvent", function(_, event, ...) ev[event](...) end)
for event in pairs(ev) do pcall(frame.RegisterEvent, frame, event) end
