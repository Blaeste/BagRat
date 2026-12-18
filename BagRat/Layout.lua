-- Bag Rat : mise en page des fenêtres (codeur 2).
-- Deux moitiés :
--   1) PURE (Layout.Build / Same / Place / ShouldDefer / Diff) : aucune API WoW, testée hors jeu (tests/test_layout.lua) ;
--   2) CADRES (Layout:Run) : pose les boutons, une seule remise en page par lot, et SEULEMENT si la liste a changé.
-- Promesse : jamais de mise en page complète par objet, jamais de saut sous la souris.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local floor, max, min = math.floor, math.max, math.min

local Layout = {}
BR.Layout = Layout

---------------------------------------------------------------------------------------------------
-- 1) PARTIE PURE
---------------------------------------------------------------------------------------------------

-- un emplacement = un entier (pas de table par objet : zéro déchet à chaque lot)
function Layout.Id(bag, slot) return (bag + 100) * 1000 + slot end
function Layout.Split(id) return floor(id / 1000) - 100, id % 1000 end
local Id = Layout.Id

-- sacs « ordinaires » : leurs places libres vont ensemble
local GENERAL = { backpack = true, bag = true, bank = true }
function Layout.FreeKind(kind)
    if kind == nil or GENERAL[kind] then return "normal" end
    return kind
end
function Layout.IsSpecial(kind) return Layout.FreeKind(kind) ~= "normal" end

