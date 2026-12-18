-- Bag Rat : tests de la partie pure de Layout.lua (aucune API WoW)
local ns = { BR = {}, L = setmetatable({}, { __index = function(_, k) return k end }) }
LoadAddonFile("Layout.lua", ns)
local Layout = ns.BR.Layout
assert(Layout, "BR.Layout existe")

local function eq(a, b, msg) if a ~= b then error((msg or "") .. " : attendu " .. tostring(b) .. ", obtenu " .. tostring(a), 2) end end

-- Id / Split, y compris les sacs négatifs (trousseau -2, banque -1)
for _, p in ipairs({ { 0, 1 }, { 5, 14 }, { 6, 98 }, { -2, 12 }, { -1, 28 }, { 12, 1 } }) do
    local b, s = Layout.Split(Layout.Id(p[1], p[2]))
    eq(b, p[1], "Split sac"); eq(s, p[2], "Split place")
end

-- faux sacs
local function item(id, cat, extra)
    local r = { itemID = id, cat = cat }
    if extra then for k, v in pairs(extra) do r[k] = v end end
    return r
end
local BAGS
local function getBag(bag) return BAGS[bag] end
local CATS = { { key = "new", label = "Nouveaux" }, { key = "equipment", label = "Équipement" },
               { key = "consumable", label = "Consommables" }, { key = "misc", label = "Divers" }, { key = "junk", label = "Gris" } }
local function categorize(rec) return rec.cat end
local function reset()
    BAGS = {
        [0] = { size = 4, kind = "backpack", icon = 133633, slots = { item(10, "equipment"), false, item(11, "junk"), false } },
        [1] = { size = 3, kind = "bag", icon = 1, slots = { item(12, "consumable"), item(13, "equipment"), false } },
        [2] = { size = 2, kind = "quiver", icon = 2, name = "Carquois en cuir", slots = { false, item(14, "misc") } },
    }
end
reset()
local function build(view, extra)
    local o = { view = view, bags = { 0, 1, 2 }, getBag = getBag, categorize = categorize, categories = CATS, collapsed = {} }
    if extra then for k, v in pairs(extra) do o[k] = v end end
    return Layout.Build(o)
end

