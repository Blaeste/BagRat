-- Bag Rat : fenêtres sacs et banque, API publique BR.UI (codeur 2).
-- Look « jeu de base » (ns.Kit : pierre, cadre de métal), déplaçables, gardées dans l'écran, recherche partagée,
-- jauge de place libre avec un petit rat, argent, barre des sacs. Ancrées par le HAUT-GAUCHE : quand la fenêtre
-- grandit, rien ne bouge sous la souris.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L
local Kit = ns.Kit

local max, min, floor = math.max, math.min, math.floor

local UI = BR.UI or {}
BR.UI = UI
UI.stats = UI.stats or { max = 0, last = 0, count = 0, slow = 0 }
UI.windows = UI.windows or {}
UI.headerDefs = UI.headerDefs or {}
UI.searchText = UI.searchText or ""
UI.lockMode = UI.lockMode or false

local LOGO = "Interface\\AddOns\\BagRat\\Logo"              -- le petit rat de la jauge
local LOGO_ROUND = "Interface\\AddOns\\BagRat\\LogoRound"   -- portrait rond de la fenêtre
local TOP, FOOT, SIDE = 58, 34, 10          -- haut du contenu, hauteur du pied, marges
local MIN_W = 330
local BAR_ICON = 18

local NAMES = { inventory = "BagRatInventoryFrame", bank = "BagRatBankFrame", guild = "BagRatGuildFrame" }

local function Settings() return BR.db and BR.db.settings or {} end
local function Now() return GetTime and GetTime() or 0 end

---------------------------------------------------------------------------------------------------
-- Fenêtre (méthodes utilisées par Layout:Run)
---------------------------------------------------------------------------------------------------
local Win = {}
Win.__index = Win
Win.SIDE, Win.FOOT = SIDE, FOOT

function Win:Bags()
    if self.which == "bank" then return BR.BankBags and BR:BankBags() or {} end
    if self.which == "guild" then return BR:GuildBags() end
    return BR.InventoryBags and BR:InventoryBags() or { 0, 1, 2, 3, 4 }
end

function Win:Columns()
    local s = Settings()
    local c = s.columns or 10
    if self.which ~= "inventory" then c = s.bankColumns or (c + 4) end
    return max(4, min(30, c))
end

function Win:IsShown() return self.frame:IsShown() end
function Win:IsMouseOver() return self.frame:IsVisible() and self.frame:IsMouseOver() or false end

-- taille du contenu : la fenêtre s'adapte ; au-delà de la hauteur d'écran, défilement
function Win:SetContentSize(w, h, again)
    local f = self.frame
    local fs = max(0.05, f:GetEffectiveScale() or 1)
    local screenH = (UIParent:GetHeight() or 768) * (UIParent:GetEffectiveScale() or 1) / fs
    local foot = FOOT + (self.extra or 0)                  -- pied + bande de suivi
    local maxH = max(160, floor(screenH - TOP - foot - 120))
    local scrolling = h > maxH
    self.content:SetSize(max(w, 1), max(h, 1))
    -- la barre de recherche garde au moins 120 px à côté des boutons
    local width = max(MIN_W, 62 + 120 + 8 + (self.header:GetWidth() or 0) + SIDE, w + SIDE * 2 + (scrolling and 14 or 0))
    local extra = BR.Track and BR.Track:Place(self, width - SIDE * 2) or 0
    if extra ~= (self.extra or 0) and not again then     -- un seul recalcul : hauteur et défilement dépendent l'un de l'autre
        self.extra = extra
        return self:SetContentSize(w, h, true)
    end
    local view = min(max(h, 37), maxH)
    f:SetSize(width, TOP + view + foot + 6)
    self.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -SIDE - (scrolling and 14 or 0), foot + 4)
    self.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -SIDE, foot + 18)
    local range = max(0, h - view)
    self.bar:SetMinMaxValues(0, range)
    self.bar:SetShown(scrolling)
    if (self.bar:GetValue() or 0) > range then self.bar:SetValue(range) end
    self.scroll:SetVerticalScroll(min(self.bar:GetValue() or 0, range))
