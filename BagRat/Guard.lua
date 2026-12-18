-- Bag Rat : « tu es sûr ? » avant de vendre, mettre à l'HV ou désenchanter un objet prévu pour autre chose.
-- Le clic du jeu n'est ni remplacé ni modifié : UN calque invisible se pose sur l'objet survolé, seulement s'il y a un
-- risque, et n'attrape que le bouton dangereux (les autres passent au travers).
--  * marchand : clic droit. Oui = l'objet est vendu.
--  * hôtel des ventes et désenchantement : oui = le calque s'efface pour cet objet, il suffit de recliquer.
-- Non couvert : glisser un objet sur la fenêtre du marchand (c'est elle qui reçoit le dépôt).
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Guard = {}
BR.Guard = Guard

local DISENCHANT = 13262
local ALLOW = 20                                           -- s pour recliquer après « oui »

local function On() return not BR.db or BR.db.settings.sellGuard ~= false end

-- geste en cours ("sell" | "ah" | "de") et bouton de souris qui le déclenche
function Guard:Action()
    local current = C_Spell and C_Spell.IsCurrentSpell or IsCurrentSpell
    if SpellIsTargeting and SpellIsTargeting() then
        if current and current(DISENCHANT) then return "de", "LeftButton" end
        return nil
    end
    if BR.atMerchant then return "sell", "RightButton" end
    if self.atAuction then return "ah", "RightButton" end
end

-- raison de prévenir : "lock", "ah", "de", "vendor" ou nil
function Guard:Risk(rec, locked, action)
    if not (rec and action) then return nil end
    if action == "sell" and rec.noValue then return nil end                -- invendable : le jeu refuse déjà
    if action == "ah" and rec.isBound then return nil end                  -- lié : impossible à l'HV
    if action == "de" and not ((rec.classID == 2 or rec.classID == 4) and (rec.quality or 0) >= 2) then return nil end
    if locked then return "lock" end
    local v = BR.Sale and BR.Sale:Verdict(rec, false)
    local own = action == "sell" and "vendor" or action
    if v and v ~= own then return v end
end

local WHY = {
    lock = "%s est verrouillé.",
    ah = "%s est à vendre à l'HV.",
    de = "%s est à désenchanter.",
    vendor = "%s est à vendre au marchand.",
}
local ASK = { sell = "Le vendre au marchand quand même ?", ah = "Le mettre à l'HV quand même ?", de = "Le désenchanter quand même ?" }

local function Key(bag, slot) return bag .. ":" .. slot end

-- risque du bouton survolé, en tenant compte d'un « oui » récent
function Guard:Check(b)
    if not On() or BR:IsGuildBag(b.brBag) then return nil end
    local action, mouse = self:Action()
    if not action then return nil end
    local rec = BR.Data:GetItem(b.brBag, b.brSlot)
    if not rec then return nil end
    local a = self.allow
    if a and a.action == action and a.key == Key(b.brBag, b.brSlot) and a.itemID == rec.itemID and GetTime() < a.till then return nil end
    local why = self:Risk(rec, BR.Locks and BR.Locks:IsLocked(b.brBag, b.brSlot, rec.itemID), action)
    return why, action, mouse, rec
end

-- réponse « oui » ; d = { bag, slot, itemID, action }. Tout est revérifié : le sac a pu changer entre-temps.
function Guard:Accept(d)
    local info = d and BR:SlotInfo(d.bag, d.slot)
    if not info or info.itemID ~= d.itemID then return BR.Print(L["L'objet n'est plus là : rien n'est fait."]) end
    if d.action == "sell" then
        if BR.atMerchant and not info.isLocked then C_Container.UseContainerItem(d.bag, d.slot) end
        return
    end
    self.allow = { action = d.action, key = Key(d.bag, d.slot), itemID = d.itemID, till = GetTime() + ALLOW }
    BR.Print(L["D'accord : reclique sur l'objet."])
    self:Refresh()
end

function Guard:Ask(b)
    local why, action, _, rec = self:Check(b)
    if not why then return end
    StaticPopupDialogs.BAGRAT_GUARD = StaticPopupDialogs.BAGRAT_GUARD or {
        text = "%s\n%s", button1 = YES or L["Oui"], button2 = NO or L["Non"],
        OnAccept = function(_, data) Guard:Accept(data) end,
        timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true,
    }
    StaticPopup_Show("BAGRAT_GUARD", L[WHY[why]]:format(rec.link or rec.name or "?"), L[ASK[action]],
        { bag = b.brBag, slot = b.brSlot, itemID = rec.itemID, action = action })
end

---------------------------------------------------------------------------
-- Calque
---------------------------------------------------------------------------
local shield

local function Shield()
    if shield then return shield end
    shield = CreateFrame("Button", nil, UIParent)
    shield.through = shield.SetPassThroughButtons and shield.SetPropagateMouseMotion and true or false
    if shield.through then shield:SetPropagateMouseMotion(true) end       -- l'infobulle du jeu reste en place
    shield:SetScript("OnClick", function(self, btn)
        if btn == self.mouse then return Guard:Ask(self.target) end
        BR:PickupSlot(self.target.brBag, self.target.brSlot)               -- repli : client sans clic « au travers »
    end)
    shield:SetScript("OnEnter", function(self)
        if self.through then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        BR:ShowSlotTooltip(self.target.brBag, self.target.brSlot)
        GameTooltip:Show()
    end)
    shield:SetScript("OnLeave", function(self)
        if not self.through then GameTooltip:Hide() end
        self:Hide()
    end)
    shield:Hide()
    return shield
end

function Guard:Hide() if shield then shield:Hide() end end

-- b = bouton survolé
function Guard:Update(b)
    self.hover = b
    local why, _, mouse = nil, nil, nil
    if b and not (BR.ItemButtons and BR.ItemButtons.lockMode) then why, _, mouse = self:Check(b) end
    if not why then return self:Hide() end
    local s = Shield()
    if s.mouse ~= mouse then
        if s.through then
            if InCombatLockdown() then return self:Hide() end              -- réglage interdit en combat
            if mouse == "RightButton" then s:SetPassThroughButtons("LeftButton", "MiddleButton")
            else s:SetPassThroughButtons("RightButton", "MiddleButton") end
            s:RegisterForClicks(mouse == "RightButton" and "RightButtonUp" or "LeftButtonUp")
        else
            s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        end
        s.mouse = mouse
    end
    s.target = b
    s:SetParent(b)
    s:ClearAllPoints()
    s:SetAllPoints(b)
    s:SetFrameLevel(b:GetFrameLevel() + 5)                                 -- sous le calque du mode cadenas
    s:Show()
end

-- le geste a changé sans que la souris bouge (sort lancé au clavier, marchand ouvert…)
function Guard:Refresh()
    local b = self.hover
    if b and b:IsVisible() and b:IsMouseOver() then self:Update(b) else self:Hide() end
end

function Guard:Watch(b)
    b:HookScript("OnEnter", function(self) Guard:Update(self) end)
end

local function Close()
    Guard.allow = nil
    if StaticPopup_Hide then StaticPopup_Hide("BAGRAT_GUARD") end
    Guard:Refresh()
end
for _, m in ipairs({ "MERCHANT_OPENED", "LOCKS_CHANGED", "BAGS_CHANGED" }) do
    BR:On(m, function() Guard:Refresh() end)
end
BR:On("MERCHANT_CLOSED", Close)

local ev = {
    AUCTION_HOUSE_SHOW = function() Guard.atAuction = true; Guard:Refresh() end,
    AUCTION_HOUSE_CLOSED = function() Guard.atAuction = false; Close() end,
    CURRENT_SPELL_CAST_CHANGED = function() Guard:Refresh() end,
}
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event) ev[event]() end)
for event in pairs(ev) do pcall(frame.RegisterEvent, frame, event) end
