-- Bag Rat : remplacement des sacs et de la banque du jeu (codeur 2).
-- Aucune fonction globale écrasée : hooksecurefunc (on écoute après coup) + reparentage des cadres du jeu.
--  * Sacs : les cadres de sacs Blizzard vivent sous un cadre caché ; on suit leurs ordres d'ouverture/fermeture.
--  * Banque : BankFrame n'est JAMAIS caché (le cacher ferme la banque) ; il est reparenté vers un cadre minuscule,
--    ce qui garde aussi intact le clic droit « déposer / retirer » du gabarit (il lit l'onglet actif de BankFrame).
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local B = {}
BR.Blizzard = B

local function Settings() return BR.db and BR.db.settings or {} end

---------------------------------------------------------------------------------------------------
-- Ordres d'ouverture / fermeture regroupés
-- ToggleAllBags appelle lui-même ToggleBackpack, OpenBag… et chaque hook s'exécute APRÈS sa fonction :
-- les appels internes passent d'abord, l'appel extérieur en dernier. On garde donc la dernière intention
-- et on l'applique une seule fois, à l'image suivante. Pas de double bascule, pas de clignotement.
---------------------------------------------------------------------------------------------------
local intent, pending, shownAtStart

local function Flush()
    pending = false
    local want = intent
    intent, shownAtStart = nil, nil
    if want == nil or not BR.UI then return end
    if want then BR.UI:Show("inventory") else BR.UI:Hide("inventory") end
end

-- kind = "open" | "close" | "toggle"
function B.Want(kind)
    if not pending then
        pending = true
        shownAtStart = BR.UI and BR.UI:IsShown("inventory") or false
        if C_Timer and C_Timer.After then C_Timer.After(0, Flush) end
    end
    if kind == "open" then intent = true
    elseif kind == "close" then intent = false
    else intent = not shownAtStart end
    if not (C_Timer and C_Timer.After) then Flush() end
end

-- sac de la banque (anciens sacs) : ne concerne pas la fenêtre des sacs
local function IsBank(bag)
    if type(bag) ~= "number" then return false end
    if BR.IsBankBag then return BR:IsBankBag(bag) end
    return bag == -1 or bag > (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4)
end

local function HookBags()
    if B.bagsHooked then return end
    B.bagsHooked = true
    local function hook(name, fn) if _G[name] then hooksecurefunc(name, fn) end end
    hook("ToggleAllBags", function() B.Want("toggle") end)
    hook("OpenAllBags", function() B.Want("open") end)
    hook("CloseAllBags", function() B.Want("close") end)
    hook("ToggleBackpack", function() B.Want("toggle") end)
    hook("OpenBackpack", function() B.Want("open") end)
    hook("CloseBackpack", function() B.Want("close") end)
    hook("ToggleBag", function(bag) if not IsBank(bag) then B.Want("toggle") end end)
    hook("OpenBag", function(bag) if not IsBank(bag) then B.Want("open") end end)
    hook("CloseBag", function(bag) if not IsBank(bag) then B.Want("close") end end)
end

-- cadres de sacs du jeu : sous un cadre caché (ils restent « ouverts » pour le jeu, mais invisibles et sans souris)
local function HideBlizzardBags()
    if B.hidden then return end
    B.hidden = CreateFrame("Frame", nil, UIParent)
    B.hidden:Hide()
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local f = _G["ContainerFrame" .. i]
        if f then f:SetParent(B.hidden) end
    end
    if ContainerFrameCombinedBags then ContainerFrameCombinedBags:SetParent(B.hidden) end
end

---------------------------------------------------------------------------------------------------
-- Banque
---------------------------------------------------------------------------------------------------
local function Tiny()
    if not B.tiny then
        B.tiny = CreateFrame("Frame", nil, UIParent)
        B.tiny:SetSize(1, 1)
        B.tiny:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        B.tiny:SetScale(0.001)
        B.tiny:SetAlpha(0)
    end
    return B.tiny
end

local function TakeBank()
    if B.bankHooked or not BankFrame then return end
    B.bankHooked = true
    B.bankParent = BankFrame:GetParent() or UIParent
    Tiny()
    local function hide(self)
        if Settings().replaceBank ~= false and self:GetParent() ~= B.tiny then self:SetParent(B.tiny) end
    end
    BankFrame:HookScript("OnShow", hide)
    BankFrame:HookScript("OnHide", function(self)
        if self:GetParent() == B.tiny then self:SetParent(B.bankParent) end      -- tout est remis à la fermeture
    end)
    if BankFrame:IsShown() then hide(BankFrame) end                              -- /reload devant le banquier
end

local function OnBankOpened()
    if B.rival or Settings().replaceBank == false then return end
    TakeBank()
    if BankFrame and BankFrame:IsShown() and BankFrame:GetParent() ~= B.tiny then BankFrame:SetParent(B.tiny) end
    BR.UI:Show("bank")
    if Settings().replaceBags ~= false then BR.UI:Show("inventory") end
end

---------------------------------------------------------------------------------------------------
-- Banque de guilde : même méthode (jamais cachée, seulement reparentée). Son cadre n'existe qu'une fois chargé par le
-- jeu, parfois juste APRÈS l'événement d'ouverture : on repasse un peu plus tard.
---------------------------------------------------------------------------------------------------
local function GrabGuild()
    local f = _G.GuildBankFrame
    if not (f and BR.atGuild) then return end
    if not B.guildHooked then
        B.guildHooked = true
        B.guildParent = f:GetParent() or UIParent
        f:HookScript("OnShow", function() if BR.atGuild then GrabGuild() end end)
        f:HookScript("OnHide", function(self)
            if self:GetParent() == B.tiny then self:SetParent(B.guildParent) end
        end)
    end
    if B.gameGuild or B.rival or Settings().replaceBank == false then return end
    if f:IsShown() and f:GetParent() ~= B.tiny then f:SetParent(Tiny()) end
end

local function OnGuildOpened()
    if B.rival or Settings().replaceBank == false then return end
    B.gameGuild = false
    GrabGuild()
    for _, t in ipairs({ 0, 0.1, 0.5 }) do BR:After(t, GrabGuild) end
    BR.UI:Show("guild")
    if Settings().replaceBags ~= false then BR.UI:Show("inventory") end
end

-- rend la main à la fenêtre du jeu (argent, journal, onglets), sans quitter le coffre
function B.ShowGameGuild()
    local f = _G.GuildBankFrame
    if not (BR.atGuild and f and f:IsShown()) then return BR.Print(L["La fenêtre du jeu n'est pas disponible."]) end
    B.gameGuild = true
    local w = BR.UI:Window("guild")
    w.handOver = true
    BR.UI:Hide("guild")
    w.handOver = nil
    f:SetParent(B.guildParent or UIParent)
end

---------------------------------------------------------------------------------------------------
-- autres addons de sacs : deux remplaçants en même temps = deux fenêtres à chaque touche B et des cadres du jeu
-- que les deux se disputent. Si l'un d'eux est chargé, Bag Rat ne prend NI les sacs NI la banque (rien n'est
-- désactivé ni modifié chez l'autre) ; /bagrat ouvre quand même la fenêtre Bag Rat pour comparer.
B.RIVALS = { "Bagnon", "Baganator", "ArkInventory", "BetterBags", "AdiBags", "Combuctor", "Inventorian",
             "LiteBag", "OneBag3", "cargBags_Nivaya", "ElvUI" }

function B.FindRival()
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not loaded then return nil end
    for _, name in ipairs(B.RIVALS) do
        local ok, isLoaded = pcall(loaded, name)
        if ok and isLoaded then
            -- ElvUI ne remplace les sacs que si son module Sacs est actif : on ne le compte que dans ce cas
            if name ~= "ElvUI" or (ElvUI and ElvUI[1] and ElvUI[1].private and ElvUI[1].private.bags
                and ElvUI[1].private.bags.enable) then
                return name
            end
        end
    end
end

local function Init()
    local s = Settings()
    B.rival = B.FindRival()
    if B.rival then
        BR.Print(string.format(L["%s est actif : Bag Rat lui laisse les sacs et la banque. Pour utiliser Bag Rat, décoche %s dans la liste des addons. (/bagrat ouvre quand même Bag Rat.)"], B.rival, B.rival))
        return
    end
    if s.replaceBags ~= false then
        HideBlizzardBags()
        HookBags()
    end
    if s.replaceBank ~= false then TakeBank() end
    if BR.atBank then OnBankOpened() end
end

if BR.On then
    BR:On("LOGIN", Init)
    BR:On("BANK_OPENED", OnBankOpened)
    BR:On("GUILD_OPENED", OnGuildOpened)
    BR:On("LOGIN", function()
        if not (BR.UI and BR.UI.AddHeaderButton) then return end
        BR.UI:AddHeaderButton("gameGuild", {
            icon = "Interface\\Icons\\INV_Misc_Coin_02", order = 40, where = "guild",
            tooltip = L["Fenêtre du jeu"] .. "\n|cffaaaaaa" .. L["Argent, journal, achat d'onglets."] .. "|r",
            onClick = function() B.ShowGameGuild() end,
        })
    end)
end