end

-- pied : jauge de place libre, argent, barre des sacs
function Win:UpdateFooter()
    local bags = self:Bags()
    local free, total = 0, 0
    if BR.Data and BR.Data.FreeSpace then free, total = BR.Data:FreeSpace(bags) end
    free, total = free or 0, total or 0
    local g = self.gauge
    g.bar:SetMinMaxValues(0, max(1, total))
    g.bar:SetValue(total - free)
    local ratio = total > 0 and free / total or 1
    if ratio < 0.1 then g.bar:SetStatusBarColor(0.85, 0.2, 0.15)
    elseif ratio < 0.25 then g.bar:SetStatusBarColor(0.95, 0.7, 0.1)
    else g.bar:SetStatusBarColor(0.35, 0.65, 0.25) end
    g.text:SetText(("%d / %d"):format(free, total))
    if self.money then
        local m = GetMoney and GetMoney() or 0
        if self.which == "guild" then m = BR.atGuild and GetGuildBankMoney and GetGuildBankMoney() or 0 end
        self.money:SetText(GetMoneyString and GetMoneyString(m, true) or GetCoinTextureString and GetCoinTextureString(m) or tostring(m))
    end
    self:UpdateBagBar(bags)
    if BR.Track then BR.Track:Update(self) end
end

-- barre des sacs : une icône par sac / onglet ; jamais de « ? » (repli 134400)
function Win:UpdateBagBar(bags)
    local bar = self.bagBar
    local s = Settings()
    local guild = self.which == "guild"                   -- guilde : tous les onglets, un clic pour en changer
    if guild then bags = BR.Guild:Tabs() end
    bar:SetShown(guild or s.showBagBar ~= false)
    local n = 0
    for _, bag in ipairs(bags) do
        local info
        if not guild then info = BR.Data and BR.Data:GetBag(bag) end
        n = n + 1
        local b = bar.buttons[n]
        if not b then
            b = CreateFrame("Button", nil, bar)
            b:SetSize(BAR_ICON, BAR_ICON)
            b:SetPoint("LEFT", bar, "LEFT", (n - 1) * (BAR_ICON + 2), 0)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetAllPoints()
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.edge = Kit.Border(b, guild and { 1, 1, 1 } or { 0, 0, 0 }, 1)
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
            hl:SetBlendMode("ADD")
            if guild then b:SetScript("OnClick", function(self) BR.Guild:Select(self.bag) end) end
            b:SetScript("OnEnter", function(self)
                if guild then return BR.Guild:TabTooltip(self, self.bag) end
                UI:HighlightBag(self.bag)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                local i = BR.Data and BR.Data:GetBag(self.bag)
                local name = i and (i.name or (i.link and C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(i.link)))
                GameTooltip:SetText(name or (self.bag == 0 and L["Sac à dos"] or L["Sac"]), 1, 0.82, 0)
                if i then
                    GameTooltip:AddLine((L["%d places libres sur %d"]):format(i.free or 0, i.size or 0), 1, 1, 1)
                    local fk = BR.Layout.FreeKind(i.kind)
                    if fk ~= "normal" then GameTooltip:AddLine(L[BR.Layout.FREE_LABEL[fk] or "Sac spécial"], 0.7, 0.7, 0.7) end
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function()
                UI:HighlightBag(nil)
                GameTooltip:Hide()
            end)
            bar.buttons[n] = b
        end
        b.bag = bag
        if guild then
            local _, icon, viewable = BR.Guild:TabInfo(bag)
            local on = bag == BR.Guild:Current()
            b.icon:SetTexture(icon or 134400)
            b.icon:SetDesaturated(not viewable)
            b.icon:SetAlpha(on and 1 or 0.6)
            b.edge:SetVertexColor(on and 1 or 0, on and 0.82 or 0, 0)
        else
            b.icon:SetTexture(info and info.icon or 134400)
            b.icon:SetDesaturated(not info or (info.size or 0) == 0)
        end
        b:Show()
    end
    for i = n + 1, #bar.buttons do bar.buttons[i]:Hide() end
    bar:SetWidth(max(1, n * (BAR_ICON + 2)))
