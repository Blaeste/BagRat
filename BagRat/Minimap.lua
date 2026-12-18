-- Bag Rat : bouton de la minimap (nommé « ...MinimapButton » pour que MiniDock le range tout seul)
-- et entrée du compartiment d'addons (BagRat_OnCompartmentClick, déclaré dans le .toc).
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Minimap_ = {}
BR.Minimap = Minimap_

local LOGO = "Interface\\AddOns\\BagRat\\Logo"
local LOGO_ROUND = LOGO .. "Round"

local function Settings() return (BR.db and BR.db.settings) or {} end

local function OpenBags()
    if BR.UI and BR.UI.Toggle then BR.UI:Toggle("inventory") end
end
local function OpenOptions()
    if BR.Options then BR.Options:Toggle() end
end

local function Position(b)
    local angle = math.rad(Settings().minimapAngle or 200)
    local r = (Minimap:GetWidth() / 2) + 10
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

function Minimap_:Create()
    if self.button or not Minimap then return end
    local b = CreateFrame("Button", "BagRatMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(LOGO_ROUND)
    icon:SetSize(21, 21)
    icon:SetPoint("TOPLEFT", 6, -5)
    b.icon = icon                                -- MiniDock reprend cette icône dans sa liste
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then OpenOptions() else OpenBags() end
    end)
    b:SetScript("OnDragStart", function(s)
        s:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            Settings().minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            Position(s)
        end)
    end)
    b:SetScript("OnDragStop", function(s) s:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_LEFT")
        GameTooltip:AddLine("|T" .. LOGO .. ":16|t Bag Rat")
        GameTooltip:AddLine(L["Clic gauche : sacs"], 1, 1, 1)
        GameTooltip:AddLine(L["Clic droit : options"], 1, 1, 1)
        GameTooltip:AddLine(L["Glisser : déplacer le bouton"], 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.button = b
    self:Update()
end

function Minimap_:Update()
    local b = self.button
    if not b then return end
    if Settings().minimap ~= false then
        Position(b)
        b:Show()
    else
        b:Hide()
    end
end

-- compartiment d'addons du jeu : mêmes clics que le bouton
function BagRat_OnCompartmentClick(_, button)
    if button == "RightButton" then OpenOptions() else OpenBags() end
end

if BR.On then
    BR:On("LOGIN", function() Minimap_:Create() end)
end
