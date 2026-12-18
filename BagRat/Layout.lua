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

-- tiroir d'un objet : "quest", "keys" ou nil
function Layout.DrawerOf(rec)
    if rec.isQuest or rec.questID or rec.startsQuest or rec.classID == 12 then return "quest" end
    if rec.classID == 13 then return "keys" end
end

--[[ Layout.Build(o) -> plan
o = {
  view       = "categories" | "single",
  bags       = { 0, 1, 2, ... }                       -- ordre physique
  getBag     = function(bag) -> { size, kind, icon, name, slots = { [slot] = rec | false } } | nil
  categorize = function(rec) -> key                    -- BR.Categories:Get
  categories = { {key=, label=}, ... }                 -- ordre d'affichage
  collapsed  = { [key] = true }
  drawers    = { quest = true, keys = true } ou nil    -- tiroirs : à part dans les deux vues, fermés à l'ouverture
  saleOf     = function(rec, locked) -> clé ou nil     -- sections « à vendre » ; saleSections = { {key=, label=}, ... }
  open       = { [key] = true } ou nil                 -- tiroirs ouverts par le joueur
  isLocked   = function(bag, slot, itemID) ou nil      -- un objet verrouillé ne change jamais de place
  place      = { [itemID] = key }, order = { [key] = { itemID, ... } } ou nil   -- choix du joueur
  pins       = { [itemID] = { key=, index= } } ou nil  -- place des objets verrouillés (vue catégories)
  sticky     = table ou nil : [id] = itemID des objets montrés « Nouveaux » (ils y restent tant que la fenêtre est ouverte)
}
plan = { view, sections = { { key, label, header (bool), collapsed, count, icon, special,
                               ids = { id, ... }, counts = { [i] = n } (places libres) } } }
]]
function Layout.Build(o)
    local plan = { view = o.view, sections = {} }
    local secs = plan.sections
    local getBag = o.getBag
    local drawers, open, isLocked = o.drawers or {}, o.open or {}, o.isLocked
    local function Folded(key)
        if drawers[key] then return not open[key] end
        return (o.collapsed and o.collapsed[key]) and true or false
    end
    if o.view == "single" then
        local general
        local pulled = {}                                -- [tiroir] = { ids, bang }
        local function Pull(key, id, rec)
            local d = pulled[key]
            if not d then d = { ids = {} }; pulled[key] = d end
            d.ids[#d.ids + 1] = id
            if rec and rec.startsQuest then d.bang = true end
        end
        for _, bag in ipairs(o.bags) do
            local info = getBag(bag)
            if info and (info.size or 0) > 0 and info.kind == "keyring" then
                for slot = 1, info.size do               -- trousseau : seulement les clés, pas ses places vides
                    if info.slots[slot] then Pull("keys", Id(bag, slot), info.slots[slot]) end
                end
            elseif info and (info.size or 0) > 0 then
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
                for slot = 1, info.size do
                    local rec = info.slots and info.slots[slot]
                    local d
                    if rec and (not sec.special or info.kind == "reagent")
                        and not (isLocked and isLocked(bag, slot, rec.itemID)) then
                        d = Layout.DrawerOf(rec)
                        if not (d and drawers[d]) then d = o.saleOf and o.saleOf(rec) end
                    end
                    if d then
                        Pull(d, Id(bag, slot), rec)
                    else
                        ids[#ids + 1] = Id(bag, slot)
                    end
                end
                sec.count = #ids
            end
        end
        local at = general and 1 or 0
        for i, sec in ipairs(secs) do if sec == general then at = i end end
        local parts = { { key = "quest", label = "Quête" }, { key = "keys", label = "Clés" } }
        for _, p in ipairs(o.saleSections or {}) do parts[#parts + 1] = p end
        for _, part in ipairs(parts) do                  -- juste sous le grand sac
            local key = part.key
            local d = pulled[key]
            if d then
                local folded = Folded(key)
                at = at + 1
                table.insert(secs, at, { key = key, label = part.label, labelIsKey = true, header = true,
                    collapsed = folded, count = #d.ids, ids = folded and {} or d.ids, bang = d.bang })
            end
        end
        return plan
    end

    -- vue catégories
    local byKey, known = {}, {}
    for _, c in ipairs(o.categories) do known[c.key] = true end
    for _, c in ipairs(o.saleSections or {}) do known[c.key] = true end
    local free, freeOrder = {}, {}
    local sticky, categorize = o.sticky, o.categorize
    local place, order, pins = o.place or {}, o.order or {}, o.pins or {}
    local pinned, bang, itemOf = {}, {}, {}
    plan.items = itemOf                                  -- [id] = itemID
    for _, bag in ipairs(o.bags) do
        local info = getBag(bag)
        if info and (info.size or 0) > 0 then
            local slots = info.slots or {}
            for slot = 1, info.size do
                local rec = slots[slot]
                local id = Id(bag, slot)
                if rec then
                    itemOf[id] = rec.itemID
                    local locked = isLocked and isLocked(bag, slot, rec.itemID)
                    local pin = locked and pins[rec.itemID]
                    local key = pin and pin.key or place[rec.itemID]
                    if key and not known[key] then key, pin = nil, nil end   -- section coupée dans les options
                    local sale = not key and o.saleOf and o.saleOf(rec, locked)
                    local d = Layout.DrawerOf(rec)
                    if key then
                        if sticky then sticky[id] = nil end
                    elseif d and drawers[d] then
                        key = d
                    elseif sale then
                        key = sale
                        if sticky then sticky[id] = nil end
                    elseif locked then
                        key = categorize(rec, true)      -- jamais dans « Nouveaux » : il bougerait plus tard
                    elseif sticky and sticky[id] and sticky[id] == rec.itemID then
                        key = "new"
                    else
                        key = categorize(rec)
                        if sticky then sticky[id] = (key == "new") and rec.itemID or nil end
                    end
                    if not known[key] then key = known.misc and "misc" or key end
                    if rec.startsQuest then bang[key] = true end
                    local list = byKey[key]
                    if not list then list = {}; byKey[key] = list end
                    if pin then
                        pinned[key] = pinned[key] or {}
                        table.insert(pinned[key], { id = id, index = pin.index, itemID = rec.itemID })
                    else
                        list[#list + 1] = id
                    end
                elseif info.kind ~= "keyring" then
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
    -- ordre choisi par le joueur (le reste suit, dans l'ordre des sacs), puis les objets verrouillés à leur place exacte
    for key, list in pairs(byKey) do
        local chosen = order[key]
        if chosen and #chosen > 0 then
            local rank = {}
            for i, itemID in ipairs(chosen) do rank[itemID] = i end
            local last = #chosen + 1
            table.sort(list, function(a, b)
                local ra, rb = rank[itemOf[a]] or last, rank[itemOf[b]] or last
                if ra ~= rb then return ra < rb end
                return a < b
            end)
        end
        local pl = pinned[key]
        if pl then
            table.sort(pl, function(a, b)
                if a.index ~= b.index then return a.index < b.index end
                if a.itemID ~= b.itemID then return a.itemID < b.itemID end
                return a.id < b.id
            end)
            local prev, shift = nil, 0                   -- plusieurs piles du même objet : côte à côte
            for _, p in ipairs(pl) do
                shift = (prev == p.itemID) and shift + 1 or 0
                prev = p.itemID
                table.insert(list, min(p.index + shift, #list + 1), p.id)
            end
        end
    end
    local collapsed = o.collapsed or {}
    local function add(key, label)
        local list = byKey[key]
        if list and #list > 0 then
            local folded = Folded(key)
            secs[#secs + 1] = { key = key, label = label, labelIsKey = true, header = true, collapsed = folded,
                                count = #list, ids = folded and {} or list, all = list, bang = bang[key] }
            byKey[key] = nil
        end
    end
    for _, c in ipairs(o.categories) do add(c.key, c.label) end
    for _, c in ipairs(o.saleSections or {}) do add(c.key, c.label) end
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

-- retient la place actuelle des objets verrouillés qui n'en ont pas encore (ids = { [itemID] = true })
function Layout.CapturePins(plan, ids, pins)
    if not plan or plan.view == "single" then return end
    for _, sec in ipairs(plan.sections) do
        if sec.all and sec.key ~= "new" and not sec.key:find("^sale_") then   -- verrouillé = plus à vendre
            for i, id in ipairs(sec.all) do
                local itemID = plan.items[id]
                if ids[itemID] and not pins[itemID] then pins[itemID] = { key = sec.key, index = i } end
            end
        end
    end
end

--[[ Layout.Move : le joueur dépose itemID dans la catégorie key (nil ou "new" = catégorie automatique).
store = { place, order } ; hit = { sec, i (bouton visé), atEnd } ou nil (début). Pur : ne touche que store et pins. ]]
function Layout.Move(store, pins, plan, itemID, key, hit, locked)
    for _, list in pairs(store.order) do
        for i = #list, 1, -1 do if list[i] == itemID and list ~= store.order[key] then table.remove(list, i) end end
    end
    pins[itemID] = nil
    if key == nil or key == "new" then
        store.place[itemID] = nil
        if key == "new" then store.order.new = nil end
        return
    end
    local sec
    for _, s in ipairs(plan and plan.sections or {}) do if s.key == key then sec = s end end
    -- l'ordre visible, plus les objets connus mais absents, chacun derrière son ancien voisin
    local list, seen = {}, {}
    for _, id in ipairs(sec and sec.all or {}) do
        local it = plan.items[id]
        if not seen[it] then seen[it] = true; list[#list + 1] = it end
    end
    local function Pos(it) for i, v in ipairs(list) do if v == it then return i end end end
    local old = store.order[key] or {}
    for i, it in ipairs(old) do
        if not seen[it] then
            seen[it] = true
            table.insert(list, i > 1 and (Pos(old[i - 1]) or #list) + 1 or 1, it)
        end
    end
    local target = hit and hit.i and sec and plan.items[sec.ids[hit.i]]
    local from, to = Pos(itemID), target and Pos(target)
    if target ~= itemID then
        if from then table.remove(list, from) end
        local at = 1
        if target then
            at = Pos(target)
            if from and from < to then at = at + 1 end   -- glissé vers l'avant : il prend la place de la cible
        elseif hit and hit.atEnd then
            at = #list + 1
        end
        table.insert(list, at, itemID)
    end
    store.place[itemID], store.order[key] = key, list
    if locked then
        pins[itemID] = { key = key, index = hit and (hit.i or (hit.atEnd and sec and #sec.all + 1)) or 1 }
    end
end

-- ce qu'il y a sous un point du contenu (après Place) ; step = bouton + espace. nil = rien
function Layout.Hit(plan, x, y, step)
    for _, sec in ipairs(plan.sections) do
        if sec.y and y >= sec.y and y < sec.y + max(sec.h, 1) + 3 and x >= 0 then
            if y < sec.top then return { sec = sec } end
            for i = 1, #sec.ids do
                if x >= sec.x[i] and x < sec.x[i] + step and y >= sec.yy[i] and y < sec.yy[i] + step then
                    return { sec = sec, i = i }
                end
            end
            return { sec = sec, atEnd = true }
        end
    end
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

function Layout.Drawers()
    local s = Settings()
    return { quest = s.questDrawer and true or nil, keys = s.keyDrawer and true or nil }
end

-- options de construction du plan pour une fenêtre
local function BuildFor(win)
    local s = Settings()
    local cats = BR.Categories and BR.Categories.list or { { key = "misc", label = "Divers" } }
    local categorize = BR.Categories and function(rec, asOld) return BR.Categories:Get(rec, asOld) end or function() return "misc" end
    return Layout.Build({
        view = s.view == "single" and "single" or "categories",
        bags = win:Bags(),
        getBag = function(bag) return BR.Data and BR.Data:GetBag(bag) end,
        categorize = categorize,
        categories = cats,
        collapsed = s.collapsed,
        sticky = win.sticky,
        drawers = Layout.Drawers(), open = win.open,
        saleSections = s.saleMode == "sections" and BR.Sale and BR.Sale.SECTIONS or nil,
        saleOf = s.saleMode == "sections" and BR.Sale and function(rec, locked) return BR.Sale:SectionOf(rec, locked) end or nil,
        isLocked = BR.Locks and function(bag, slot, itemID) return BR.Locks:IsLocked(bag, slot, itemID) end,
        place = BR.char and BR.char.place, order = BR.char and BR.char.order,
        pins = BR.char and BR.char.pins and BR.char.pins[win.which],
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
        if Layout.Drawers()[self.key] then       -- tiroir : ouvert jusqu'à la fermeture de la fenêtre
            win.open[self.key] = not win.open[self.key] or nil
        else
            s.collapsed = s.collapsed or {}
            s.collapsed[self.key] = not s.collapsed[self.key] or nil
        end
        win.lastClick = nil                  -- un clic sur un en-tête n'a pas à retarder sa propre remise en page
        Layout:Run(win, nil, true)
    end)
    win.headers[i] = h
    return h
end

local function HeaderText(sec)
    local label = sec.labelIsKey and L[sec.label] or sec.label or ""
    if sec.count and sec.header and not sec.special then
        return ("%s |cff9d9d9d(%d)|r%s"):format(label, sec.count, sec.bang and " |cffffd200!|r" or "")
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

-- objets verrouillés : note leur place, oublie celle des objets libérés
function Layout:KeepPins(win, plan)
    local pins = BR.char and BR.char.pins and BR.char.pins[win.which]
    if not (pins and BR.Locks) then return end
    local ids = BR.Locks:IDs()
    for itemID in pairs(pins) do if not ids[itemID] then pins[itemID] = nil end end
    Layout.CapturePins(plan or win.plan, ids, pins)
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
    Layout:KeepPins(win, plan)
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
        -- rien ne bouge : on ne fait que remplir les boutons des sacs touchés (les positions restent valables)
        for i, sec in ipairs(plan.sections) do
            local o = win.plan.sections[i]
            sec.y, sec.top, sec.h, sec.x, sec.yy = o.y, o.top, o.h, o.x, o.yy
        end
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