end

-- remise en page reportée : surveille (seulement tant qu'elle est reportée) la souris et le curseur
function Win:WatchDeferred()
    local d = self.driver
    if d:GetScript("OnUpdate") then return end
    local acc = 0
    d:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.1 then return end
        acc = 0
        if not self:IsShown() then
            d:SetScript("OnUpdate", nil)
            return
        end
        if not BR.Layout.ShouldDefer(self:IsMouseOver(), BR.Layout.CursorBusy(), Now(), self.lastClick) then
            d:SetScript("OnUpdate", nil)
            if self.deferred then BR.Layout:Run(self, nil) end
        end
    end)
end

---------------------------------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------------------------------
local function SavePos(win)
    local f = win.frame
    local left, top = f:GetLeft(), f:GetTop()
    if not (left and top) then return end
    local s = Settings()
    s.pos = s.pos or {}
    local uiTop = UIParent:GetTop() or 0
    local fs, us = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
    -- toujours en HAUT-GAUCHE, en unités de la fenêtre
    s.pos[win.which] = { "TOPLEFT", left, top - uiTop * us / fs }
end

local function Place(win)
    local f = win.frame
    local s = Settings()
    local p = s.pos and s.pos[win.which]
    f:ClearAllPoints()
    if p and p[1] then
        f:SetPoint(p[1], UIParent, p[1], p[2] or 0, p[3] or 0)
    elseif win.which ~= "inventory" then
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
    else
        -- à droite, à la place des sacs du jeu ; toujours ancrée en haut-gauche (rien ne glisse quand elle grandit)
        local fs = max(0.05, f:GetEffectiveScale() or 1)
        local uw = (UIParent:GetWidth() or 1024) * (UIParent:GetEffectiveScale() or 1) / fs
        local uh = (UIParent:GetHeight() or 768) * (UIParent:GetEffectiveScale() or 1) / fs
        local w = win:Columns() * ((s.iconSize or 37) + 2) + SIDE * 2
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", max(0, uw - w - 70), -uh * 0.32)
    end
end

