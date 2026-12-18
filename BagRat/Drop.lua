-- Bag Rat : poser un objet où l'on veut dans la vue catégories.
-- Pendant qu'on tient un objet de la fenêtre, UN calque transparent la couvre et reçoit le dépôt : les boutons du jeu
-- ne sont ni modifiés ni remplacés. On change seulement la place affichée ; l'objet ne bouge pas dans les sacs.
-- Restent physiques : empiler sur le même objet, poser sur une place libre, passer d'une fenêtre à l'autre.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Drop = {}
BR.Drop = Drop

local function Settings() return BR.db and BR.db.settings or {} end

-- emplacement d'où vient l'objet au curseur (nil : rien, ou pas un objet des sacs)
function Drop:Source()
    if not (GetCursorInfo and GetCursorInfo() == "item") then return nil end
    if C_Cursor and C_Cursor.GetCursorItem then
        local loc = C_Cursor.GetCursorItem()
        if type(loc) == "table" then
            if loc.bagID and loc.slotIndex then return loc.bagID, loc.slotIndex end
            if loc.equipmentSlotIndex then return nil end
        end
    end
    local bag, slot = self.lastBag, self.lastSlot       -- dernier emplacement pris (ITEM_LOCK)
    local info = bag and C_Container.GetContainerItemInfo(bag, slot)
    if info and info.isLocked then return bag, slot end
end

-- dépose dans win l'objet (bag, slot) sur ce que désigne hit = { sec, i, atEnd } ; renvoie vrai si c'est traité
function Drop:Apply(win, bag, slot, hit)
    local rec = BR.Data:GetItem(bag, slot)
    if not (rec and hit and BR.char) then return false end
    local sec = hit.sec
    local tid = hit.i and sec.ids[hit.i]
    if tid then
        local tb, ts = BR.Layout.Split(tid)
        local target = BR.Data:GetItem(tb, ts)
        local same = target and target.itemID == rec.itemID and (tb ~= bag or ts ~= slot)
        if sec.key == "free" or (same and (target.maxStack or 1) > 1) then
            C_Container.PickupContainerItem(tb, ts)      -- dépôt normal du jeu
            return true
        end
        if tb == bag and ts == slot then ClearCursor(); return true end
    end
    ClearCursor()
    if sec.key == "free" then
        self:Menu(win, rec.itemID)
        return true
    end
    self:Put(win, rec.itemID, sec.key, hit)
    return true
end

function Drop:Put(win, itemID, key, hit)
    local locked = BR.Locks and BR.Locks:IDs()[itemID]
    BR.Layout.Move(BR.char, BR.char.pins[win.which], win.plan, itemID, key, hit, locked)
    for _, w in pairs(BR.UI.windows) do
        w.lastClick = nil
        BR.Layout:Run(w, nil, true)
    end
end

-- déposé sur l'en-tête « Place libre » : toutes les catégories, même celles qui sont vides
function Drop:Menu(win, itemID)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return self:Put(win, itemID, nil) end
    MenuUtil.CreateContextMenu(win.frame, function(_, root)
        root:CreateTitle(L["Ranger dans…"])
        for _, c in ipairs(BR.Categories.list) do
            if c.key ~= "new" then root:CreateButton(L[c.label], function() Drop:Put(win, itemID, c.key) end) end
        end
        root:CreateButton(L["Catégorie automatique"], function() Drop:Put(win, itemID, nil) end)
    end)
end

-- nombre d'objets rangés à la main, et remise à zéro
function Drop:Count()
    local n = 0
    for _ in pairs(BR.char and BR.char.place or {}) do n = n + 1 end
    return n
end
function Drop:Reset()
    local c = BR.char
    if not c then return end
    BR.wipe(c.place); BR.wipe(c.order); BR.wipe(c.pins.inventory); BR.wipe(c.pins.bank)
    BR.UI:Refresh(nil, true)
end

---------------------------------------------------------------------------
-- Calque
---------------------------------------------------------------------------
local function HitUnderMouse(win)
    local c = win.content
    local x, y = GetCursorPosition()
    local scale = c:GetEffectiveScale()
    local left, top = c:GetLeft(), c:GetTop()
    if not (x and left and top and scale and win.plan) then return nil end
    return BR.Layout.Hit(win.plan, x / scale - left, top - y / scale, (Settings().iconSize or 37) + BR.Layout.SPACING)
end

local function Overlay(win)
    local o = win.dropLayer
    if o then return o end
    o = CreateFrame("Button", nil, win.scroll)
    o:SetAllPoints(win.scroll)
    o:SetFrameLevel(win.scroll:GetFrameLevel() + 60)
    o:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local mark = o:CreateTexture(nil, "OVERLAY")
    mark:SetColorTexture(1, 0.82, 0, 0.35)
    mark:Hide()
    local function Release()
        local bag, slot = Drop:Source()
        if not bag then return end
        Drop:Apply(win, bag, slot, HitUnderMouse(win))
        Drop:Update()
    end
    o:SetScript("OnReceiveDrag", Release)
    o:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then ClearCursor(); return Drop:Update() end
        Release()
    end)
    o:SetScript("OnUpdate", function()
        if not Drop:Source() then return Drop:Update() end
        local hit = o:IsMouseOver() and HitUnderMouse(win)
        mark:SetShown(hit and true or false)
        if not hit then return end
        local sec = hit.sec
        mark:ClearAllPoints()
        if hit.i then
            local size = Settings().iconSize or 37
            mark:SetPoint("TOPLEFT", win.content, "TOPLEFT", sec.x[hit.i], -sec.yy[hit.i])
            mark:SetSize(size, size)
        else
            mark:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -sec.y)
            mark:SetSize(math.max(1, win.content:GetWidth()), BR.Layout.HEADER_H)
        end
    end)
    o:Hide()
    win.dropLayer = o
    return o
end

-- montre le calque dans la fenêtre d'où vient l'objet tenu, le cache ailleurs
function Drop:Update()
    local UI = BR.UI
    if not (UI and UI.windows) then return end
    local bag
    if Settings().view ~= "single" and not (BR.Sort and BR.Sort:IsRunning()) then bag = self:Source() end
    for _, w in pairs(UI.windows) do
        local mine = false
        if bag and w:IsShown() then
            for _, b in ipairs(w:Bags()) do if b == bag then mine = true end end
        end
        if mine then Overlay(w):Show() elseif w.dropLayer then w.dropLayer:Hide() end
    end
end

if BR.On then
    BR:On("ITEM_LOCK", function(_, bag, slot)
        if BR.Sort and BR.Sort:IsRunning() then return end
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info and info.isLocked then Drop.lastBag, Drop.lastSlot = bag, slot end
        Drop:Update()
    end)
    BR:On("CURSOR", function() Drop:Update() end)
end
