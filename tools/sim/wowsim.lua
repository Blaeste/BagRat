-- Bag Rat : simulateur d'API WoW (Forever, client moderne) pour les tests hors du jeu. Lua 5.1 (lupa/LuaJIT).
-- Usage dans un test :  local S = Sim();  S:Setup(); S:LoadAddon(); S:Login();  S:Loot(...); S:Advance(0.1) ...
-- Ce n'est PAS le jeu : les cadres sont des tables qui retiennent l'essentiel (points, taille, visibilité, scripts)
-- et comptent les appels coûteux (SetPoint) pour mesurer les remises en page.
local ROOT = ...
local S = { chat = {}, errors = {}, now = 1000, frames = {}, events = {}, timers = {}, stats = { setPoint = 0, created = 0 } }

----------------------------------------------------------------------------------------------------------------------
-- outils Lua de WoW
----------------------------------------------------------------------------------------------------------------------
local G = _G
local function noop() end

G.strsplit = function(sep, s, n)
    local out, i = {}, 1
    while true do
        if n and #out == n - 1 then out[#out + 1] = s:sub(i); break end
        local a, b = s:find(sep, i, true)
        if not a then out[#out + 1] = s:sub(i); break end
        out[#out + 1] = s:sub(i, a - 1); i = b + 1
    end
    return unpack(out)
end
G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
G.strlower, G.strupper, G.strfind, G.strsub, G.strlen = string.lower, string.upper, string.find, string.sub, string.len
G.strmatch, G.gsub, G.format, G.strrep, G.strbyte, G.strchar = string.match, string.gsub, string.format, string.rep, string.byte, string.char
G.tinsert, G.tremove, G.sort, G.tconcat = table.insert, table.remove, table.sort, table.concat
G.floor, G.ceil, G.abs, G.max, G.min, G.sqrt, G.random = math.floor, math.ceil, math.abs, math.max, math.min, math.sqrt, math.random
G.mod = math.fmod
G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
G.table.wipe = G.wipe
G.tContains = function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
G.CopyTable = function(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == "table" and G.CopyTable(v) or v end return c end
G.Mixin = function(o, ...) for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do o[k] = v end end return o end
G.CreateFromMixins = function(...) return G.Mixin({}, ...) end
G.GenerateClosure = function(f, ...) local a = { ... } return function(...) return f(unpack(a), ...) end end
G.debugstack = function() return "" end
G.geterrorhandler = function() return function(e) S.errors[#S.errors + 1] = tostring(e) end end
G.seterrorhandler = noop
G.securecallfunction = function(f, ...) return f(...) end
G.issecurevariable = function() return true end
G.print = function(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end S.chat[#S.chat + 1] = table.concat(t, " ") end
G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) S.chat[#S.chat + 1] = m end }
G.time = os.time
G.date = os.date
G.GetTime = function() return S.now end
G.debugprofilestop = function() return os.clock() * 1000 end
G.GetLocale = function() return S.locale or "frFR" end
G.WOW_PROJECT_ID = 18
G.WOW_PROJECT_MAINLINE = 1
G.WOW_PROJECT_CLASSIC = 2

----------------------------------------------------------------------------------------------------------------------
-- cadres simulés
----------------------------------------------------------------------------------------------------------------------
local Frame = {}
local FrameMT = { __index = function(t, k)
    local m = Frame[k]
    if m then return m end
    -- méthode inconnue : on l'accepte (no-op) seulement si elle ressemble à une méthode (Majuscule)
    -- (seulement les noms qui commencent par un verbe : un champ comme self.Header doit rester nil tant qu'il n'est pas posé)
    local VERBS = S.VERBS
    if type(k) == "string" and (k:match("^Set") or k:match("^Get") or k:match("^Is") or k:match("^Has") or k:match("^Enable")
        or k:match("^Disable") or k:match("^Register") or k:match("^Unregister") or k:match("^Clear") or k:match("^Lock")
        or k:match("^Unlock") or k:match("^Start") or k:match("^Stop") or k:match("^Play") or k:match("^Update")
        or k:match("^Adjust") or k:match("^Add") or k:match("^Raise") or k:match("^Lower") or k:match("^Reset")
        or k:match("^Highlight") or k:match("^Unhighlight") or k:match("^Insert") or k:match("^Scroll")
        or (VERBS and VERBS[k])) then
        S.unknown = S.unknown or {}
        S.unknown[k] = (S.unknown[k] or 0) + 1
        return noop
    end
end }

local function NewObject(kind, name, parent)
    local o = setmetatable({ _kind = kind, _name = name, _parent = parent, _shown = true, _points = {}, _w = 0, _h = 0,
        _scripts = {}, _events = {}, _alpha = 1, _scale = 1, _id = 0, _children = {}, _level = 1, _text = nil }, FrameMT)
    if name then G[name] = o end
    if parent and parent._children then parent._children[#parent._children + 1] = o end
    S.stats.created = S.stats.created + 1
    return o
end
S.NewObject = NewObject

function Frame:GetName() return self._name end
function Frame:GetObjectType() return self._kind end
function Frame:IsObjectType(k) return self._kind == k or k == "Frame" end
function Frame:SetParent(p) self._parent = p end
function Frame:GetParent() return self._parent end
function Frame:Show() self._shown = true; local f = self._scripts.OnShow; if f then f(self) end end
function Frame:Hide() local was = self._shown; self._shown = false; local f = self._scripts.OnHide; if was and f then f(self) end end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:IsShown() return self._shown end
function Frame:IsVisible()
    local o = self
    while o do
        if not o._shown then return false end
        o = o._parent
    end
    return true
end
function Frame:SetPoint(...) S.stats.setPoint = S.stats.setPoint + 1; self._points[#self._points + 1] = { ... } end
function Frame:ClearAllPoints() self._points = {} end
function Frame:SetAllPoints(r) self._points = { { "ALL", r } } end
function Frame:GetPoint(i) local p = self._points[i or 1]; if p then return unpack(p) end end
function Frame:GetNumPoints() return #self._points end
function Frame:SetSize(w, h) self._w, self._h = w, h end
function Frame:SetWidth(w) self._w = w end
function Frame:SetHeight(h) self._h = h end
function Frame:GetWidth() return self._w end
function Frame:GetHeight() return self._h end
function Frame:GetSize() return self._w, self._h end
function Frame:GetLeft() return 100 end
function Frame:GetRight() return 100 + self._w end
function Frame:GetTop() return 700 end
function Frame:GetBottom() return 700 - self._h end
function Frame:GetCenter() return 100 + self._w / 2, 700 - self._h / 2 end
function Frame:GetRect() return 100, 700 - self._h, self._w, self._h end
function Frame:SetScale(s) self._scale = s end
function Frame:GetScale() return self._scale end
function Frame:GetEffectiveScale() return self._scale end
function Frame:SetAlpha(a) self._alpha = a end
function Frame:GetAlpha() return self._alpha end
function Frame:SetID(i) self._id = i end
function Frame:GetID() return self._id end
function Frame:SetFrameLevel(l) self._level = l end
function Frame:GetFrameLevel() return self._level end
function Frame:GetFrameStrata() return self._strata or "MEDIUM" end
function Frame:SetFrameStrata(s) self._strata = s end
function Frame:SetScript(n, f) self._scripts[n] = f end
function Frame:GetScript(n) return self._scripts[n] end
function Frame:HasScript() return true end
function Frame:HookScript(n, f)
    local old = self._scripts[n]
    self._scripts[n] = old and function(...) old(...); f(...) end or f
end
function Frame:RegisterEvent(e) self._events[e] = true; S.events[e] = S.events[e] or {}; S.events[e][self] = true end
function Frame:RegisterUnitEvent(e) self:RegisterEvent(e) end
function Frame:UnregisterEvent(e) self._events[e] = nil; if S.events[e] then S.events[e][self] = nil end end
function Frame:UnregisterAllEvents() for e in pairs(self._events) do self:UnregisterEvent(e) end end
function Frame:IsEventRegistered(e) return self._events[e] or false end
function Frame:IsMouseOver() return S.mouseOver == self end
function Frame:IsMouseEnabled() return self._mouse end
function Frame:EnableMouse(v) self._mouse = v end
function Frame:IsProtected() return false end
function Frame:GetChildren() return unpack(self._children) end
function Frame:GetNumChildren() return #self._children end
function Frame:GetRegions() return end
function Frame:IsForbidden() return false end
function Frame:Click(btn) local f = self._scripts.OnClick; if f then f(self, btn or "LeftButton", true) end end
-- textes
function Frame:SetText(t) self._text = t end
function Frame:GetText() return self._text end
function Frame:SetFormattedText(f, ...) self._text = string.format(f, ...) end
function Frame:GetStringWidth() return #(tostring(self._text or "")) * 6 end
function Frame:GetUnboundedStringWidth() return self:GetStringWidth() end
function Frame:GetStringHeight() return 12 end
function Frame:GetFont() return "Fonts\\ARIALN.TTF", 12, "" end
function Frame:SetFont() return true end
function Frame:GetNumber() return tonumber(self._text) or 0 end
function Frame:HasFocus() return self._focus end
function Frame:SetFocus() self._focus = true end
function Frame:ClearFocus() self._focus = false end
-- textures
function Frame:SetTexture(t) self._texture = t; return true end
function Frame:GetTexture() return self._texture end
function Frame:SetAtlas(a) self._atlas = a; return true end
function Frame:GetAtlas() return self._atlas end
function Frame:SetColorTexture(...) self._color = { ... } end
function Frame:SetVertexColor(...) self._vcolor = { ... } end
function Frame:GetVertexColor() return unpack(self._vcolor or { 1, 1, 1, 1 }) end
function Frame:SetDesaturated(v) self._desat = v end
function Frame:IsDesaturated() return self._desat end
function Frame:SetTexCoord() end
-- fabriques d'enfants
function Frame:CreateTexture(name) return NewObject("Texture", name, self) end
function Frame:CreateFontString(name) return NewObject("FontString", name, self) end
function Frame:CreateMaskTexture(name) return NewObject("MaskTexture", name, self) end
function Frame:CreateLine(name) return NewObject("Line", name, self) end
function Frame:CreateAnimationGroup(name)
    local g = NewObject("AnimationGroup", name, self)
    g.CreateAnimation = function(gg) return NewObject("Animation", nil, gg) end
    g.Play = function(gg) gg._playing = true; local f = gg._scripts.OnFinished; if f then f(gg) end end
    g.Stop = function(gg) gg._playing = false end
    g.IsPlaying = function(gg) return gg._playing end
    return g
end
-- sliders, check
function Frame:SetChecked(v) self._checked = v end
function Frame:GetChecked() return self._checked end
function Frame:SetValue(v) self._value = v end
function Frame:GetValue() return self._value or 0 end
function Frame:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Frame:GetMinMaxValues() return self._min or 0, self._max or 1 end
function Frame:SetEnabled(v) self._enabled = v end
function Frame:Enable() self._enabled = true end
function Frame:Disable() self._enabled = false end
function Frame:IsEnabled() return self._enabled ~= false end
function Frame:GetCursorPosition() return 0 end
-- boutons
function Frame:GetNormalTexture() self._nt = self._nt or NewObject("Texture", nil, self); return self._nt end
function Frame:GetPushedTexture() self._pt = self._pt or NewObject("Texture", nil, self); return self._pt end
function Frame:GetHighlightTexture() self._ht = self._ht or NewObject("Texture", nil, self); return self._ht end
function Frame:GetDisabledTexture() self._dt = self._dt or NewObject("Texture", nil, self); return self._dt end
function Frame:GetCheckedTexture() self._ct = self._ct or NewObject("Texture", nil, self); return self._ct end
function Frame:GetFontString() self._fs = self._fs or NewObject("FontString", nil, self); return self._fs end

-- gabarits connus : on recrée les enfants que le code d'un addon touche le plus souvent
local Templates = {}
Templates.ContainerFrameItemButtonTemplate = function(b)
    for _, k in ipairs({ "icon", "IconBorder", "IconOverlay", "IconOverlay2", "NewItemTexture", "BattlepayItemTexture",
        "IconQuestTexture", "JunkIcon", "searchOverlay", "ItemContextOverlay", "UpgradeIcon", "flash", "ExtendedSlot",
        "ItemSlotBackground", "NormalTexture" }) do
        b[k] = NewObject("Texture", nil, b)
    end
    b.Count = NewObject("FontString", nil, b)
    b.Stock = NewObject("FontString", nil, b)
    b.Cooldown = NewObject("Cooldown", nil, b)
    b.newitemglowAnim = b:CreateAnimationGroup()
    b.flashAnim = b:CreateAnimationGroup()
    b.GetBagID = function(s) return s:GetParent():GetID() end
    b.SetBagID = function(s, id) s._bag = id end
    b.UpdateCooldown = noop
    b.UpdateNewItem = noop
    b.UpdateQuestItem = noop
    b.UpdateJunkItem = noop
    b.UpdateItemContextMatching = noop
    b.SetItemButtonQuality = noop
    b.SetMatchesSearch = function(s, v) s._matches = v end
    b._isTemplate = "ContainerFrameItemButtonTemplate"
end
Templates.ItemButtonTemplate = function(b)
    b.icon, b.IconBorder = NewObject("Texture", nil, b), NewObject("Texture", nil, b)
    b.Count = NewObject("FontString", nil, b)
end
Templates.BackdropTemplate = function(f) f.SetBackdrop = noop; f.SetBackdropColor = noop; f.SetBackdropBorderColor = noop end
Templates.UIPanelButtonTemplate = function(f) f.Text = NewObject("FontString", nil, f) end
Templates.SearchBoxTemplate = function(f) f.Instructions = NewObject("FontString", nil, f); f.clearButton = NewObject("Button", nil, f) end
Templates.InputBoxTemplate = noop
Templates.UICheckButtonTemplate = function(f) f.Text = NewObject("FontString", nil, f) end

G.CreateFrame = function(kind, name, parent, templates)
    local f = NewObject(kind, name, parent)
    if kind == "EditBox" or kind == "ScrollFrame" then f._shown = true end
    f._templates = templates
    if kind == "ItemButton" and not templates then Templates.ItemButtonTemplate(f) end
    if templates then
        for t in tostring(templates):gmatch("[^,%s]+") do
            if Templates[t] then Templates[t](f) else S.unknownTemplates = S.unknownTemplates or {}; S.unknownTemplates[t] = true end
        end
    end
    S.frames[#S.frames + 1] = f
    return f
end
G.CreateFont = function(name) local f = NewObject("Font", name); f.SetFontObject = noop; f.SetJustifyH = noop; return f end

-- objets du jeu de base
G.UIParent = NewObject("Frame", "UIParent")
G.UIParent._w, G.UIParent._h = 1920, 1080
G.UIParent.GetEffectiveScale = function() return 1 end
G.WorldFrame = NewObject("Frame", "WorldFrame")
G.Minimap = NewObject("Frame", "Minimap", G.UIParent); G.Minimap._w, G.Minimap._h = 140, 140
G.GameTooltip = NewObject("GameTooltip", "GameTooltip", G.UIParent)
G.GameTooltip.SetOwner = noop
G.GameTooltip.AddLine = function(t, l) t._lines = t._lines or {}; t._lines[#t._lines + 1] = l end
G.GameTooltip.SetText = function(t, l) t._lines = { l } end
G.GameTooltip.AddDoubleLine = noop
G.GameTooltip.SetBagItem = function(_, bag) assert(bag < 1000, "SetBagItem sur la guilde") end
G.GameTooltip.SetGuildBankItem = function(_, tab, slot) S.guildTip = { tab, slot } end
G.GameTooltip.SetHyperlink = noop
G.GameTooltip_Hide = function() G.GameTooltip:Hide() end
G.ContainerFrameCombinedBags = NewObject("Frame", "ContainerFrameCombinedBags", G.UIParent)
G.ContainerFrameContainer = NewObject("Frame", "ContainerFrameContainer", G.UIParent)
G.NUM_CONTAINER_FRAMES = 13
for i = 1, 13 do NewObject("Frame", "ContainerFrame" .. i, G.UIParent)._shown = false end
G.ContainerFrameCombinedBags._shown = false
G.BankFrame = NewObject("Frame", "BankFrame", G.UIParent); G.BankFrame._shown = false
G.MerchantFrame = NewObject("Frame", "MerchantFrame", G.UIParent); G.MerchantFrame._shown = false
G.AddonCompartmentFrame = { RegisterAddon = function(_, t) S.compartment = t end }
G.UISpecialFrames = {}
G.SlashCmdList = {}
G.StaticPopupDialogs = {}
G.StaticPopup_Show = function(which, ...) S.popups = S.popups or {}; S.popups[#S.popups + 1] = which; return NewObject("Frame") end
G.StaticPopup_Hide = noop
G.PlaySound = noop
G.SOUNDKIT = setmetatable({}, { __index = function() return 0 end })
G.UIErrorsFrame = { AddMessage = function(_, m) S.chat[#S.chat + 1] = "[UIError] " .. tostring(m) end }
G.GameFontNormal, G.GameFontHighlight, G.GameFontHighlightSmall, G.GameFontNormalSmall, G.GameFontDisable =
    NewObject("Font", "GameFontNormal"), NewObject("Font", "GameFontHighlight"), NewObject("Font", "GameFontHighlightSmall"),
    NewObject("Font", "GameFontNormalSmall"), NewObject("Font", "GameFontDisable")
G.NumberFontNormal = NewObject("Font", "NumberFontNormal")
G.SettingsPanel = NewObject("Frame", "SettingsPanel")
G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { ID = name, GetID = function() return name end } end,
    RegisterAddOnCategory = noop,
    OpenToCategory = noop,
}
G.InterfaceOptions_AddCategory = noop
G.MenuUtil = nil   -- absent : le code doit avoir un repli
G.RunNextFrame = function(f) G.C_Timer.After(0, f) end
G.IsShiftKeyDown = function() return S.shift end
G.IsControlKeyDown = function() return S.ctrl end
G.IsAltKeyDown = function() return S.alt end
G.IsModifiedClick = function() return false end
G.GetCursorPosition = function() return 500, 500 end
G.MouseIsOver = function(f) return S.mouseOver == f end
G.IsMouseButtonDown = function() return S.mouseDown end
G.GetMouseFocus = function() return S.mouseOver end
G.GetMouseFoci = function() return { S.mouseOver } end
G.hooksecurefunc = function(a, b, c)
    local tbl, name, fn = G, a, b
    if type(a) == "table" then tbl, name, fn = a, b, c end
    local old = tbl[name] or noop
    tbl[name] = function(...) local r = { old(...) }; fn(...); return unpack(r) end
    S.hooks = S.hooks or {}
    S.hooks[name] = true
end
G.ShowUIPanel = function(f) if f then f:Show() end end
G.HideUIPanel = function(f) if f then f:Hide() end end
-- fonctions Blizzard d'ouverture des sacs (l'addon les accroche)
for _, n in ipairs({ "ToggleAllBags", "OpenAllBags", "CloseAllBags", "ToggleBackpack", "OpenBackpack", "CloseBackpack",
    "ToggleBag", "OpenBag", "CloseBag", "ToggleBackpack_Combined", "UpdateContainerFrameAnchors", "ContainerFrame_UpdateAll" }) do
    G[n] = noop
end
G.SetItemButtonTexture = function(b, t) b._icon = t; if b.icon then b.icon:SetTexture(t) end end
G.SetItemButtonCount = function(b, c) b._count = c; if b.Count then b.Count:SetText(c and c > 1 and tostring(c) or "") end end
G.SetItemButtonQuality = function(b, q) b._quality = q end
G.SetItemButtonDesaturated = function(b, d) b._desat = d end
G.SetItemButtonNormalTextureVertexColor = noop
G.ClearItemButtonOverlay = noop
G.CooldownFrame_Set = noop
G.SetItemButtonNameFrameVertexColor = noop
G.ITEM_QUALITY_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, hex = "|cffffffff" } end })
G.BAG_ITEM_QUALITY_COLORS = G.ITEM_QUALITY_COLORS
G.MoneyFrame_Update = noop
G.SmallMoneyFrame_OnLoad = noop
G.GetCoinTextureString = function(c) return string.format("%dg %ds %dc", math.floor(c / 10000), math.floor(c / 100) % 100, c % 100) end
G.GetMoneyString = G.GetCoinTextureString
G.GetCoinText = G.GetCoinTextureString
G.BreakUpLargeNumbers = function(n) return tostring(n) end
G.ERR_NOT_IN_COMBAT = "You can't do that while in combat"
G.KEYRING = "Keyring"
G.BACKPACK_TOOLTIP = "Backpack"
G.BANK = "Bank"
G.SEARCH = "Search"
G.CLOSE = "Close"
G.OKAY, G.CANCEL, G.YES, G.NO, G.ACCEPT = "Okay", "Cancel", "Yes", "No", "Accept"
-- noms d'emplacements d'équipement (le code peut faire _G[equipLoc])
local SLOTN = { INVTYPE_HEAD = "Tête", INVTYPE_NECK = "Cou", INVTYPE_SHOULDER = "Épaule", INVTYPE_CHEST = "Torse",
    INVTYPE_ROBE = "Torse", INVTYPE_WAIST = "Taille", INVTYPE_LEGS = "Jambes", INVTYPE_FEET = "Pieds", INVTYPE_WRIST = "Poignets",
    INVTYPE_HAND = "Mains", INVTYPE_FINGER = "Doigt", INVTYPE_TRINKET = "Bijou", INVTYPE_CLOAK = "Dos", INVTYPE_WEAPON = "Une main",
    INVTYPE_2HWEAPON = "Deux mains", INVTYPE_SHIELD = "Main gauche", INVTYPE_RANGED = "À distance", INVTYPE_BAG = "Sac",
    INVTYPE_WEAPONMAINHAND = "Main droite", INVTYPE_HOLDABLE = "Tenu en main gauche", INVTYPE_AMMO = "Projectile" }
for k, v in pairs(SLOTN) do G[k] = v end

----------------------------------------------------------------------------------------------------------------------
-- constantes Forever (vérifiées sur le cache BagBrother : sacs 0..5, banque = onglets à partir du sac 6)
----------------------------------------------------------------------------------------------------------------------
G.BACKPACK_CONTAINER = 0
G.NUM_BAG_SLOTS = 4
G.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
G.NUM_BANKBAGSLOTS = nil
G.BANK_CONTAINER = -1
G.KEYRING_CONTAINER = nil
G.Constants = { InventoryConstants = { NumCharacterBankSlots = 6, NumAccountBankSlots = 5 } }
G.Enum = {
    BankType = { Character = 0, Guild = 1, Account = 2 },
    BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Bank = -1,
        CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8, CharacterBankTab_4 = 9,
        CharacterBankTab_5 = 10, CharacterBankTab_6 = 11 },
    ItemQuality = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Artifact = 6, Heirloom = 7 },
    ItemClass = { Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4, Reagent = 5, Projectile = 6,
        Tradegoods = 7, ItemEnhancement = 8, Recipe = 9, Quiver = 11, Questitem = 12, Key = 13, Miscellaneous = 15 },
    PlayerInteractionType = { Banker = 8, Merchant = 5, GuildBanker = 10 },
    BagSlotFlags = { DisableAutoSort = 1 },
}

----------------------------------------------------------------------------------------------------------------------
-- monde simulé : objets, sacs, banque, curseur, argent, combat
----------------------------------------------------------------------------------------------------------------------
-- base d'objets : [id] = { name, quality, ilvl, classID, subClassID, equipLoc, maxStack, sellPrice, family, type, subType, icon, reqLevel }
S.items = {
    [6948]  = { "Pierre de foyer", 1, 1, 15, 0, "", 1, 0, 0, "Divers", "Divers", 134414 },
    [2512]  = { "Flèche brute", 1, 5, 6, 2, "INVTYPE_AMMO", 200, 1, 1, "Projectile", "Flèche", 132382 },
    [2516]  = { "Balle légère", 1, 5, 6, 3, "INVTYPE_AMMO", 200, 1, 2, "Projectile", "Balle", 132384 },
    [6265]  = { "Fragment d'âme", 1, 1, 12, 0, "", 1, 0, 4, "Quête", "Quête", 134075 },
    [2589]  = { "Étoffe de lin", 1, 5, 7, 5, "", 20, 13, 0, "Artisanat", "Tissu", 132889 },
    [2447]  = { "Pacifique", 1, 5, 7, 9, "", 20, 10, 32, "Artisanat", "Herbe", 133939 },
    [765]   = { "Feuillargent", 1, 5, 7, 9, "", 20, 25, 32, "Artisanat", "Herbe", 134190 },
    [10940] = { "Poussière étrange", 1, 15, 7, 12, "", 20, 0, 64, "Artisanat", "Enchantement", 132858 },
    [2770]  = { "Minerai de cuivre", 1, 10, 7, 7, "", 20, 5, 1024, "Artisanat", "Métal et pierre", 134566 },
    [118]   = { "Potion de soins mineure", 1, 5, 0, 1, "", 5, 5, 0, "Consommable", "Potion", 134829 },
    [4540]  = { "Pain dur", 1, 5, 0, 5, "", 20, 1, 0, "Consommable", "Nourriture", 133964 },
    [2140]  = { "Dague de bandit", 2, 12, 2, 15, "INVTYPE_WEAPON", 1, 140, 0, "Arme", "Dague", 135650 },
    [6070]  = { "Heaume de garde", 3, 24, 4, 4, "INVTYPE_HEAD", 1, 600, 0, "Armure", "Plaques", 133071 },
    [19019] = { "Thunderfury", 5, 80, 2, 7, "INVTYPE_WEAPON", 1, 255000, 0, "Arme", "Épée", 135349 },
    [3300]  = { "Patte de lapin", 0, 1, 15, 0, "", 5, 4, 0, "Divers", "Camelote", 133854 },
    [4865]  = { "Griffe ébréchée", 0, 1, 15, 0, "", 5, 5, 0, "Divers", "Camelote", 133723 },
    [5371]  = { "Écaille cassée", 0, 1, 15, 0, "", 5, 6, 0, "Divers", "Camelote", 134303 },
    [745]   = { "Lettre scellée", 1, 1, 12, 0, "", 1, 0, 0, "Quête", "Quête", 133471 },
    [2901]  = { "Pioche de mineur", 1, 10, 7, 11, "", 1, 16, 0, "Artisanat", "Outil", 134708 },
    [4500]  = { "Sac de voyageur", 2, 35, 1, 0, "INVTYPE_BAG", 1, 2500, 0, "Conteneur", "Sac", 133639 },
    [2101]  = { "Carquois léger", 1, 10, 11, 2, "INVTYPE_BAG", 1, 1, 1, "Carquois", "Carquois", 134407 },
    [22243] = { "Sac de mine", 2, 30, 1, 0, "INVTYPE_BAG", 1, 1, 0, "Conteneur", "Sac de mineur", 133643 },
    [9999]  = { "Objet sans valeur grise", 0, 1, 15, 0, "", 1, 0, 0, "Divers", "Camelote", 133854 },
}
S.itemsUncached = {}  -- ids pour lesquels C_Item.GetItemInfo renvoie nil jusqu'à S:CacheItem(id)

function S:Link(id) local it = self.items[id]; return string.format("|cffffffff|Hitem:%d::::::::60:::::|h[%s]|h|r", id, it and it[1] or "?") end
local function IdFrom(x)
    if type(x) == "number" then return x end
    if type(x) == "string" then return tonumber(x:match("item:(%d+)") or x) end
end

-- sacs : [bag] = { size, family, link(id du sac), slots = { [slot] = {id, count, locked, new, bound} } }
S.bags = {}
S.bankTabs = {}       -- liste { ID, name, icon, depositFlags }
S.money = 12345
S.cursor = nil        -- { bag, slot } quand un objet est pris
S.combat = false
S.atBank, S.atMerchant = false, false

function S:SetBag(bag, size, family, bagItemID)
    self.bags[bag] = { size = size, family = family or 0, link = bagItemID, slots = {} }
end
function S:Put(bag, slot, id, count, extra)
    local b = assert(self.bags[bag], "sac inconnu " .. tostring(bag))
    local s = { id = id, count = count or 1 }
    if extra then for k, v in pairs(extra) do s[k] = v end end
    b.slots[slot] = s
end
function S:Get(bag, slot) local b = self.bags[bag]; return b and b.slots[slot] end
function S:FirstFree(bags, id)
    for _, bag in ipairs(bags) do
        local b = self.bags[bag]
        if b then
            local fam = id and (self.items[id] and self.items[id][9] or 0) or 0
            if b.family == 0 or (fam ~= 0 and bit.band(b.family, fam) ~= 0) then
                for s = 1, b.size do if not b.slots[s] then return bag, s end end
            end
        end
    end
end
function S:CountItems(bags)
    local n = 0
    for _, bag in ipairs(bags or { 0, 1, 2, 3, 4, 5 }) do
        local b = self.bags[bag]
        if b then for s = 1, b.size do if b.slots[s] then n = n + 1 end end end
    end
    return n
end
function S:Snapshot(bags)
    local out = {}
    for _, bag in ipairs(bags) do
        local b = self.bags[bag]
        if b then for s = 1, b.size do local x = b.slots[s]; out[#out + 1] = x and (x.id .. "x" .. x.count) or "-" end end
    end
    return table.concat(out, ",")
end
function S:CacheItem(id) self.itemsUncached[id] = nil; self:Fire("GET_ITEM_INFO_RECEIVED", id, true) end
-- objet que le serveur ne connaît pas : chaque demande échoue (success = false)
S.itemsUnknown = {}

-- configuration par défaut : sacs Forever réalistes (mage niveau 60 de l'utilisateur, en plus varié)
function S:Setup(opts)
    opts = opts or {}
    self.bags = {}
    self:SetBag(0, 16, 0)
    self:SetBag(1, 18, 0, 4500)
    self:SetBag(2, 14, 0, 4500)
    self:SetBag(3, 14, opts.quiver and 1 or 0, opts.quiver and 2101 or 4500)
    self:SetBag(4, 16, opts.mining and 1024 or 0, opts.mining and 22243 or 4500)
    self:SetBag(5, 14, 0, 4500)
    -- banque : un onglet acheté (sac 6, 48 places) comme sur le compte de l'utilisateur
    self:SetBag(6, 48, 0)
    self.bankTabs = { { ID = 6, name = "Onglet 1", icon = 134400, depositFlags = 0 } }
    if opts.bankTabs and opts.bankTabs > 1 then
        for i = 2, opts.bankTabs do
            self:SetBag(5 + i, 98, 0)
            self.bankTabs[i] = { ID = 5 + i, name = "Onglet " .. i, icon = 134400 + i, depositFlags = 0 }
        end
    end
    if not opts.empty then
        self:Put(0, 1, 6948, 1)
        self:Put(0, 2, 118, 3)
        self:Put(0, 3, 4540, 12)
        self:Put(0, 4, 3300, 2)
        self:Put(0, 5, 2589, 7)
        self:Put(0, 6, 2140, 1)
        self:Put(0, 7, 745, 1, { quest = true })
        self:Put(1, 1, 6070, 1)
        self:Put(1, 2, 2589, 20)
        self:Put(1, 3, 4865, 1)
        self:Put(1, 4, 2447, 5)
        self:Put(2, 1, 19019, 1, { bound = true })
        self:Put(2, 5, 2770, 9)
        self:Put(2, 6, 10940, 3)
        self:Put(6, 1, 2589, 20)
        self:Put(6, 2, 765, 4)
    end
end

-- simulateur de « loot » : l'objet arrive comme dans le jeu (BAG_UPDATE par sac, puis BAG_UPDATE_DELAYED)
function S:Loot(id, count, delayed)
    local maxStack = self.items[id] and self.items[id][7] or 1
    -- d'abord compléter une pile
    for _, bag in ipairs({ 0, 1, 2, 3, 4, 5 }) do
        local b = self.bags[bag]
        if b then
            for s = 1, b.size do
                local x = b.slots[s]
                if x and x.id == id and x.count < maxStack then
                    x.count = x.count + (count or 1)
                    self:Fire("BAG_UPDATE", bag)
                    if delayed ~= false then self:Fire("BAG_UPDATE_DELAYED") end
                    return bag, s
                end
            end
        end
    end
    local bag, slot = self:FirstFree({ 3, 4, 0, 1, 2, 5 }, id)   -- sacs spéciaux d'abord (comme le jeu)
    if not bag then return nil end
    self:Put(bag, slot, id, count or 1, { new = true })
    self:Fire("BAG_UPDATE", bag)
    self:Fire("BAG_NEW_ITEMS_UPDATED")
    if delayed ~= false then self:Fire("BAG_UPDATE_DELAYED") end
    return bag, slot
end

----------------------------------------------------------------------------------------------------------------------
-- API WoW simulées
----------------------------------------------------------------------------------------------------------------------
local band = bit.band
G.bit = bit
G.InCombatLockdown = function() return S.combat end
G.UnitAffectingCombat = function() return S.combat end
G.GetMoney = function() return S.money end
G.UnitName = function() return "Blaeste", nil end
G.UnitFullName = function() return "Blaeste", "Forever" end
G.GetRealmName = function() return "Forever" end
G.GetNormalizedRealmName = function() return "Forever" end
G.UnitClass = function() return "Mage", "MAGE", 8 end
G.UnitRace = function() return "Humain", "Human" end
G.UnitFactionGroup = function() return "Alliance", "Alliance" end
G.UnitLevel = function() return 60 end
G.UnitIsDead = function() return false end
G.HasKey = nil
G.GetCursorInfo = function() if S.cursor then return "item", S:Get(S.cursor[1], S.cursor[2]).id end end
G.CursorHasItem = function() return S.cursor ~= nil end
G.ClearCursor = function()
    if S.cursor then
        local x = S:Get(S.cursor[1], S.cursor[2]); if x then x.locked = nil end
        S.cursor = nil
    end
end
G.DeleteCursorItem = function() S.deleted = (S.deleted or 0) + 1; error("DeleteCursorItem appelé : INTERDIT dans Bag Rat") end
G.GetItemInfo = nil   -- ancienne API : absente sur le client moderne

local function ItemInfoTable(bag, slot)
    local x = S:Get(bag, slot)
    if not x then return nil end
    local it = S.items[x.id] or { "?", 1 }
    return { iconFileID = it[12] or 134400, stackCount = x.count, isLocked = x.locked or false, quality = it[2],
        isReadable = false, hasLoot = false, hyperlink = S:Link(x.id), isFiltered = false, hasNoValue = (it[8] or 0) == 0,
        itemID = x.id, isBound = x.bound or false }
end

G.C_Container = {
    GetContainerNumSlots = function(bag) local b = S.bags[bag]; return b and b.size or 0 end,
    GetContainerNumFreeSlots = function(bag)
        local b = S.bags[bag]
        if not b then return 0, 0 end
        local n = 0
        for s = 1, b.size do if not b.slots[s] then n = n + 1 end end
        return n, b.family
    end,
    GetContainerItemInfo = ItemInfoTable,
    GetContainerItemLink = function(bag, slot) local x = S:Get(bag, slot); return x and S:Link(x.id) end,
    GetContainerItemID = function(bag, slot) local x = S:Get(bag, slot); return x and x.id end,
    GetContainerItemQuestInfo = function(bag, slot)
        local x = S:Get(bag, slot)
        return { isQuestItem = x and x.quest or false, questID = x and x.questID or nil, isActive = false }
    end,
    GetContainerItemCooldown = function() return 0, 0, 0 end,
    GetBagName = function(bag) local b = S.bags[bag]; return b and b.link and S.items[b.link] and S.items[b.link][1] end,
    ContainerIDToInventoryID = function(bag) return 30 + bag end,
    GetBagSlotFlag = function() return false end,
    SetBagSlotFlag = noop,
    GetSortBagsRightToLeft = function() return false end,
    SetSortBagsRightToLeft = noop,
    PickupContainerItem = function(bag, slot)
        S.pickups = (S.pickups or 0) + 1
        local b = S.bags[bag]
        assert(b and slot >= 1 and slot <= b.size, "PickupContainerItem hors limites " .. tostring(bag) .. ":" .. tostring(slot))
        if S.combat then S.protectedInCombat = (S.protectedInCombat or 0) + 1 end
        if not S.cursor then
            local x = b.slots[slot]
            if not x then return end
            x.locked = true
            S.cursor = { bag, slot }
            S:Fire("ITEM_LOCK_CHANGED", bag, slot)
            return
        end
        -- dépose ce que tient le curseur
        local fb, fs = S.cursor[1], S.cursor[2]
        local from = S.bags[fb].slots[fs]
        S.cursor = nil
        from.locked = nil
        if fb == bag and fs == slot then S:Fire("ITEM_LOCK_CHANGED", bag, slot); return end
        local to = b.slots[slot]
        local it = S.items[from.id]
        local fam = it and it[9] or 0
        local isBag = it and (it[4] == 1 or it[4] == 11)          -- un sac / carquois rangé n'entre jamais dans un sac spécial
        if b.family ~= 0 and (band(b.family, fam) == 0 or isBag) then
            S.badMoves = (S.badMoves or 0) + 1   -- le jeu refuserait : objet incompatible avec un sac spécial
            S:Fire("ITEM_LOCK_CHANGED", fb, fs)
            return
        end
        if to and to.id == from.id and to.count < (it and it[7] or 1) then
            local room = (it[7] or 1) - to.count
            local n = math.min(room, from.count)
            to.count = to.count + n
            from.count = from.count - n
            if from.count == 0 then S.bags[fb].slots[fs] = nil end
        else
            if to then
                local tf = S.items[to.id] and S.items[to.id][9] or 0
                local fbag = S.bags[fb]
                if fbag.family ~= 0 and band(fbag.family, tf) == 0 then
                    S.badMoves = (S.badMoves or 0) + 1
                    S:Fire("ITEM_LOCK_CHANGED", fb, fs)
                    return
                end
            end
            S.bags[fb].slots[fs], b.slots[slot] = to, from
        end
        -- le serveur met un petit délai : on verrouille brièvement les deux emplacements
        local a, c = S.bags[fb].slots[fs], b.slots[slot]
        if a then a.locked = true end
        if c then c.locked = true end
        S:After(S.latency or 0.05, function()
            if a then a.locked = nil end
            if c then c.locked = nil end
            S:Fire("ITEM_LOCK_CHANGED", fb, fs)
            S:Fire("ITEM_LOCK_CHANGED", bag, slot)
            S:Fire("BAG_UPDATE", fb)
            if fb ~= bag then S:Fire("BAG_UPDATE", bag) end
            S:Fire("BAG_UPDATE_DELAYED")
        end)
    end,
    UseContainerItem = function(bag, slot, target, bankType)
        local x = S:Get(bag, slot)
        if not x then return end
        S.uses = (S.uses or 0) + 1
        if S.combat then S.protectedInCombat = (S.protectedInCombat or 0) + 1 end
        if S.atMerchant then
            local it = S.items[x.id]
            local price = it and it[8] or 0
            if price > 0 then
                S.money = S.money + price * x.count
                S.sold = S.sold or {}
                S.sold[#S.sold + 1] = x.id
                S.bags[bag].slots[slot] = nil
                S:Fire("BAG_UPDATE", bag); S:Fire("PLAYER_MONEY"); S:Fire("BAG_UPDATE_DELAYED")
            end
        elseif S.atBank then
            local dest = bag >= 6 and { 0, 1, 2, 3, 4, 5 } or { 6, 7, 8, 9, 10, 11 }
            local db, ds = S:FirstFree(dest, x.id)
            if db then
                S.bags[db].slots[ds] = x
                S.bags[bag].slots[slot] = nil
                S:Fire("BAG_UPDATE", bag); S:Fire("BAG_UPDATE", db); S:Fire("BAG_UPDATE_DELAYED")
            end
        end
    end,
    SortBags = function()
        S.serverSorts = (S.serverSorts or 0) + 1
    end,
    SortBank = function(t) S.serverBankSorts = (S.serverBankSorts or 0) + 1 end,
    SortBankBags = function() S.serverBankSorts = (S.serverBankSorts or 0) + 1 end,
    GetItemCooldown = function() return 0, 0, 0 end,
}
G.C_Item = {
    GetItemInfoInstant = function(x)
        local id = IdFrom(x); local it = S.items[id]
        if not it then return nil end
        return id, it[10], it[11], it[6], it[12], it[4], it[5]
    end,
    GetItemInfo = function(x)
        local id = IdFrom(x); local it = S.items[id]
        if not it or S.itemsUncached[id] or S.itemsUnknown[id] then
            if S.itemsUnknown[id] then S:After(0.02, function() S:Fire("GET_ITEM_INFO_RECEIVED", id, false) end) end
            return nil
        end
        return it[1], S:Link(id), it[2], it[3], it[13] or 1, it[10], it[11], it[7], it[6], it[12], it[8], it[4], it[5], 0
    end,
    GetItemFamily = function(x) local it = S.items[IdFrom(x)]; return it and it[9] or 0 end,
    GetDetailedItemLevelInfo = function(x) local it = S.items[IdFrom(x)]; return it and it[3] end,
    GetItemQualityByID = function(x) local it = S.items[IdFrom(x)]; return it and it[2] end,
    GetItemNameByID = function(x) local it = S.items[IdFrom(x)]; return it and it[1] end,
    GetItemIconByID = function(x) local it = S.items[IdFrom(x)]; return it and it[12] end,
    GetItemMaxStackSizeByID = function(x) local it = S.items[IdFrom(x)]; return it and it[7] end,
    GetItemCount = function(id)                        -- sacs portés seulement, comme le jeu par défaut
        local n = 0
        for bag = 0, 5 do
            local b = S.bags[bag]
            if b then for _, x in pairs(b.slots) do if x.id == id then n = n + x.count end end end
        end
        return n
    end,
    IsItemDataCachedByID = function(x) return not S.itemsUncached[IdFrom(x)] end,
    RequestLoadItemDataByID = noop,
    GetItemClassInfo = function(c) return ({ [0] = "Consommable", [2] = "Arme", [4] = "Armure", [7] = "Artisanat" })[c] end,
    GetItemSubClassInfo = function() return "Divers" end,
    GetItemInventoryTypeByID = function() return 0 end,
}
G.GetItemClassInfo = G.C_Item.GetItemClassInfo
G.C_NewItems = {
    IsNewItem = function(bag, slot) local x = S:Get(bag, slot); return x and x.new or false end,
    RemoveNewItem = function(bag, slot) local x = S:Get(bag, slot); if x then x.new = nil end end,
    ClearAll = function() for _, b in pairs(S.bags) do for _, x in pairs(b.slots) do x.new = nil end end end,
}
G.C_Bank = {
    FetchPurchasedBankTabData = function(t) if t == 0 then return S.bankTabs end return {} end,
    FetchNumPurchasedBankTabs = function(t) return t == 0 and #S.bankTabs or 0 end,
    AutoDepositItemsIntoBank = function(t) S.autoDeposits = (S.autoDeposits or 0) + 1 end,
    CanViewBank = function() return S.atBank end,
    AreAnyBankTypesViewable = function() return S.atBank end,
    CanPurchaseBankTab = function() return false end,
    CloseBankFrame = function() S:CloseBank() end,
}
G.C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(t) return (t == 8 and S.atBank) or (t == 5 and S.atMerchant) end }
G.C_CVar = { GetCVar = function() return nil end, SetCVar = noop, GetCVarBool = function() return false end, SetCVarBitfield = noop }
G.GetCVar, G.SetCVar, G.GetCVarBool = G.C_CVar.GetCVar, G.C_CVar.SetCVar, G.C_CVar.GetCVarBool
G.C_AddOns = { GetAddOnMetadata = function(_, k) if k == "Version" then return "0.3.0" end end, IsAddOnLoaded = function(n) return (S.loadedAddons or {})[n] or false end }
G.GetAddOnMetadata = G.C_AddOns.GetAddOnMetadata
G.C_Timer = {
    After = function(sec, fn) S:After(sec, fn) end,
    NewTimer = function(sec, fn) local t = { cancelled = false }; t.Cancel = function(s) s.cancelled = true end; t.IsCancelled = function(s) return s.cancelled end
        S:After(sec, function() if not t.cancelled then fn(t) end end); return t end,
    NewTicker = function(sec, fn, n)
        local t = { cancelled = false, left = n }
        t.Cancel = function(s) s.cancelled = true end
        t.IsCancelled = function(s) return s.cancelled end
        local function tick()
            if t.cancelled then return end
            fn(t)
            if t.left then t.left = t.left - 1; if t.left <= 0 then return end end
            if not t.cancelled then S:After(sec, tick) end
        end
        S:After(sec, tick)
        return t
    end,
}
G.C_QuestLog = { IsQuestFlaggedCompleted = function() return false end }
G.C_CurrencyInfo = { GetBackpackCurrencyInfo = function() return nil end }

-- banque de guilde : onglet N rangé dans S.bags[1000 + N] ; C_Container refuse ces numéros (une fuite = une erreur)
do
    local pickup, info = G.C_Container.PickupContainerItem, ItemInfoTable
    for k, fn in pairs(G.C_Container) do
        G.C_Container[k] = function(bag, ...)
            assert(type(bag) ~= "number" or bag < 1000, "C_Container." .. k .. " appelé sur la guilde")
            return fn(bag, ...)
        end
    end
    S.guildTabs, S.guildTab, S.guildMoney, S.guildQueries, S.guildLoaded = {}, 1, 987654, {}, {}
    local function Loaded(tab, slot) return S.atGuild and S.guildLoaded[tab] and S:Get(1000 + tab, slot) end
    G.GetNumGuildBankTabs = function() return #S.guildTabs end
    G.GetGuildBankTabInfo = function(tab)
        local t = S.guildTabs[tab]
        if t then return t.name, t.icon, t.view ~= false, t.deposit ~= false, t.withdraw or -1, t.left or -1 end
    end
    G.GetCurrentGuildBankTab = function() return S.guildTab end
    G.SetCurrentGuildBankTab = function(tab) S.guildTab = tab end
    G.QueryGuildBankTab = function(tab)
        S.guildQueries[#S.guildQueries + 1] = tab
        S:After(0.2, function() S.guildLoaded[tab] = true; S:Fire("GUILDBANKBAGSLOTS_CHANGED") end)
    end
    G.GetGuildBankItemLink = function(tab, slot) local x = Loaded(tab, slot); return x and S:Link(x.id) end
    G.GetGuildBankItemInfo = function(tab, slot)
        local i = Loaded(tab, slot) and info(1000 + tab, slot)
        if i then return i.iconFileID, i.stackCount, i.isLocked, false, i.quality end
    end
    G.PickupGuildBankItem = function(tab, slot)
        S.guildPicks = (S.guildPicks or 0) + 1
        pickup(1000 + tab, slot)
    end
    G.AutoStoreGuildBankItem = function(tab, slot) S.guildStored = { tab, slot } end
    G.SplitGuildBankItem = function(tab, slot, n) S.guildSplit = { tab, slot, n } end
    G.GetGuildBankMoney = function() return S.guildMoney end
    G.CloseGuildBankFrame = function() S:CloseGuild() end
    local fire = nil
    function S:OpenGuild()
        if not fire then                                  -- une case de guilde n'émet pas les événements des sacs
            fire = S.Fire
            S.Fire = function(s, e, a, ...)
                if (e == "BAG_UPDATE" or e == "ITEM_LOCK_CHANGED") and type(a) == "number" and a > 1000 then
                    return fire(s, e == "BAG_UPDATE" and "GUILDBANKBAGSLOTS_CHANGED" or "GUILDBANK_ITEM_LOCK_CHANGED")
                end
                return fire(s, e, a, ...)
            end
        end
        S.atGuild, S.guildLoaded, S.guildTab = true, {}, 1
        S:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10)
        if not G.GuildBankFrame then                      -- chargé par le jeu APRÈS l'événement
            G.GuildBankFrame = NewObject("Frame", "GuildBankFrame", G.UIParent)
            G.GuildBankFrame._shown = false
        end
        G.GuildBankFrame:Show()
        S:Fire("GUILDBANKFRAME_OPENED")
        S:Advance(0.8)
    end
    function S:CloseGuild()
        if not S.atGuild then return end
        S.atGuild = false
        S.guildCloses = (S.guildCloses or 0) + 1
        G.GuildBankFrame:Hide()
        S:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10)
    end
end

----------------------------------------------------------------------------------------------------------------------
-- moteur : événements, minuteurs, OnUpdate
----------------------------------------------------------------------------------------------------------------------
local function protect(f, ...)
    local ok, err = pcall(f, ...)
    if not ok then S.errors[#S.errors + 1] = tostring(err) end
    return ok
end

function S:After(sec, fn)
    self.timers[#self.timers + 1] = { at = self.now + math.max(sec or 0, 0), fn = fn, seq = #self.timers }
end

function S:Fire(event, ...)
    self.fired = self.fired or {}
    self.fired[event] = (self.fired[event] or 0) + 1
    local list = self.events[event]
    if not list then return end
    local copy = {}
    for f in pairs(list) do copy[#copy + 1] = f end
    for _, f in ipairs(copy) do
        local h = f._scripts.OnEvent
        if h then protect(h, f, event, ...) end
    end
end

-- avance le temps : minuteurs puis OnUpdate des cadres visibles, par pas de 1/60 s
function S:Advance(sec)
    local stop = self.now + (sec or 0)
    repeat
        local step = math.min(1 / 60, math.max(stop - self.now, 0))
        self.now = self.now + step
        -- minuteurs échus (ceux créés pendant le passage attendent le pas suivant)
        local due, keep = {}, {}
        for _, t in ipairs(self.timers) do if t.at <= self.now + 1e-9 then due[#due + 1] = t else keep[#keep + 1] = t end end
        self.timers = keep
        table.sort(due, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.seq < b.seq end)
        for _, t in ipairs(due) do protect(t.fn) end
        for _, f in ipairs(self.frames) do
            local u = f._scripts.OnUpdate
            if u and f:IsVisible() then protect(u, f, step) end
        end
    until self.now >= stop - 1e-9
end

----------------------------------------------------------------------------------------------------------------------
-- chargement de l'addon et scénarios
----------------------------------------------------------------------------------------------------------------------
function S:LoadAddon(savedVars)
    -- nouveau « /reload » : on efface les traces d'un chargement précédent dans le même état Lua
    -- (crochets sur les fonctions et cadres du jeu, abonnements aux événements, minuteurs)
    for _, n in ipairs({ "ToggleAllBags", "OpenAllBags", "CloseAllBags", "ToggleBackpack", "OpenBackpack", "CloseBackpack",
        "ToggleBag", "OpenBag", "CloseBag", "ToggleBackpack_Combined" }) do G[n] = noop end
    G.GuildBankFrame = nil
    for _, f in ipairs({ G.BankFrame, G.ContainerFrameCombinedBags }) do f._scripts = {}; f._parent = G.UIParent end
    for i = 1, 13 do local f = G["ContainerFrame" .. i]; f._scripts = {}; f._parent = G.UIParent end
    self.events, self.timers, self.frames = {}, {}, {}
    G.BagRatDB = savedVars
    self.ns = {}
    local toc = assert(io.open(ROOT .. "/BagRat/BagRat.toc", "r"))
    self.files = {}
    for line in toc:lines() do
        line = line:gsub("\r", "")
        if line ~= "" and not line:match("^#") then
            local path = line:gsub("\\", "/")
            self.files[#self.files + 1] = path
            local f, err = loadfile(ROOT .. "/BagRat/" .. path)
            if not f then error("syntaxe : " .. err) end
            local ok, e = pcall(f, "BagRat", self.ns)
            if not ok then error("chargement de " .. path .. " : " .. tostring(e)) end
        end
    end
    toc:close()
    self:Fire("ADDON_LOADED", "BagRat")
    return self.ns
end

function S:Login()
    self:Fire("PLAYER_LOGIN")
    self:Fire("PLAYER_ENTERING_WORLD", true, false)
    self:Fire("BAG_UPDATE_DELAYED")
    self:Advance(0.2)
end

function S:OpenBank()
    self.atBank = true
    self:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
    self:Fire("BANKFRAME_OPENED")
    G.BankFrame:Show()
    self:Advance(0.1)
end
function S:CloseBank()
    if not self.atBank then return end
    self.atBank = false
    self:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 8)
    self:Fire("BANKFRAME_CLOSED")
    G.BankFrame:Hide()
    self:Advance(0.1)
end
function S:OpenMerchant()
    self.atMerchant = true
    self:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 5)
    self:Fire("MERCHANT_SHOW")
    G.MerchantFrame:Show()
    self:Advance(0.1)
end
function S:CloseMerchant()
    self.atMerchant = false
    self:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 5)
    self:Fire("MERCHANT_CLOSED")
    G.MerchantFrame:Hide()
    self:Advance(0.1)
end
function S:EnterCombat() self.combat = true; self:Fire("PLAYER_REGEN_DISABLED") end
function S:LeaveCombat() self.combat = false; self:Fire("PLAYER_REGEN_ENABLED") end
function S:Slash(text)
    local cmd, rest = text:match("^(/%S+)%s*(.*)$")
    for k, fn in pairs(G.SlashCmdList) do
        for i = 1, 5 do
            local s = G["SLASH_" .. k .. i]
            if s and s:lower() == cmd:lower() then return fn(rest) end
        end
    end
    error("commande inconnue " .. text)
end
function S:AssertNoErrors(where)
    if #self.errors > 0 then error((where or "") .. " erreurs Lua :\n  " .. table.concat(self.errors, "\n  "), 2) end
end
function S:LastChat() return self.chat[#self.chat] end

return S