-- petit bouton icône de l'en-tête
local function HeaderButton(win, id, def)
    local b = CreateFrame("Button", nil, win.header)
    b:SetSize(22, 22)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.edge = Kit.Border(b, { 0.30, 0.24, 0.16 }, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnMouseDown", function() b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", 0, 0) end)
    b:SetScript("OnMouseUp", function() b.icon:SetPoint("TOPLEFT", 1, -1); b.icon:SetPoint("BOTTOMRIGHT", -1, 1) end)
    b:SetScript("OnClick", function(self, btn)
        if def.onClick then def.onClick(self, btn, win.which) end
        UI:RefreshHeader()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        local t = def.tooltip
        if type(t) == "function" then
            local r = t(GameTooltip, win.which)
            if type(r) == "string" then GameTooltip:SetText(r, 1, 1, 1, 1, true) end
        elseif t then
            GameTooltip:SetText(t, 1, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.id, b.def = id, def
    return b
end

local function SetIcon(tex, icon)
    if type(icon) == "string" and not icon:find("[\\/]") and tex.SetAtlas then
        if pcall(tex.SetAtlas, tex, icon) then return end
    end
    tex:SetTexture(icon or 134400)
end

-- (re)construit la rangée de boutons d'en-tête d'une fenêtre à partir du registre
function Win:RefreshHeader()
    local list = {}
    for id, def in pairs(UI.headerDefs) do
        local where = def.where or "both"
        if where == "both" or where == self.which then list[#list + 1] = { id = id, def = def } end
    end
    table.sort(list, function(a, b)
        local oa, ob = a.def.order or 50, b.def.order or 50
        if oa ~= ob then return oa < ob end
        return a.id < b.id
    end)
    self.hbuttons = self.hbuttons or {}
    local x = 0
    local used = {}
    -- de droite à gauche : le dernier (ordre le plus grand) colle au bord droit
    for i = #list, 1, -1 do
        local e = list[i]
        local b = self.hbuttons[e.id]
        if not b or b.def ~= e.def then
            if b then b:Hide() end
            b = HeaderButton(self, e.id, e.def)
            self.hbuttons[e.id] = b
        end
        used[e.id] = true
        local visible = true
        if e.def.shown then
            local ok, r = pcall(e.def.shown, self.which)
            visible = ok and r and true or false
        end
        b:SetShown(visible)
        if visible then
            local icon = e.def.icon
            if type(icon) == "function" then icon = icon(self.which) end
            SetIcon(b.icon, icon)
            if e.def.coords then b.icon:SetTexCoord(unpack(e.def.coords)) end
            local on = e.def.active and e.def.active(self.which)
            b.edge:SetVertexColor(on and 1 or 0.30, on and 0.82 or 0.24, on and 0 or 0.16)
            b:ClearAllPoints()
            b:SetPoint("RIGHT", self.header, "RIGHT", -x, 0)
            x = x + 24
        end
    end
    for id, b in pairs(self.hbuttons) do if not used[id] then b:Hide() end end
    self.header:SetWidth(max(1, x))
end

local function Build(which)
    local name = NAMES[which]
    local f = CreateFrame("Frame", name, UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:SetSize(MIN_W, 200)
    f:Hide()
    local win = setmetatable({ which = which, frame = f, headers = {}, placed = {}, sticky = {}, open = {}, needFull = true }, Win)
    f.brWin = win

    local title = which == "guild" and L["Banque de guilde"] or which == "bank" and L["Banque"] or L["Sacs"]
    local player = UnitName and UnitName("player")
    if player and which == "inventory" then title = (L["Sacs de %s"]):format(player) end
    if player and which == "bank" then title = (L["Banque de %s"]):format(player) end
    local art = Kit.Window(f, title, true)
    win.art = art

    local function Movable(r)
        r:EnableMouse(true)
        r:RegisterForDrag("LeftButton")
        r:SetScript("OnDragStart", function() f:StartMoving() end)
        r:SetScript("OnDragStop", function()
            f:StopMovingOrSizing()
            SavePos(win)
            local s = Settings()
            local p = s.pos and s.pos[which]
            if p then f:ClearAllPoints(); f:SetPoint(p[1], UIParent, p[1], p[2], p[3]) end
        end)
    end
    local band = CreateFrame("Frame", nil, f)
    band:SetPoint("TOPLEFT")
    band:SetPoint("TOPRIGHT", -26, 0)
    band:SetHeight(24)
    Movable(band)
    local logo = CreateFrame("Frame", nil, f)
    logo:SetSize(56, 56)
    logo:SetPoint("CENTER", f, "TOPLEFT", 25, -22)
    logo:SetFrameLevel(f:GetFrameLevel() + 5)
    Movable(logo)
    local face = logo:CreateTexture(nil, "ARTWORK")
    face:SetAllPoints()
    face:SetTexture(LOGO_ROUND)
    local close = Kit.Close(art, 24)
    close:SetPoint("TOPRIGHT", 1, 1)
    close:SetScript("OnClick", function() UI:Hide(which) end)

    -- en-tête : recherche + boutons
    local header = CreateFrame("Frame", nil, f)
    header:SetHeight(22)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -SIDE, -30)
    win.header = header
    local search = CreateFrame("EditBox", name .. "Search", f, "SearchBoxTemplate")
    search:SetHeight(20)
    search:SetPoint("TOPLEFT", f, "TOPLEFT", 62, -31)
    search:SetPoint("RIGHT", header, "LEFT", -8, 0)
    search:SetAutoFocus(false)
    if search.Instructions then                    -- toujours UNE ligne, même dans une petite fenêtre
        local t = search.Instructions
        t:SetText(L["Rechercher…"])
        if t.SetWordWrap then t:SetWordWrap(false) end
        if t.SetMaxLines then t:SetMaxLines(1) end
    end
    search:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Rechercher…"], 1, 0.82, 0)
        GameTooltip:AddLine(L["q:épique   ilvl>=60   t:armure   s:tête"], 1, 1, 1)
        GameTooltip:Show()
    end)
    search:HookScript("OnLeave", function() GameTooltip:Hide() end)
    search:HookScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        if t ~= UI.searchText then UI:SetSearch(t) end
    end)
    search:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
    win.search = search

    -- contenu défilant
    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", SIDE, -TOP)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -SIDE, FOOT + 4)
    local content = CreateFrame("Frame", name .. "Content", scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    local bar = Kit.ScrollBar(f)
    bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -SIDE, -TOP - 14)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -SIDE, FOOT + 18)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:SetValue(0)
    bar:SetScript("OnValueChanged", function(_, v) scroll:SetVerticalScroll(v or 0) end)
    bar:Hide()
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        if not bar:IsShown() then return end
        bar:SetValue((bar:GetValue() or 0) - delta * 40)
    end)
    if bar.SetActive then bar:SetActive(true) end
    win.scroll, win.content, win.bar = scroll, content, bar

    -- pied : barre des sacs (gauche), jauge avec rat, argent (droite)
    local foot = CreateFrame("Frame", nil, f)
    foot:SetPoint("BOTTOMLEFT", SIDE, 8)
    foot:SetPoint("BOTTOMRIGHT", -SIDE, 8)
    foot:SetHeight(FOOT - 8)
    local rule = Kit.Rule(f)
    rule:SetPoint("BOTTOMLEFT", foot, "TOPLEFT", 0, 2)
    rule:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", 0, 2)
    local bagBar = CreateFrame("Frame", nil, foot)
    bagBar:SetHeight(BAR_ICON)
    bagBar:SetPoint("LEFT", foot, "LEFT", 0, 0)
    bagBar.buttons = {}
    win.bagBar = bagBar

    local gauge = CreateFrame("Frame", nil, foot)
    gauge:SetSize(110, 18)
    if which ~= "bank" then                              -- sacs : ton argent ; guilde : celui du coffre
        local money = Kit.Text(foot, 12)
        money:SetPoint("RIGHT", foot, "RIGHT", 0, 0)
        money:SetJustifyH("RIGHT")
        win.money = money
        gauge:SetPoint("RIGHT", money, "LEFT", -12, 0)
    else
        gauge:SetPoint("RIGHT", foot, "RIGHT", 0, 0)
    end
    local rat = gauge:CreateTexture(nil, "ARTWORK")
    rat:SetSize(18, 18)
    rat:SetPoint("LEFT", 0, 0)
    rat:SetTexture(LOGO)
    local sb = CreateFrame("StatusBar", nil, gauge)
    sb:SetPoint("LEFT", rat, "RIGHT", 4, 0)
    sb:SetPoint("RIGHT", gauge, "RIGHT", 0, 0)
    sb:SetHeight(12)
    sb:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    local sbg = sb:CreateTexture(nil, "BACKGROUND")
    sbg:SetAllPoints()
    sbg:SetColorTexture(0, 0, 0, 0.55)
    Kit.Border(sb, { 0, 0, 0 }, 1)
    local gt = Kit.Text(sb, 10)
    gt:SetPoint("CENTER", 0, 0)
    gauge:EnableMouse(true)
    gauge:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local free, total, byKind = 0, 0, nil
        if BR.Data and BR.Data.FreeSpace then free, total, byKind = BR.Data:FreeSpace(win:Bags()) end
        GameTooltip:SetText(L["Place libre"], 1, 0.82, 0)
        GameTooltip:AddLine((L["%d places libres sur %d"]):format(free or 0, total or 0), 1, 1, 1)
        if byKind then
            for kind, v in pairs(byKind) do
                local label = BR.Layout.FREE_LABEL[BR.Layout.FreeKind(kind)]
                if BR.Layout.FreeKind(kind) ~= "normal" and label then
                    GameTooltip:AddDoubleLine(L[label], ("%d / %d"):format(v.free or v[1] or 0, v.total or v[2] or 0), 0.8, 0.8, 0.8, 1, 1, 1)
                end
            end
        end
        if (free or 0) == 0 and (total or 0) > 0 then GameTooltip:AddLine(L["Ton rat est à l'étroit."], 1, 0.5, 0.4) end
        GameTooltip:Show()
    end)
    gauge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.gauge = { frame = gauge, bar = sb, text = gt }

    -- pilote des remises en page reportées (OnUpdate posé seulement quand il y a lieu)
    win.driver = CreateFrame("Frame", nil, f)

    f:SetScript("OnShow", function()
        f:SetScale(Settings().scale or 1)
        Place(win)
        win:RefreshHeader()
        win.search:SetText(UI.searchText or "")
        win.fullFill = true
        BR.Layout:Run(win, nil, true)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_BACKPACK_OPEN then PlaySound(SOUNDKIT.IG_BACKPACK_OPEN) end
    end)
    f:SetScript("OnHide", function()
        wipe(win.sticky)
        wipe(win.open)                       -- les tiroirs se referment tout seuls
        if win.dropLayer then win.dropLayer:Hide() end
        win.deferred = false
        win.driver:SetScript("OnUpdate", nil)
        UI:HighlightBag(nil)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_BACKPACK_CLOSE then PlaySound(SOUNDKIT.IG_BACKPACK_CLOSE) end
        if which == "inventory" and C_NewItems and C_NewItems.ClearAll then C_NewItems.ClearAll() end
        if which == "guild" and not win.handOver then BR.Guild:Leave() end
        if which == "bank" and BR.atBank then
            if C_Bank and C_Bank.CloseBankFrame then C_Bank.CloseBankFrame()
            elseif CloseBankFrame then CloseBankFrame() end
        end
    end)
    -- quitter la fenêtre libère une remise en page reportée
    f:SetScript("OnLeave", function()
        if win.deferred and not f:IsMouseOver() and not BR.Layout.CursorBusy() then
            win.lastClick = nil
            BR.Layout:Run(win, nil)
        end
    end)

    if UISpecialFrames then tinsert(UISpecialFrames, name) end
    UI.windows[which] = win
    return win
