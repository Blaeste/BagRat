-- Bag Rat : bande de suivi en bas du sac. Monnaies suivies dans le jeu (« Afficher dans le sac ») + objets choisis
-- d'un clic molette, avec leur nombre total dans les sacs. Rien à suivre : la bande disparaît.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L
local Kit = ns.Kit

local Track = {}
BR.Track = Track

local CELL_W, CELL_H, ICON = 64, 20, 16

local function Tracked() return BR.char and BR.char.tracked or {} end

local function Count(itemID)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(itemID) or 0 end
    local n = 0
    for _, bag in ipairs(BR:InventoryBags()) do
        for _, rec in pairs(BR.Data:GetBag(bag).slots) do
            if rec and rec.itemID == itemID then n = n + (rec.count or 1) end
        end
    end
    return n
end

local function Icon(itemID)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(itemID) end
    if C_Item and C_Item.GetItemInfoInstant then return (select(5, C_Item.GetItemInfoInstant(itemID))) end
end

local function Short(n)
    if n >= 1000000 then return ("%.1fM"):format(n / 1000000) end
    if n >= 100000 then return ("%dk"):format(math.floor(n / 1000)) end
    return tostring(n)
end

-- ce qu'il faut montrer : { { item = id } ou { currency = id, name }, icon, n }, monnaies d'abord
function Track:List()
    local list = {}
    if BR.db and BR.db.settings.showTracking == false then return list end
    if C_CurrencyInfo and C_CurrencyInfo.GetBackpackCurrencyInfo then
        for i = 1, 20 do
            local ok, c = pcall(C_CurrencyInfo.GetBackpackCurrencyInfo, i)
            if not ok or not c then break end
            list[#list + 1] = { currency = c.currencyTypesID, name = c.name, icon = c.iconFileID, n = c.quantity or 0 }
        end
    end
    for _, id in ipairs(Tracked()) do list[#list + 1] = { item = id, icon = Icon(id), n = Count(id) } end
    return list
end

function Track:IsTracked(itemID)
    for i, id in ipairs(Tracked()) do if id == itemID then return i end end
end

-- clic molette : suivre ou ne plus suivre
function Track:Toggle(itemID)
    if not (itemID and BR.char) then return end
    local t = Tracked()
    local at = self:IsTracked(itemID)
    if at then table.remove(t, at) else t[#t + 1] = itemID end
    self:Relayout()
end

function Track:Relayout()
    local w = BR.UI.windows.inventory
    if w and w:IsShown() then w.lastClick = nil; BR.Layout:Run(w, nil, true) end
end

local function Cell(strip, i)
    local c = strip.cells[i]
    if c then return c end
    c = CreateFrame("Button", nil, strip)
    c:SetSize(CELL_W - 4, CELL_H)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(ICON, ICON)
    c.icon:SetPoint("LEFT", 0, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.text = Kit.Text(c, 11)
    c.text:SetPoint("LEFT", c.icon, "RIGHT", 4, 0)
    c:SetScript("OnMouseUp", function(self, btn)
        if btn == "MiddleButton" and self.entry and self.entry.item then
            GameTooltip:Hide()
            Track:Toggle(self.entry.item)
        end
    end)
    c:SetScript("OnEnter", function(self)
        local e = self.entry
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if e.item then
            if GameTooltip.SetItemByID then GameTooltip:SetItemByID(e.item) end
            GameTooltip:AddLine(L["Clic molette : ne plus suivre."], 0.7, 0.7, 0.7)
        elseif e.currency and GameTooltip.SetCurrencyByID then
            GameTooltip:SetCurrencyByID(e.currency)
        else
            GameTooltip:SetText(e.name or "", 1, 0.82, 0)
        end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    strip.cells[i] = c
    return c
end

-- pose la bande (fenêtre des sacs seulement) et renvoie la hauteur qu'elle prend
function Track:Place(win, width)
    if win.which ~= "inventory" then return 0 end
    local list = self:List()
    local strip = win.track
    if #list == 0 then
        if strip then strip:Hide() end
        return 0
    end
    if not strip then
        strip = CreateFrame("Frame", nil, win.frame)
        strip.cells = {}
        strip.rule = Kit.Rule(strip)
        strip.rule:SetPoint("TOPLEFT", 0, 0)
        strip.rule:SetPoint("TOPRIGHT", 0, 0)
        win.track = strip
    end
    local cols = math.max(1, math.floor(width / CELL_W))
    local h = math.ceil(#list / cols) * CELL_H + 6
    strip:ClearAllPoints()
    strip:SetPoint("BOTTOMLEFT", win.frame, "BOTTOMLEFT", win.SIDE, win.FOOT + 4)
    strip:SetSize(width, h - 2)
    for i in ipairs(list) do
        local c = Cell(strip, i)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", ((i - 1) % cols) * CELL_W, -4 - math.floor((i - 1) / cols) * CELL_H)
    end
    strip:Show()
    self:Fill(win, list)
    return h
end

-- nombres seulement : aucune remise en page
function Track:Fill(win, list)
    local strip = win.track
    for i, e in ipairs(list) do
        local c = strip.cells[i]
        c.entry = e
        c.icon:SetTexture(e.icon or 134400)
        c.text:SetText(Short(e.n))
        local none = e.n == 0
        c.icon:SetDesaturated(none)
        c.text:SetTextColor(1, none and 0.3 or 1, none and 0.25 or 1)
        c:Show()
    end
    for i = #list + 1, #strip.cells do strip.cells[i]:Hide() end
    strip.shown = #list
end

-- appelé à chaque mise à jour du pied de fenêtre
function Track:Update(win)
    if win.which ~= "inventory" then return end
    local list = self:List()
    local shown = win.track and win.track:IsShown() and win.track.shown or 0
    if #list ~= shown then
        if not win.trackBusy then                 -- une monnaie suivie en plus ou en moins : la hauteur change
            win.trackBusy = true
            BR:After(0, function() win.trackBusy = nil; Track:Relayout() end)
        end
    elseif shown > 0 then
        self:Fill(win, list)
    end
end

if BR.On then
    local function Refresh()
        local w = BR.UI and BR.UI.windows.inventory
        if w and w:IsShown() then Track:Update(w) end
    end
    BR:On("CURRENCY", Refresh)
    BR:On("LOGIN", function()
        -- « Afficher dans le sac » coché ou décoché dans la fenêtre des monnaies
        if hooksecurefunc and C_CurrencyInfo and C_CurrencyInfo.SetCurrencyBackpack then
            hooksecurefunc(C_CurrencyInfo, "SetCurrencyBackpack", function() BR:After(0.1, Refresh) end)
        end
    end)
end
