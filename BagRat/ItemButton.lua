-- Bag Rat : boutons d'objets (codeur 2).
-- Gabarit du jeu ContainerFrameItemButtonTemplate : clics, glisser-déposer, infobulles, clic droit à la banque = code Blizzard.
-- On ne remplace JAMAIS son OnClick et on n'écrit aucun champ que ce code lit (le sac vient de GetParent():GetID()).
-- Un cadre parent par sac (SetID(bag)) ; réserve : un bouton n'est jamais détruit, il est créé une fois, hors combat.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local IB = { bags = {}, buttons = {}, lockMode = false }
BR.ItemButtons = IB

local EMPTY = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local LOCK_ICON = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"
-- le dessin n'occupe que 23/32 de l'image, en haut à gauche : sans ce découpage, le cadenas paraît décentré
IB.LOCK_COORDS = { 0, 0.71875, 0, 0.71875 }
local BASE = 37                                   -- taille d'origine du gabarit

-- teinte des places vides des sacs spéciaux (repère discret)
local KIND_TINT = {
    quiver = { 1, 0.87, 0.68 }, ammo = { 1, 0.87, 0.68 }, soul = { 0.82, 0.6, 1 }, herb = { 0.6, 1, 0.6 },
    enchant = { 0.64, 0.83, 1 }, engineering = { 1, 0.8, 0.5 }, mining = { 0.85, 0.85, 0.85 }, leather = { 1, 0.75, 0.55 },
    gem = { 0.6, 0.95, 1 }, keyring = { 1, 0.95, 0.5 }, reagent = { 0.55, 0.9, 0.75 }, special = { 0.9, 0.9, 0.7 },
}

-- niveau d'objet : coin choisi dans les options ; chemise et tabard n'ont pas de niveau utile
local LEVEL_AT = { right = { "BOTTOMRIGHT", -3 }, center = { "BOTTOM", 0 }, left = { "BOTTOMLEFT", 3 } }
local NO_LEVEL = { INVTYPE_BODY = true, INVTYPE_TABARD = true }

local function Settings() return BR.db and BR.db.settings or {} end

local function Tag(bag) return bag < 0 and ("m" .. -bag) or tostring(bag) end

-- cadre parent d'un sac : porte l'ID du sac (lu par le gabarit) et l'échelle des icônes
function IB:BagFrame(bag, content, scale)
    local f = self.bags[bag]
    if not f then
        if InCombatLockdown() then return nil end
        f = CreateFrame("Frame", "BagRatBag" .. Tag(bag), content)
        f:SetID(bag)
        f:SetSize(1, 1)
        f:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        self.bags[bag] = f
        self.buttons[bag] = {}
    elseif f:GetParent() ~= content and not InCombatLockdown() then
        f:SetParent(content)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    end
    if scale and f.brScale ~= scale then
        f:SetScale(scale)
        f.brScale = scale
    end
    return f
end