end

function UI:Window(which)
    return self.windows[which] or Build(which)
end

---------------------------------------------------------------------------------------------------
-- API publique
---------------------------------------------------------------------------------------------------
function UI:Show(which) self:Window(which).frame:Show() end
function UI:Hide(which)
    local w = self.windows[which]
    if w then w.frame:Hide() end
end
function UI:IsShown(which)
    local w = self.windows[which]
    return w and w.frame:IsShown() or false
end
function UI:Toggle(which)
    if self:IsShown(which) then self:Hide(which) else self:Show(which) end
end

function UI:SetView(view)
    view = view == "single" and "single" or "categories"
    local s = Settings()
    s.view = view
    for _, w in pairs(self.windows) do
        w.fullFill = true
        BR.Layout:Run(w, nil, true)
    end
    self:RefreshHeader()
end

-- full = true : remise en page forcée ; sinon contenu seulement (et mise en page si la liste a changé)
function UI:Refresh(which, full)
    for k, w in pairs(self.windows) do
        if not which or which == k then
            if full then
                w.fullFill = true
                -- échelle et position (après /bagrat reset ou un réglage) : appliquées tout de suite, pas à la réouverture
                w.frame:SetScale(Settings().scale or 1)
                Place(w)
            end
            BR.Layout:Run(w, nil, full)
            w:RefreshHeader()
        end
    end