-- vue catégories : ordre du contrat, place libre groupée par type de sac
local p = build("categories")
local keys = {}
for i, s in ipairs(p.sections) do keys[i] = s.key end
eq(table.concat(keys, ","), "equipment,consumable,misc,junk,free", "ordre des sections")
eq(#p.sections[1].ids, 2, "deux objets d'équipement")
eq(p.sections[1].ids[1], Layout.Id(0, 1), "ordre physique dans la catégorie")
eq(p.sections[1].ids[2], Layout.Id(1, 2), "ordre physique dans la catégorie (2)")
local free = p.sections[5]
eq(#free.ids, 2, "un bouton de place libre par type (normal + carquois)")
eq(free.kinds[1], "normal", "normal d'abord"); eq(free.counts[1], 3, "3 places libres normales")
eq(free.ids[1], Layout.Id(0, 2), "le bouton libre est un VRAI emplacement vide (le premier)")
eq(free.kinds[2], "quiver"); eq(free.counts[2], 1); eq(free.ids[2], Layout.Id(2, 1))
eq(free.count, 4, "total des places libres")

-- incrémental : un empilement (même liste) ne change pas le plan
local p2 = build("categories")
assert(Layout.Same(p, p2), "plans identiques")
BAGS[0].slots[1].count = 5
assert(Layout.Same(p, build("categories")), "le nombre d'un objet ne change pas la mise en page")
-- une place libre de moins (mais le premier vide ne bouge pas) : même mise en page, seul ×N change
BAGS[1].slots[3] = item(15, "equipment")
local p3 = build("categories")
assert(not Layout.Same(p, p3), "un nouvel objet change la mise en page")
eq(p3.sections[5].counts[1], 2, "×2 après le butin")
reset()

-- catégorie repliée : en-tête seul, compteur gardé
local pc = build("categories", { collapsed = { equipment = true } })
eq(pc.sections[1].collapsed, true); eq(#pc.sections[1].ids, 0); eq(pc.sections[1].count, 2)
assert(not Layout.Same(p, pc), "replier change la mise en page")

-- clé inconnue -> Divers
BAGS[0].slots[2] = item(16, "zorglub")
local pu = build("categories")
local misc
for _, s in ipairs(pu.sections) do if s.key == "misc" then misc = s end end
eq(#misc.ids, 2, "clé inconnue rangée dans Divers")
reset()

-- « Nouveaux » collant : un objet vu nouveau reste dans Nouveaux tant que la fenêtre est ouverte
local sticky = {}
BAGS[1].slots[1].cat = "new"
local pn = build("categories", { sticky = sticky })
eq(pn.sections[1].key, "new")
BAGS[1].slots[1].cat = "consumable"                   -- survol : le jeu retire la marque « nouveau »
local pn2 = build("categories", { sticky = sticky })
eq(pn2.sections[1].key, "new", "pas de saut : reste dans Nouveaux")
assert(Layout.Same(pn, pn2), "aucune remise en page")
BAGS[1].slots[1] = item(99, "consumable")             -- un AUTRE objet arrive dans la même place : pas collant
local pn3 = build("categories", { sticky = sticky })
eq(pn3.sections[1].key, "equipment", "autre objet : catégorie normale")
-- fenêtre fermée (sticky vidé) : retour à la normale
reset()

-- vue sac unique : sacs ordinaires ensemble, sac spécial séparé avec son icône
local ps = build("single")
eq(#ps.sections, 2, "deux sections")
eq(ps.sections[1].header, false); eq(#ps.sections[1].ids, 7, "4 + 3 places")
eq(ps.sections[2].special, true); eq(ps.sections[2].icon, 2); eq(ps.sections[2].label, "Carquois en cuir")
eq(#ps.sections[2].ids, 2)
assert(not Layout.Same(p, ps), "changer de vue remet en page")
-- en sac unique, les vides sont visibles et la liste ne dépend pas du contenu
BAGS[0].slots[2] = item(20, "misc")
assert(Layout.Same(ps, build("single")), "sac unique : un butin ne remet jamais en page")
reset()

-- sac de taille 0 / absent : ignoré sans erreur
BAGS[3] = { size = 0, kind = "bag", slots = {} }
local pz = Layout.Build({ view = "categories", bags = { 0, 1, 2, 3, 4 }, getBag = getBag, categorize = categorize, categories = CATS })
assert(pz.sections[1], "plan construit malgré les sacs vides/absents")
BAGS[3] = nil

-- positions
local pp = build("categories")
local w, h = Layout.Place(pp, { columns = 3, size = 37, spacing = 2, header = 18, gap = 6 })
eq(w, 3 * 39 - 2, "largeur")
local s1 = pp.sections[1]
eq(s1.y, 0); eq(s1.top, 18); eq(s1.x[1], 0); eq(s1.yy[1], 18); eq(s1.x[2], 39)
local s2 = pp.sections[2]
eq(s2.y, 18 + 37 + 6, "section suivante sous la grille + écart")
-- 4 objets sur 3 colonnes : 2 lignes
local big = { view = "single", sections = { { key = "bags", header = false, ids = { 1, 2, 3, 4 } } } }
local _, hb = Layout.Place(big, { columns = 3, size = 37, spacing = 2 })
eq(hb, 39 + 37, "deux lignes")
eq(big.sections[1].x[4], 0); eq(big.sections[1].yy[4], 39)
-- section repliée : hauteur d'en-tête seule
local pf = build("categories", { collapsed = { equipment = true } })
Layout.Place(pf, { columns = 3, size = 37, spacing = 2, header = 18, gap = 6 })
eq(pf.sections[1].h, 18, "repliée = en-tête seul")

-- pas de saut sous la souris
assert(not Layout.ShouldDefer(false, true, 10, 9.9), "non survolée : jamais reporté")
assert(Layout.ShouldDefer(true, true, 10, nil), "objet au curseur : reporté")
assert(Layout.ShouldDefer(true, false, 10, 9.8), "clic récent : reporté")
assert(not Layout.ShouldDefer(true, false, 10, 9.5), "clic ancien : pas reporté")
assert(not Layout.ShouldDefer(true, false, 10, nil), "survol seul : pas reporté")

-- Shown
local sh = Layout.Shown(p)
assert(sh[Layout.Id(0, 1)] and sh[Layout.Id(0, 2)] and not sh[Layout.Id(0, 4)], "Shown : objets + boutons libres seulement")

-- FreeKind
eq(Layout.FreeKind("backpack"), "normal"); eq(Layout.FreeKind("bank"), "normal"); eq(Layout.FreeKind("soul"), "soul")
eq(Layout.FreeKind(nil), "normal")

-- performance : 600 emplacements (banque pleine) construits et comparés vite
BAGS = {}
local bags = {}
for b = 6, 11 do
    bags[#bags + 1] = b
    local slots = {}
    for s = 1, 98 do slots[s] = (s % 7 == 0) and false or item(s, CATS[(s % 5) + 1].key) end
    BAGS[b] = { size = 98, kind = "bank", icon = 1, slots = slots }
end
local t0 = os.clock()
local last
for _ = 1, 200 do
    local np = Layout.Build({ view = "categories", bags = bags, getBag = getBag, categorize = categorize, categories = CATS })
    if last then assert(Layout.Same(last, np)) end
    Layout.Place(np, { columns = 14 })
    last = np
end
local per = (os.clock() - t0) / 200 * 1000
assert(per < 5, ("plan de 588 places trop lent : %.2f ms"):format(per))