-- « attrape-clic » du mode cadenas : par-dessus le bouton, montré seulement dans ce mode
local function Catcher(b)
    local c = CreateFrame("Button", nil, b)
    c:SetAllPoints(b)
    c:SetFrameLevel(b:GetFrameLevel() + 6)
    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local hl = c:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")
    c:SetScript("OnClick", function()
        local bag, slot = b.brBag, b.brSlot
        if BR.Locks and BR.Locks.Toggle then
            local rec = BR.Data and BR.Data:GetItem(bag, slot)
            local byItem = IsShiftKeyDown() and rec ~= nil
            BR.Locks:Toggle(bag, slot, byItem)
        else
            BR.Print(L["Les verrous ne sont pas encore là : le rat garde la clé pour l'instant."])
        end
    end)
    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local rec = BR.Data and BR.Data:GetItem(b.brBag, b.brSlot)
        if rec then
            BR:ShowSlotTooltip(b.brBag, b.brSlot)
        else
            GameTooltip:SetText(L["Emplacement vide"], 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Mode cadenas"], 1, 0.82, 0)
        GameTooltip:AddLine(L["Clic : verrouiller ou libérer cet emplacement."], 1, 1, 1, true)
        if rec then GameTooltip:AddLine(L["Maj+clic : verrouiller cet objet partout."], 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c:Hide()
    return c
end

local function Create(bag, slot, parent)
    local name = "BagRat" .. "Bag" .. Tag(bag) .. "Item" .. slot
    local ok, b
    if BR:IsGuildBag(bag) then
        ok, b = true, BR.Guild:CreateButton(name, parent, bag, slot)
    else
        ok, b = pcall(CreateFrame, "ItemButton", name, parent, "ContainerFrameItemButtonTemplate")
    end
    if not ok or not b then
        b = CreateFrame("Button", name, parent, "ContainerFrameItemButtonTemplate")
    end
    b:SetID(slot)
    -- le gabarit se mettrait à jour tout seul sur ses propres événements : c'est nous qui pilotons (regroupé)
    b:SetScript("OnEvent", nil)
    b:SetScript("OnShow", nil)
    b.brBag, b.brSlot = bag, slot
    b.brCooldown = b.Cooldown or _G[name .. "Cooldown"]
    b.brQuest = b.IconQuestTexture or _G[name .. "IconQuestTexture"]
    if b.BattlepayItemTexture then b.BattlepayItemTexture:Hide() end
    if b.NewItemTexture then b.NewItemTexture:Hide() end
    if b.UpgradeIcon then b.UpgradeIcon:Hide() end
    -- cadenas
    local lock = b:CreateTexture(nil, "OVERLAY", nil, 3)
    lock:SetSize(16, 16)
    lock:SetPoint("TOPRIGHT", -1, -1)
    lock:SetTexture(LOCK_ICON)
    lock:SetTexCoord(unpack(IB.LOCK_COORDS))
    lock:Hide()
    b.brLock = lock
    -- pièce / désenchanter / marteau (Sale.lua)
    local sale = b:CreateTexture(nil, "OVERLAY", nil, 3)
    sale:SetSize(14, 14)
    sale:SetPoint("TOPLEFT", 2, -2)
    sale:Hide()
    b.brSale = sale
    -- zone colorée « à vendre » : un fond qui déborde dans l'espace entre les cases, et un voile léger sur l'icône
    local zone = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    zone:SetPoint("TOPLEFT", -1.5, 1.5)
    zone:SetPoint("BOTTOMRIGHT", 1.5, -1.5)
    zone:Hide()
    local veil = b:CreateTexture(nil, "OVERLAY", nil, 2)
    veil:SetAllPoints()
    veil:Hide()
    b.brZone, b.brVeil = zone, veil
    -- objet de quête : à garder / plus utile / on ne sait pas (Need.lua)
    local need = b:CreateTexture(nil, "OVERLAY", nil, 3)
    need:SetSize(14, 14)
    need:SetPoint("BOTTOMLEFT", 2, 2)
    need:Hide()
    b.brNeed = need
    -- « ×12 » des places libres
    local fc = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    fc:SetPoint("BOTTOMRIGHT", -3, 3)
    fc:Hide()
    b.brFreeText = fc
    -- niveau de l'équipement (même police que les nombres du jeu, avec contour)
    local lv = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    lv:Hide()
    b.brLevel = lv
    -- trace des clics (pas de remise en page sous la souris) : HookScript n'altère pas le gabarit
    b:HookScript("OnMouseDown", function() if BR.UI and BR.UI.NoteClick then BR.UI:NoteClick(b) end end)
    -- clic molette : suivre l'objet en bas du sac. Surtout pas RegisterForClicks : le gabarit traiterait la molette
    -- comme un clic droit et UTILISERAIT l'objet.
    b:HookScript("OnMouseUp", function(self, btn)
        if btn ~= "MiddleButton" or not BR.Track then return end
        local rec = BR.Data and BR.Data:GetItem(self.brBag, self.brSlot)
        if rec then BR.Track:Toggle(rec.itemID) end
    end)
    -- bouton « place libre » : petite infobulle (le gabarit n'affiche rien sur un vide)
    b:HookScript("OnEnter", function(self)
        if not self.brFree or (BR.Data and BR.Data:GetItem(self.brBag, self.brSlot)) then return end
        local label = BR.Layout and BR.Layout.FREE_LABEL[self.brFreeKind or "normal"] or "Place libre"
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L[label], 1, 0.82, 0)
        GameTooltip:AddLine((L["%d places libres"]):format(self.brFree), 1, 1, 1)
        GameTooltip:AddLine(L["Glisse un objet ici pour le ranger."], 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    if BR.Guard and not BR:IsGuildBag(bag) then BR.Guard:Watch(b) end    -- « tu es sûr ? » (Guard.lua)
    b.brCatch = Catcher(b)
    b:Hide()
    return b
end

-- bouton de (bag, slot) ; créé à la demande, jamais en combat (nil alors) ; content = contenu de la fenêtre
function IB:Get(bag, slot, content, scale)
    local list = self.buttons[bag]
    local b = list and list[slot]
    if b then
        if content and self.bags[bag]:GetParent() ~= content then self:BagFrame(bag, content, scale) end
        if scale then self:BagFrame(bag, content or self.bags[bag]:GetParent(), scale) end
        return b
    end
    if InCombatLockdown() or not content then return nil end
    local parent = self:BagFrame(bag, content, scale)
    if not parent then return nil end
    b = Create(bag, slot, parent)
    self.buttons[bag][slot] = b
    b.brCatch:SetShown(self.lockMode)
    return b
end

-- pré-création (LOGIN, ouverture de la banque) pour tous les emplacements connus
function IB:Precreate(bags, content, scale)
    if InCombatLockdown() then return false end
    for _, bag in ipairs(bags) do
        local info = BR.Data and BR.Data:GetBag(bag)
        local size = info and info.size or 0
        for slot = 1, size do self:Get(bag, slot, content, scale) end
    end
    return true
end

-- vue catégories : le bouton « place libre » montre « ×N » ; nil = bouton normal
function IB:SetFree(b, n, kind)
    b.brFree = n
    b.brFreeKind = kind
    if n then
        b.brFreeText:SetText(n > 1 and ("×" .. n) or "")
        b.brFreeText:Show()
    else
        b.brFreeText:Hide()
    end
end

local function SetQuality(b, rec)
    if SetItemButtonQuality then
        if rec then
            SetItemButtonQuality(b, rec.quality, rec.link or rec.itemID, false, rec.isBound)
        else
            SetItemButtonQuality(b, nil, nil)
        end
    elseif b.IconBorder then
        local q = rec and rec.quality
        if q and q > 1 and GetItemQualityColor then
            local r, g, bl = GetItemQualityColor(q)
            b.IconBorder:SetVertexColor(r, g, bl)
            b.IconBorder:Show()
        else
            b.IconBorder:Hide()
        end
    end
end

local function SetNew(b, on, quality)
    local t = b.NewItemTexture
    if not t then return end
    if on then
        local atlas = NEW_ITEM_ATLAS_BY_QUALITY and quality and NEW_ITEM_ATLAS_BY_QUALITY[quality] or "bags-glow-white"
        if t.SetAtlas then t:SetAtlas(atlas) end
        t:Show()
        if b.newitemglowAnim and not b.newitemglowAnim:IsPlaying() then b.newitemglowAnim:Play() end
        if b.flashAnim and not b.flashAnim:IsPlaying() then b.flashAnim:Play() end
    else
        t:Hide()
        if b.newitemglowAnim then b.newitemglowAnim:Stop() end
        if b.flashAnim then b.flashAnim:Stop() end
    end
end

function IB:UpdateCooldown(b, rec)
    local cd = b.brCooldown
    if not cd then return end
    rec = rec or (BR.Data and BR.Data:GetItem(b.brBag, b.brSlot))
    if rec and C_Container and C_Container.GetContainerItemCooldown and CooldownFrame_Set then
        local start, dur, enable = C_Container.GetContainerItemCooldown(b.brBag, b.brSlot)
        CooldownFrame_Set(cd, start or 0, dur or 0, enable or 0)
    else
        if CooldownFrame_Set then CooldownFrame_Set(cd, 0, 0, 0) end
        cd:Hide()
    end
end

-- fond coloré « à vendre » : jamais sur un objet estompé. L'icône y devient transparente, le fond ressortirait
-- plus que les résultats de la recherche.
local function ShowColor(b)
    local on = b.brColor ~= nil and not b.brDim
    b.brZone:SetShown(on)
    b.brVeil:SetShown(on)
end

local function SetDim(b, dim)
    b:SetAlpha(dim and 0.25 or 1)
    b.brDim = dim
    ShowColor(b)
end

function IB:UpdateLock(b, rec)
    rec = rec or (BR.Data and BR.Data:GetItem(b.brBag, b.brSlot))
    local locked = BR.Locks and BR.Locks.IsLocked and BR.Locks:IsLocked(b.brBag, b.brSlot, rec and rec.itemID) or false
    b.brLock:SetShown(locked and true or false)
    if rec then
        local grey = Settings().dimJunk ~= false and rec.isJunk and not (BR.Sale and BR.Sale:JunkLikeVendor(rec, locked))
        SetItemButtonDesaturated(b, (rec.locked or grey) and true or false)
    end
    local color = BR.Sale and BR.Sale:Mode() == "color" and BR.Sale.COLOR[BR.Sale:Verdict(rec, locked) or ""] or nil
    if color ~= b.brColor then
        b.brColor = color
        if color then
            b.brZone:SetColorTexture(color[1], color[2], color[3], 0.9)
            b.brVeil:SetColorTexture(color[1], color[2], color[3], 0.2)
        end
        ShowColor(b)
    end
    local mark = BR.Sale and BR.Sale:Mark(rec, locked)
    if mark ~= b.brMark then
        b.brMark = mark
        local icon = mark and BR.Sale.ICON[mark]
        if icon then
            local c = icon[2]
            b.brSale:SetTexture(icon[1])
            b.brSale:SetTexCoord(c and c[1] or 0, c and c[2] or 1, c and c[3] or 0, c and c[4] or 1)
        end
        b.brSale:SetShown(icon and true or false)
    end
end

-- niveau de l'équipement. rec.ilvl est déjà lu et gardé par Data ; tant que le jeu n'a pas envoyé l'objet, il vaut nil :
-- rien ne s'affiche, puis Data relit le sac à la réception et ce bouton est mis à jour.
function IB:UpdateLevel(b, rec)
    local at = LEVEL_AT[Settings().itemLevel or "right"]
    local n = at and rec and not rec.pending and rec.ilvl
    if n and not (n > 0 and (rec.count or 1) == 1 and BR.Categories:IsGear(rec) and not NO_LEVEL[rec.equipLoc]) then n = nil end
    if not n then
        if b.brLevelText then b.brLevelText = nil; b.brLevel:Hide() end
        return
    end
    local fs = b.brLevel
    if b.brLevelAt ~= at then
        b.brLevelAt = at
        fs:ClearAllPoints()
        fs:SetPoint(at[1], at[2], 3)
    end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[rec.quality or 1]
    fs:SetTextColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
    if b.brLevelText ~= n then
        b.brLevelText = n
        fs:SetText(n)
        fs:Show()
    end
end

function IB:UpdateNeed(b, rec)
    rec = rec or (BR.Data and BR.Data:GetItem(b.brBag, b.brSlot))
    local v = BR.Need and BR.Need:Verdict(rec) or nil
    if v == b.brVerdict then return end
    b.brVerdict = v
    if v then b.brNeed:SetTexture(BR.Need.ICON[v]) end
    b.brNeed:SetShown(v ~= nil)
end

-- filtre de recherche : alpha 0,25 pour ce qui ne correspond pas
function IB:UpdateSearch(b, rec)
    local UI = BR.UI
    if UI and UI.hoverBag ~= nil then                  -- survol d'un sac dans la barre : lui seul reste net
        SetDim(b, b.brBag ~= UI.hoverBag)
        return
    end
    local f = UI and UI.filter
    if not f then
        SetDim(b, false)
        return
    end
    rec = rec or (BR.Data and BR.Data:GetItem(b.brBag, b.brSlot))
    local ok = rec and f(rec)
    SetDim(b, not ok)
end

-- tout le contenu d'un bouton (icône, nombre, qualité, recharge, quête, nouveau, gris, cadenas, recherche)
function IB:Update(b)
    local bag, slot = b.brBag, b.brSlot
    local rec = BR.Data and BR.Data:GetItem(bag, slot)
    local s = Settings()
    if rec then
        SetItemButtonTexture(b, rec.icon or 134400)
        SetItemButtonCount(b, rec.count or 1)
        SetQuality(b, rec)
        if SetItemButtonTextureVertexColor then SetItemButtonTextureVertexColor(b, 1, 1, 1) end
        local q = b.brQuest
        if q then
            if rec.startsQuest and TEXTURE_ITEM_QUEST_BANG then
                q:SetTexture(TEXTURE_ITEM_QUEST_BANG)
                q:Show()
            elseif (rec.isQuest or rec.questID) and TEXTURE_ITEM_QUEST_BORDER then
                q:SetTexture(TEXTURE_ITEM_QUEST_BORDER)
                q:Show()
            else
                q:Hide()
            end
        end
        SetNew(b, s.showNew ~= false and rec.isNew, rec.quality)
        if b.JunkIcon then b.JunkIcon:Hide() end          -- remplacée par notre pièce (Sale.lua)
    else
        SetItemButtonTexture(b, EMPTY)
        SetItemButtonCount(b, 0)
        SetQuality(b, nil)
        SetItemButtonDesaturated(b, false)
        local info = BR.Data and BR.Data:GetBag(bag)
        local tint = info and KIND_TINT[info.kind]
        if SetItemButtonTextureVertexColor then
            SetItemButtonTextureVertexColor(b, tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1)
        end
        if b.brQuest then b.brQuest:Hide() end
        SetNew(b, false)
        if b.JunkIcon then b.JunkIcon:Hide() end
    end
    if b.BattlepayItemTexture then b.BattlepayItemTexture:Hide() end
    self:UpdateCooldown(b, rec)
    self:UpdateLock(b, rec)
    self:UpdateNeed(b, rec)
    self:UpdateLevel(b, rec)
    self:UpdateSearch(b, rec)
end

-- remplit les boutons posés : dirty = { [bag] = true } (nil = tous) ; extra = { [id] = true } à remplir aussi
function IB:UpdateBags(placed, dirty, extra)
    for id, b in pairs(placed) do
        if dirty == nil or dirty[b.brBag] or (extra and extra[id]) then self:Update(b) end
    end
end

-- un seul bouton (ITEM_LOCK) : aucune mise en page
function IB:UpdateOne(bag, slot)
    local list = self.buttons[bag]
    local b = list and list[slot]
    if b and b:IsVisible() then
        -- verrou « objet au curseur » : lu en direct (la donnée scannée peut avoir un lot de retard)
        local rec = BR.Data and BR.Data.GetItem and BR.Data:GetItem(bag, slot)
        local info = rec and BR:SlotInfo(bag, slot)
        if info then rec.locked = info.isLocked and true or false end
        self:Update(b)
    end
end

-- appelle fn(b) pour chaque bouton visible
function IB:ForVisible(fn)
    for _, list in pairs(self.buttons) do
        for _, b in pairs(list) do
            if b:IsVisible() then fn(b) end
        end
    end
end

function IB:SetLockMode(on)
    self.lockMode = on and true or false
    for _, list in pairs(self.buttons) do
        for _, b in pairs(list) do b.brCatch:SetShown(self.lockMode) end
    end
end

IB.BASE = BASE