end

function UI:AddHeaderButton(id, def)
    assert(type(id) == "string" and type(def) == "table", "AddHeaderButton(id, def)")
    self.headerDefs[id] = def
    self:RefreshHeader()
end

function UI:RefreshHeader()
    for _, w in pairs(self.windows) do w:RefreshHeader() end
end

-- recherche partagée : taper dans une fenêtre filtre les deux (alpha seulement, aucune mise en page)
function UI:SetSearch(text)
    text = text or ""
    self.searchText = text
    self.filter = (text:match("%S") and BR.Search and BR.Search.Compile) and BR.Search:Compile(text) or nil
    for _, w in pairs(self.windows) do
        if (w.search:GetText() or "") ~= text then w.search:SetText(text) end
    end
    if BR.Fire then BR:Fire("SEARCH_CHANGED", text) end
    local IB = BR.ItemButtons
    if IB then IB:ForVisible(function(b) IB:UpdateSearch(b) end) end
end

function UI:HighlightBag(bag)
    self.hoverBag = bag
    local IB = BR.ItemButtons
    if IB then IB:ForVisible(function(b) IB:UpdateSearch(b) end) end
end

function UI:SetLockMode(on)
    self.lockMode = on and true or false
    if BR.ItemButtons then BR.ItemButtons:SetLockMode(self.lockMode) end
    self:RefreshHeader()
    if self.lockMode then BR.Print(L["Mode cadenas : clique sur un objet pour le verrouiller. Maj+clic : l'objet partout."]) end
