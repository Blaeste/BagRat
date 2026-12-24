-- Bag Rat : fenêtre d'options (habillage ns.Kit, comme AuraGrid) et commandes /bagrat, /br.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Options = {}
BR.Options = Options

local format = string.format
local LOGO_ROUND = "Interface\\AddOns\\BagRat\\LogoRound"

local function Settings() return (BR.db and BR.db.settings) or {} end
local function Say(msg) if BR.Print then BR.Print(msg) end end

---------------------------------------------------------------------------
-- Réglages : { titre, clé, { {valeur, libellé}, ... }, largeur d'un choix } (titres et libellés passés dans L[])
---------------------------------------------------------------------------
local W, H = 620, 564
local TOP = -34
local COL_W = (W - 9 * 2 - 8) / 2

local DISPLAY = {
    { "Vue", "view", { { "categories", "Catégories" }, { "single", "Sac unique" } }, 110 },
    { "Colonnes", "columns", { { 8, "8" }, { 10, "10" }, { 12, "12" }, { 14, "14" }, { 16, "16" } }, 43 },
    { "Taille des icônes", "iconSize", { { 30, "30" }, { 33, "33" }, { 37, "37" }, { 40, "40" }, { 44, "44" } }, 43 },
    { "Échelle", "scale", { { 0.8, "80 %" }, { 0.9, "90 %" }, { 1, "100 %" }, { 1.1, "110 %" }, { 1.25, "125 %" } }, 50 },
    { "Objets à vendre (HV, marchand, désench.)", "saleMode", { { "off", "Mélangés" }, { "color", "Couleurs" }, { "sections", "Sections" } }, 88 },
    { "Niveau d'objet sur l'équipement", "itemLevel", { { "off", "Masqué" }, { "left", "Gauche" }, { "center", "Centre" }, { "right", "Droite" } }, 66 },
}
local SORTING = {
    { "Mode de tri", "sortMode", { { "addon", "Bag Rat" }, { "server", "Serveur" } }, 110 },
}
-- cases : { libellé, clé, après /reload ? }
local DISPLAY_CHECKS = {
    { "Surligner les nouveaux objets", "showNew" },
    { "Griser les objets gris", "dimJunk" },
    { "Cacher les objets de quête dans un tiroir", "questDrawer" },
    { "Cacher les clés dans un tiroir", "keyDrawer" },
    { "Icônes : vendre, désenchanter, enchères", "saleIcons" },
    { "Objets de quête : à garder ou plus utiles", "questVerdict" },
    { "Suivi en bas du sac (monnaies, clic molette)", "showTracking" },
}
local SORT_CHECKS = {
    { "Sens inverse (places libres en premier)", "reverseSort" },
    { "Ranger aussi le sac de composants", "sortReagentBag" },
    { "Bruit de rat pendant le tri", "ratSound" },
    { "Le rat signale les gris (une fois par session)", "junkHello" },
}
local GENERAL_CHECKS = {
    { "Remplacer les sacs", "replaceBags", true },
    { "Remplacer la banque", "replaceBank", true },
    { "Bouton de la minimap", "minimap" },
    { "Demander avant une vente douteuse", "sellGuard" },
}
local LANG_ORDER = { "auto", "fr", "en" }
local LANG_LABEL = { auto = "Auto", fr = "Français", en = "English" }

local function NextIn(list, cur)
    for i, v in ipairs(list) do
        if v == cur then return list[i % #list + 1] end
    end
    return list[1]
end

-- applique un réglage modifié
local function Apply(key)
    local UI = BR.UI
    if key == "view" and UI and UI.SetView then
        UI:SetView(Settings().view)
    elseif key == "minimap" then
        if BR.Minimap then BR.Minimap:Update() end
    elseif UI and UI.Refresh then
        UI:Refresh("inventory", true)
        UI:Refresh("bank", true)
        UI:Refresh("guild", true)
    end
    if BR.Fire then BR:Fire("SETTINGS_CHANGED", key) end
end

local function Section(p, text, x)
    local Kit = ns.Kit
    local fs = Kit.Title(p, 12)
    fs:SetPoint("TOPLEFT", x or 12, -10)
    fs:SetText(text)
    local line = Kit.Rule(p)
    line:SetPoint("TOPLEFT", 12, -26)
    line:SetPoint("TOPRIGHT", -12, -26)
    return fs
end

function Options:Create()
    if self.frame then return self.frame end
    local Kit = ns.Kit
    local o = CreateFrame("Frame", "BagRatOptions", UIParent)
    o:SetSize(W, H)
    o:SetPoint("CENTER")
    o:SetFrameStrata("DIALOG")
    o:SetToplevel(true)
    o:SetMovable(true)
    o:EnableMouse(true)
    o:SetClampedToScreen(true)
    o:Hide()
    tinsert(UISpecialFrames, "BagRatOptions")
    o:SetScript("OnShow", function() Options:Refresh() end)
    self.frame = o

    local frame = Kit.Window(o, "Bag Rat", true)
    local function Movable(f)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function() o:StartMoving() end)
        f:SetScript("OnDragStop", function() o:StopMovingOrSizing() end)
    end
    local band = CreateFrame("Frame", nil, o)
    band:SetPoint("TOPLEFT")
    band:SetPoint("TOPRIGHT", -26, 0)
    band:SetHeight(24)
    Movable(band)
    local logo = CreateFrame("Frame", nil, o)
    logo:SetSize(56, 56)
    logo:SetPoint("CENTER", o, "TOPLEFT", 25, -22)
    logo:SetFrameLevel(o:GetFrameLevel() + 5)
    Movable(logo)
    local face = logo:CreateTexture(nil, "ARTWORK")
    face:SetAllPoints()
    face:SetTexture(LOGO_ROUND)
    local close = Kit.Close(frame, 24)
    close:SetPoint("TOPRIGHT", 1, 1)
    close:SetScript("OnClick", function() o:Hide() end)

    o.pills, o.checks = {}, {}

    local function Pills(p, list, y)
        for _, set in ipairs(list) do
            local label = Kit.Text(p, 11)
            label:SetPoint("TOPLEFT", 12, y)
            label:SetText(L[set[1]])
            for i, opt in ipairs(set[3]) do
                local pill = Kit.Link(p, L[opt[2]], 18)
                pill:SetWidth(set[4])
                pill:SetPoint("TOPLEFT", 12 + (i - 1) * (set[4] + 3), y - 14)
                pill:SetScript("OnClick", function()
                    Settings()[set[2]] = opt[1]
                    Apply(set[2])
                    Options:Refresh()
                end)
                pill.key, pill.value = set[2], opt[1]
                o.pills[#o.pills + 1] = pill
            end
            y = y - 39
        end
        return y
    end
    local function Checks(p, list, y)
        for _, c in ipairs(list) do
            local cb = Kit.Check(p, L[c[1]] .. (c[3] and ("  |cff8a8478" .. L["(après /reload)"] .. "|r") or ""))
            cb:SetPoint("TOPLEFT", 12, y)
            cb:SetScript("OnClick", function()
                local s = Settings()
                if c[2] == "junkHello" then
                    s.junkHello = (s.junkHello == false)       -- absent = vrai
                else
                    s[c[2]] = not s[c[2]]
                end
                if c[3] then o.msg:SetText(L["Enregistré : tape /reload pour l'appliquer."]) end
                Apply(c[2])
                Options:Refresh()
            end)
            cb.key = c[2]
            o.checks[#o.checks + 1] = cb
            y = y - 24
        end
        return y
    end

    -- colonne gauche : affichage
    local left = Kit.Panel(CreateFrame("Frame", nil, o))
    left:SetSize(COL_W, H + TOP - 50)
    left:SetPoint("TOPLEFT", 9, TOP)
    Section(left, L["Affichage"], 52)          -- à droite du logo rond, qui déborde sur ce coin
    local y = Pills(left, DISPLAY, -33)
    y = Checks(left, DISPLAY_CHECKS, y - 4)
    o.resetPlaces = Kit.Button(left, "", 220, 20)
    o.resetPlaces:SetPoint("TOPLEFT", 12, y - 4)
    o.resetPlaces:SetScript("OnClick", function()
        if BR.Drop then BR.Drop:Reset() end
        o.msg:SetText(L["Tout est revenu dans sa catégorie automatique."])
        Options:Refresh()
    end)

    -- colonne droite : tri, puis général
    local right = Kit.Panel(CreateFrame("Frame", nil, o))
    right:SetSize(COL_W, H + TOP - 50)
    right:SetPoint("TOPLEFT", 9 + COL_W + 8, TOP)
    Section(right, L["Tri"])
    y = Pills(right, SORTING, -33)
    local help = Kit.Text(right, 10, Kit.C.mut[1], Kit.C.mut[2], Kit.C.mut[3])
    help:SetPoint("TOPLEFT", 12, y + 2)
    help:SetWidth(COL_W - 24)
    help:SetJustifyH("LEFT")
    help:SetWordWrap(true)                     -- Kit.Text coupe à une ligne ; la place est prévue pour deux
    help:SetText(L["Bag Rat : rapide, respecte les cadenas. Serveur : le tri du jeu, seulement sans cadenas."])
    y = Checks(right, SORT_CHECKS, y - 26)
    o.unlockAll = Kit.Button(right, "", 200, 20)
    o.unlockAll:SetPoint("TOPLEFT", 12, y - 4)
    o.unlockAll:SetScript("OnClick", function()
        if BR.Locks then BR.Locks:Clear() end
        o.msg:SetText(L["Tous les verrous sont retirés."])
        Options:Refresh()
    end)
    y = y - 34
    local general = Kit.Title(right, 12)
    general:SetPoint("TOPLEFT", 12, y)
    general:SetText(L["Général"])
    local line = Kit.Rule(right)
    line:SetPoint("TOPLEFT", 12, y - 16)
    line:SetPoint("TOPRIGHT", -12, y - 16)
    Checks(right, GENERAL_CHECKS, y - 23)

    -- bas : message et langue
    o.msg = Kit.Text(o, 11, Kit.C.mut[1], Kit.C.mut[2], Kit.C.mut[3])
    o.msg:SetPoint("BOTTOMLEFT", 15, 16)
    o.msg:SetWidth(W - 160)
    o.msg:SetJustifyH("LEFT")
    o.lang = Kit.Button(o, "", 130, 20)
    o.lang:SetPoint("BOTTOMRIGHT", -11, 12)
    o.lang:SetScript("OnClick", function()
        local s = Settings()
        s.lang = NextIn(LANG_ORDER, s.lang or "auto")
        o.msg:SetText(L["Langue enregistrée : tape /reload pour l'appliquer."])
        Options:Refresh()
    end)
    return o
end

function Options:Refresh()
    local o = self.frame
    if not o then return end
    local Kit = ns.Kit
    local s = Settings()
    for _, pill in ipairs(o.pills) do Kit.SetActive(pill, s[pill.key] == pill.value) end
    for _, cb in ipairs(o.checks) do
        local v = s[cb.key]
        if cb.key == "junkHello" then v = (v ~= false) end
        cb:SetChecked(v and true or false)
    end
    local n = BR.Locks and BR.Locks:Count() or 0
    o.unlockAll:SetLabel(format(L["Retirer tous les verrous (%d)"], n))
    if o.unlockAll.SetEnabled then o.unlockAll:SetEnabled(n > 0) end
    local placed = BR.Drop and BR.Drop:Count() or 0
    o.resetPlaces:SetLabel(format(L["Oublier mes rangements (%d)"], placed))
    if o.resetPlaces.SetEnabled then o.resetPlaces:SetEnabled(placed > 0) end
    o.lang:SetLabel(format(L["Langue : %s"], L[LANG_LABEL[s.lang] or LANG_LABEL.auto]))
end

function Options:Toggle()
    local o = self:Create()
    o:SetShown(not o:IsShown())
end

---------------------------------------------------------------------------
-- Commandes
---------------------------------------------------------------------------
local function ShowStats()
    local st = BR.UI and BR.UI.stats
    if not st or (st.slow or 0) == 0 then
        Say(L["Aucune mise en page lente mesurée (plus de 8 ms). Ton rat court vite."])
    else
        Say(L["Mises en page les plus lentes :"])
    end
    if st then
        Say(format(L["  max : %.1f ms, dernière : %.1f ms, %d mises en page, %d lentes"],
            st.max or 0, st.last or 0, st.count or 0, st.slow or 0))
    end
end

local function Reset(arg)
    local s = Settings()
    if arg == "locks" or arg == "verrous" then
        if BR.Locks then BR.Locks:Clear() end
        return Say(L["Tous les verrous sont retirés."])
    end
    s.pos = {}
    s.scale = 1
    if BR.UI and BR.UI.Refresh then
        BR.UI:Refresh("inventory", true)
        BR.UI:Refresh("bank", true)
        BR.UI:Refresh("guild", true)
    end
    Say(L["Positions et échelle remises à zéro. (Pour les verrous : /bagrat reset verrous)"])
end

local function Help()
    Say(L["commandes :"])
    Say("  /bagrat — " .. L["ouvre les sacs"])
    Say("  /bagrat options — " .. L["les réglages"])
    Say("  /bagrat sort [bank] — " .. L["trie les sacs (ou la banque)"])
    Say("  /bagrat stats — " .. L["temps de mise en page"])
    Say("  /bagrat reset [verrous] — " .. L["remet les fenêtres en place (ou retire les verrous)"])
end

function Options.Slash(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" then
        if BR.UI and BR.UI.Toggle then BR.UI:Toggle("inventory") end
    elseif cmd == "options" or cmd == "config" or cmd == "o" then
        Options:Toggle()
    elseif cmd == "sort" or cmd == "trier" or cmd == "tri" then
        if BR.Sort then BR.Sort:Run((arg == "bank" or arg == "banque") and "bank" or (arg == "guild" or arg == "guilde") and "guild" or "inventory") end
    elseif cmd == "stats" then
        ShowStats()
    elseif cmd == "reset" then
        Reset(arg)
    else
        Help()
    end
end

SLASH_BAGRAT1 = "/bagrat"
SLASH_BAGRAT2 = "/br"
if SlashCmdList then SlashCmdList.BAGRAT = Options.Slash end

if BR.On then
    BR:On("LOGIN", function()
        if BR.UI and BR.UI.AddHeaderButton then
            BR.UI:AddHeaderButton("options", {
                icon = "Interface\\Icons\\INV_Misc_Gear_01",
                order = 90,
                where = "both",
                tooltip = L["Options"],
                onClick = function() Options:Toggle() end,
            })
        end
    end)
    BR:On("LOCKS_CHANGED", function() if Options.frame and Options.frame:IsShown() then Options:Refresh() end end)
end