-- nom affiché des types de place libre (traduit à l'affichage)
Layout.FREE_LABEL = {
    normal = "Place libre", quiver = "Carquois", ammo = "Giberne", soul = "Sac d'âmes", herb = "Sac d'herbes",
    enchant = "Sac d'enchanteur", engineering = "Sac d'ingénieur", mining = "Sac de mineur", leather = "Sac de travail du cuir",
    gem = "Sac de gemmes", keyring = "Trousseau", reagent = "Sac de composants", special = "Sac spécial",
}

--[[ Layout.Build(o) -> plan
o = {
  view       = "categories" | "single",
  bags       = { 0, 1, 2, ... }                       -- ordre physique
  getBag     = function(bag) -> { size, kind, icon, name, slots = { [slot] = rec | false } } | nil
  categorize = function(rec) -> key                    -- BR.Categories:Get
  categories = { {key=, label=}, ... }                 -- ordre d'affichage
  collapsed  = { [key] = true }
  sticky     = table ou nil : [id] = itemID des objets montrés « Nouveaux » (ils y restent tant que la fenêtre est ouverte)
}
plan = { view, sections = { { key, label, header (bool), collapsed, count, icon, special,
                               ids = { id, ... }, counts = { [i] = n } (places libres) } } }
]]
function Layout.Build(o)
    local plan = { view = o.view, sections = {} }
    local secs = plan.sections
    local getBag = o.getBag
    if o.view == "single" then
        local general
        for _, bag in ipairs(o.bags) do
            local info = getBag(bag)
            if info and (info.size or 0) > 0 then
                local sec
                if Layout.IsSpecial(info.kind) then
                    sec = { key = "bag:" .. bag, label = info.name or Layout.FREE_LABEL[info.kind] or "Sac spécial",
                            labelIsKey = not info.name, icon = info.icon, special = true, header = true, ids = {} }
                    secs[#secs + 1] = sec
                else
                    if not general then
                        general = { key = "bags", header = false, ids = {} }
                        secs[#secs + 1] = general
                    end
                    sec = general
                end
                local ids = sec.ids
                for slot = 1, info.size do ids[#ids + 1] = Id(bag, slot) end
                sec.count = #ids
            end
        end
        return plan
    end

    -- vue catégories
    local byKey, known = {}, {}
    for _, c in ipairs(o.categories) do known[c.key] = true end
    local free, freeOrder = {}, {}
    local sticky, categorize = o.sticky, o.categorize
    for _, bag in ipairs(o.bags) do
        local info = getBag(bag)
        if info and (info.size or 0) > 0 then
            local slots = info.slots or {}
            for slot = 1, info.size do
                local rec = slots[slot]
                local id = Id(bag, slot)
                if rec then
                    local key
                    if sticky and sticky[id] and sticky[id] == rec.itemID then
                        key = "new"
                    else
                        key = categorize(rec)
                        if sticky then sticky[id] = (key == "new") and rec.itemID or nil end
                    end
                    if not known[key] then key = known.misc and "misc" or key end
                    local list = byKey[key]
                    if not list then list = {}; byKey[key] = list end
                    list[#list + 1] = id
                else
                    if sticky then sticky[id] = nil end
                    local fk = Layout.FreeKind(info.kind)
                    local f = free[fk]
                    if not f then
                        f = { id = id, n = 0, icon = info.icon }
                        free[fk] = f
                        freeOrder[#freeOrder + 1] = fk
                    end
                    f.n = f.n + 1
                end
            end
        end
    end
    local collapsed = o.collapsed or {}
    local function add(key, label)
        local list = byKey[key]
        if list and #list > 0 then
            local folded = collapsed[key] and true or false
            secs[#secs + 1] = { key = key, label = label, labelIsKey = true, header = true, collapsed = folded,
                                count = #list, ids = folded and {} or list }
            byKey[key] = nil
        end
    end
    for _, c in ipairs(o.categories) do add(c.key, c.label) end
    for key in pairs(byKey) do add(key, key) end                  -- clé inconnue sans « misc » : jamais perdue
    if #freeOrder > 0 then
        -- « normal » d'abord, puis les sacs spéciaux dans l'ordre physique
        table.sort(freeOrder, function(a, b)
            if a == "normal" or b == "normal" then return a == "normal" and b ~= "normal" end
            return free[a].id < free[b].id
        end)
        local sec = { key = "free", label = "Place libre", labelIsKey = true, header = true, ids = {}, counts = {},
                      kinds = {}, collapsed = collapsed.free and true or false }
        local total = 0
        for _, fk in ipairs(freeOrder) do total = total + free[fk].n end
        sec.count = total
        if not sec.collapsed then
            for i, fk in ipairs(freeOrder) do
                sec.ids[i], sec.counts[i], sec.kinds[i] = free[fk].id, free[fk].n, fk
            end
        end
        secs[#secs + 1] = sec
    end
    return plan
end

-- deux plans posent-ils les mêmes boutons aux mêmes places ? (les nombres « ×12 » et « (5) » se mettent à jour sur place)
function Layout.Same(a, b)
    if not (a and b) or a.view ~= b.view then return false end
    local sa, sb = a.sections, b.sections
    if #sa ~= #sb then return false end
    for i = 1, #sa do
        local x, y = sa[i], sb[i]
        if x.key ~= y.key or x.collapsed ~= y.collapsed or x.header ~= y.header then return false end
        local ix, iy = x.ids, y.ids
        if #ix ~= #iy then return false end
        for k = 1, #ix do if ix[k] ~= iy[k] then return false end end
    end
    return true
end

--[[ Layout.Place(plan, g) : positions en pixels, origine en haut à gauche du contenu, y vers le bas.
g = { columns, size, spacing, header (hauteur d'en-tête), gap (entre sections), rule (hauteur d'un trait de séparation) }
Remplit sec.y (haut de l'en-tête), sec.top (haut de la grille), sec.h ; sec.x[i], sec.yy[i] pour chaque bouton.
Renvoie largeur, hauteur. ]]
function Layout.Place(plan, g)
    local cols = max(1, g.columns or 10)
    local size, sp = g.size or 37, g.spacing or 2
    local step = size + sp
    local headerH, gap = g.header or 18, g.gap or 6
    local y = 0
    local first = true
    for _, sec in ipairs(plan.sections) do
        if not first then y = y + gap end
        first = false
        sec.y = y
        if sec.header then y = y + headerH end
        sec.top = y
        local xs, ys = {}, {}
        local n = #sec.ids
        for i = 1, n do
            local c = (i - 1) % cols
            local r = floor((i - 1) / cols)
            xs[i], ys[i] = c * step, y + r * step
        end
        sec.x, sec.yy = xs, ys
        if n > 0 then y = y + (floor((n - 1) / cols) + 1) * step - sp end
        sec.h = y - sec.y
    end
    return cols * step - sp, y
end

-- faut-il reporter la remise en page ? (fenêtre survolée ET (objet au curseur OU clic il y a moins de 0,4 s))
Layout.CLICK_GRACE = 0.4
function Layout.ShouldDefer(hovered, cursorHasItem, now, lastClick)
    if not hovered then return false end
    if cursorHasItem then return true end
    return (lastClick ~= nil) and (now - lastClick) < Layout.CLICK_GRACE
end

-- emplacements devenus visibles entre deux plans (ceux-là doivent être remplis même si leur sac n'est pas « sale »)
function Layout.Shown(plan)
    local set = {}
    for _, sec in ipairs(plan.sections) do
        for _, id in ipairs(sec.ids) do set[id] = true end
    end
    return set
end

---------------------------------------------------------------------------------------------------
-- 2) PARTIE CADRES (rien ne s'exécute au chargement)
---------------------------------------------------------------------------------------------------

local HEADER_H, GAP, SPACING = 18, 6, 2
Layout.HEADER_H, Layout.GAP, Layout.SPACING = HEADER_H, GAP, SPACING

local function Settings() return BR.db and BR.db.settings or {} end

-- options de construction du plan pour une fenêtre
local function BuildFor(win)
    local s = Settings()
    local cats = BR.Categories and BR.Categories.list or { { key = "misc", label = "Divers" } }
    local categorize = BR.Categories and function(rec) return BR.Categories:Get(rec) end or function() return "misc" end
    return Layout.Build({
        view = s.view == "single" and "single" or "categories",
        bags = win:Bags(),
        getBag = function(bag) return BR.Data and BR.Data:GetBag(bag) end,
        categorize = categorize,
        categories = cats,
        collapsed = s.collapsed,
        sticky = win.sticky,
    })
end

-- en-tête de section (catégorie repliable, ou trait + icône de sac spécial)
local function Header(win, i)
    local h = win.headers[i]
    if h then return h end
    local Kit = ns.Kit
    h = CreateFrame("Button", nil, win.content)
    h:SetHeight(HEADER_H)
    h.arrow = h:CreateTexture(nil, "ARTWORK")
    h.arrow:SetSize(12, 12)
    h.arrow:SetPoint("LEFT", 0, 0)
    h.icon = h:CreateTexture(nil, "ARTWORK")
    h.icon:SetSize(14, 14)
    h.icon:SetPoint("LEFT", 0, 0)
    h.text = Kit.Title(h, 11)
    h.text:SetPoint("LEFT", 16, 0)
    h.rule = Kit.Rule(h)
    h.rule:SetPoint("LEFT", h.text, "RIGHT", 6, 0)
    h.rule:SetPoint("RIGHT", h, "RIGHT", 0, 0)
    local hl = h:CreateTexture(nil, "BACKGROUND")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    h:SetHighlightTexture(hl)
    h:RegisterForClicks("LeftButtonUp")
    h:SetScript("OnClick", function(self)
        if not self.key or self.special then return end
        local s = Settings()
        s.collapsed = s.collapsed or {}
        s.collapsed[self.key] = not s.collapsed[self.key] or nil
        win.lastClick = nil                  -- un clic sur un en-tête n'a pas à retarder sa propre remise en page
        Layout:Run(win, nil, true)
    end)
    win.headers[i] = h
    return h
end

local function HeaderText(sec)
    local label = sec.labelIsKey and L[sec.label] or sec.label or ""
    if sec.count and sec.header and not sec.special then
        return ("%s |cff9d9d9d(%d)|r"):format(label, sec.count)
    end
    return label
end

local function PaintHeader(h, sec)
    h.key, h.special = sec.key, sec.special
    h.text:SetText(HeaderText(sec))
    if sec.special then
        h.arrow:Hide()
        h.icon:SetTexture(sec.icon or 134400)
        h.icon:Show()
    else
        h.icon:Hide()
        h.arrow:Show()
        local ok = h.arrow.SetAtlas and pcall(h.arrow.SetAtlas, h.arrow, sec.collapsed and "common-icon-forwardarrow" or "common-icon-downarrow")
        if not ok then
            h.arrow:SetTexture(sec.collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
        end
    end
end

-- pose tout (une seule fois par lot) ; ne déplace que les boutons dont la place a changé
local function Apply(win, plan, shown)
    local s = Settings()
    local size = s.iconSize or 37
    local scale = size / 37
    local IB = BR.ItemButtons
    local w, h = Layout.Place(plan, { columns = win:Columns(), size = size, spacing = SPACING, header = HEADER_H, gap = GAP })
    -- 1) cacher ce qui n'est plus dans le plan
    for id, b in pairs(win.placed) do
        if not shown[id] then
            b:Hide()
            b.brX = nil
            win.placed[id] = nil
            if IB then IB:SetFree(b, nil) end
        end
    end
    -- 2) en-têtes
    local nh = 0
    for _, sec in ipairs(plan.sections) do
        if sec.header then
            nh = nh + 1
            local hd = Header(win, nh)
            PaintHeader(hd, sec)
            hd:ClearAllPoints()
            hd:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -sec.y)
            hd:SetWidth(w)
            hd:Show()
        end
    end
    for i = nh + 1, #win.headers do win.headers[i]:Hide() end
    -- 3) boutons
    local missing = false
    for _, sec in ipairs(plan.sections) do
        for i, id in ipairs(sec.ids) do
            local bag, slot = Layout.Split(id)
            local b = IB and IB:Get(bag, slot, win.content, scale)
            if b then
                local x, y = sec.x[i], sec.yy[i]
                if b.brX ~= x or b.brY ~= y or b.brScale ~= scale then
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", b:GetParent(), "TOPLEFT", x / scale, -y / scale)
                    b.brX, b.brY, b.brScale = x, y, scale
                end
                if not b:IsShown() then b:Show() end
                win.placed[id] = b
                IB:SetFree(b, sec.counts and sec.counts[i] or nil, sec.kinds and sec.kinds[i])
            else
                missing = true                       -- bouton pas encore créé (combat) : refait à la sortie du combat
            end
        end
    end
    win.missing = missing
    win:SetContentSize(w, h)
end

-- nombres « ×12 » des places libres et « (5) » des en-têtes : sur place, sans rien déplacer
local function ApplyCounts(win, plan)
    local IB = BR.ItemButtons
    local nh = 0
    for _, sec in ipairs(plan.sections) do
        if sec.header then
            nh = nh + 1
            local hd = win.headers[nh]
            if hd then hd.text:SetText(HeaderText(sec)) end
        end
        if sec.counts and IB then
            for i, id in ipairs(sec.ids) do
                local b = win.placed[id]
                if b then IB:SetFree(b, sec.counts[i], sec.kinds[i]) end
            end
        end
    end
end

local function now() return GetTime and GetTime() or 0 end

local function CursorBusy()
    if _G.CursorHasItem and _G.CursorHasItem() then return true end
    return (GetCursorInfo and GetCursorInfo() ~= nil) or false
end
Layout.CursorBusy = CursorBusy

-- remet en page une fenêtre ; dirty = { [bag] = true } (nil = tout) ; force = remise en page même si la liste est identique
function Layout:Run(win, dirty, force)
    if not win:IsShown() then
        win.needFull = true
        return
    end
    local t0 = debugprofilestop and debugprofilestop()
    local plan = BuildFor(win)
    local same = not force and not win.needFull and Layout.Same(plan, win.plan) and not win.missing
    local IB = BR.ItemButtons
    if same then
        -- rien ne bouge : on ne fait que remplir les boutons des sacs touchés
        win.plan = plan
        ApplyCounts(win, plan)
        if IB then IB:UpdateBags(win.placed, dirty) end
        win:UpdateFooter()
        return
    end
    if not force and Layout.ShouldDefer(win:IsMouseOver(), CursorBusy(), now(), win.lastClick) then
        -- pas de saut sous la souris : contenus à jour sur place, mise en page plus tard
        win.deferred = true
        if IB then IB:UpdateBags(win.placed, dirty) end
        win:UpdateFooter()
        win:WatchDeferred()
        return
    end
    local shown = Layout.Shown(plan)
    local before = win.placed
    local fresh = {}
    for id in pairs(shown) do if not before[id] then fresh[id] = true end end
    Apply(win, plan, shown)
    win.plan, win.needFull, win.deferred = plan, false, false
    if IB then
        if dirty == nil or win.fullFill then
            IB:UpdateBags(win.placed, nil)
            win.fullFill = false
        else
            IB:UpdateBags(win.placed, dirty, fresh)
        end
    end
    win:UpdateFooter()
    if t0 then
        local ms = debugprofilestop() - t0
        local st = BR.UI.stats
        st.last, st.count = ms, st.count + 1
        if ms > st.max then st.max = ms end
        if ms > 8 then st.slow = st.slow + 1 end
    end
end