end
function UI:GetLockMode() return self.lockMode end

-- trace d'un clic sur un objet (pas de remise en page pendant 0,4 s)
function UI:NoteClick()
    local t = Now()
    for _, w in pairs(self.windows) do
        if w:IsMouseOver() then w.lastClick = t end
    end
end

---------------------------------------------------------------------------------------------------
-- Boutons d'en-tête du codeur 2 : vue, cadenas, barre des sacs
---------------------------------------------------------------------------------------------------
UI.headerDefs.view = {
    order = 10, where = "both",
    icon = function() return Settings().view == "single" and "Interface\\Icons\\INV_Misc_Bag_08" or "Interface\\Icons\\INV_Misc_Note_01" end,
    tooltip = function()
        if Settings().view == "single" then
            return L["Vue : sac unique"] .. "\n|cffaaaaaa" .. L["Clic : ranger par catégories."] .. "|r"
        end
        return L["Vue : catégories"] .. "\n|cffaaaaaa" .. L["Clic : tout dans un seul grand sac."] .. "|r"
    end,
    onClick = function() UI:SetView(Settings().view == "single" and "categories" or "single") end,
}
UI.headerDefs.lock = {
    order = 20, where = "both",
    icon = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK",
    coords = BR.ItemButtons and BR.ItemButtons.LOCK_COORDS,
    active = function() return UI.lockMode end,
    tooltip = function()
        local n = BR.Locks and BR.Locks.Count and BR.Locks:Count()
        local t = L["Mode cadenas"] .. "\n|cffaaaaaa" .. L["Les objets verrouillés ne sont ni triés, ni vendus, ni déposés."] .. "|r"
        if n then t = t .. "\n" .. (L["Verrous : %d"]):format(n) end
        return t
    end,
    onClick = function() UI:SetLockMode(not UI.lockMode) end,
}
UI.headerDefs.bagbar = {
    order = 30, where = "both",
    shown = function(which) return which ~= "guild" end,   -- guilde : la barre sert à changer d'onglet
    icon = "Interface\\Icons\\INV_Misc_Bag_07",
    active = function() return Settings().showBagBar ~= false end,
    tooltip = function() return L["Afficher ou cacher la barre des sacs."] end,
    onClick = function()
        local s = Settings()
        s.showBagBar = s.showBagBar == false
        for _, w in pairs(UI.windows) do w:UpdateBagBar(w:Bags()) end
    end,
}

---------------------------------------------------------------------------------------------------
-- Messages du moteur
---------------------------------------------------------------------------------------------------
local function ForWindows(fn)
    for _, w in pairs(UI.windows) do fn(w) end
end

-- pré-création des boutons (hors combat) : un bouton existe avant que l'objet n'arrive
local function Precreate(w, bags)
    local IB = BR.ItemButtons
    if not IB or InCombatLockdown() then return end
    IB:Precreate(bags or w:Bags(), w.content, (Settings().iconSize or 37) / 37)
end

local function Init()
    Precreate(UI:Window("inventory"))
    UI:Window("bank")
end

if BR.On then
    BR:On("LOGIN", Init)
    BR:On("BAGS_CHANGED", function(_, dirty)
        ForWindows(function(w)
            local mine, list
            if dirty then
                for _, bag in ipairs(w:Bags()) do
                    if dirty[bag] then
                        mine = mine or {}
                        mine[bag] = true
                        list = list or {}
                        list[#list + 1] = bag
                    end
                end
                if not mine then
                    if w:IsShown() then w:UpdateFooter() end
                    return
                end
            end
            if w.which == "inventory" or (w.which == "bank" and BR.atBank) or (w.which == "guild" and BR.atGuild) then
                Precreate(w, list)
            end
            if not w:IsShown() then
                w.needFull = true
                return
            end
            BR.Layout:Run(w, mine)
        end)
    end)
    BR:On("BANK_OPENED", function()
        local w = UI:Window("bank")
        Precreate(w)
        w.needFull = true
        UI:RefreshHeader()
    end)
    BR:On("BANK_CLOSED", function()
        UI:Hide("bank")
        UI:RefreshHeader()
    end)
    BR:On("ITEM_LOCK", function(_, bag, slot)
        if BR.ItemButtons and bag and slot then BR.ItemButtons:UpdateOne(bag, slot) end
    end)
    BR:On("COOLDOWNS", function()
        local IB = BR.ItemButtons
        if IB then IB:ForVisible(function(b) IB:UpdateCooldown(b) end) end
    end)
    BR:On("NEW_ITEMS", function()
        local IB = BR.ItemButtons
        if IB then IB:ForVisible(function(b) IB:Update(b) end) end
    end)
    BR:On("LOCKS_CHANGED", function()
        local IB = BR.ItemButtons
        if IB then IB:ForVisible(function(b) IB:UpdateLock(b); IB:UpdateSearch(b) end) end
        ForWindows(function(w)
            BR.Layout:KeepPins(w)
            w.lastClick = Now()                                    -- pas de saut sous la souris au moment du clic
            if w:IsShown() then BR.Layout:Run(w) end
        end)
        UI:RefreshHeader()
    end)
    BR:On("MONEY", function()
        for _, w in pairs(UI.windows) do if w.money and w:IsShown() then w:UpdateFooter() end end
    end)
    BR:On("GUILD_CLOSED", function() UI:Hide("guild") end)
    local function Contextual()
        UI:RefreshHeader()
        local IB = BR.ItemButtons
        if IB then IB:ForVisible(function(b) IB:Update(b) end) end      -- icône « gris » du marchand
    end
    BR:On("MERCHANT_OPENED", Contextual)
    BR:On("MERCHANT_CLOSED", Contextual)
    BR:On("COMBAT", function(_, inCombat)
        if inCombat then return end
        ForWindows(function(w)
            if w.missing and w:IsShown() then
                w.fullFill = true
                BR.Layout:Run(w, nil, true)
            end
        end)
    end)
end
