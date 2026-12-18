-- Bag Rat : prépare la maquette « après » à partir de la VRAIE mise en page (Layout.Build/Place) dans le simulateur.
-- Renvoie une table { width, height, sections = {...}, items = {...}, free, total, money } lue par render.py.
local S = Sim()
-- quelques objets de plus pour un sac « réaliste » de niveau 60
local more = {
    [13446] = { "Potion de soins majeure", 1, 55, 0, 1, "", 5, 1000, 0, "Consommable", "Potion", 134833 },
    [13444] = { "Potion de mana majeure", 1, 59, 0, 1, "", 5, 1200, 0, "Consommable", "Potion", 134854 },
    [8766]  = { "Rosée de miel", 1, 55, 0, 5, "", 20, 200, 0, "Consommable", "Boisson", 132815 },
    [14047] = { "Étoffe runique", 1, 50, 7, 5, "", 20, 400, 0, "Artisanat", "Tissu", 132903 },
    [14342] = { "Fil de lune", 3, 50, 7, 5, "", 10, 2000, 0, "Artisanat", "Tissu", 132907 },
    [12360] = { "Barre d'arcanite", 3, 60, 7, 7, "", 20, 5000, 0, "Artisanat", "Métal et pierre", 134459 },
    [16914] = { "Heaume de Netherwind", 4, 76, 4, 1, "INVTYPE_HEAD", 1, 25000, 0, "Armure", "Tissu", 133076 },
    [18820] = { "Talisman de pouvoir éphémère", 4, 71, 4, 0, "INVTYPE_TRINKET", 1, 12000, 0, "Armure", "Divers", 134153 },
    [13001] = { "Anneau de maître", 3, 60, 4, 0, "INVTYPE_FINGER", 1, 9000, 0, "Armure", "Divers", 133353 },
    [19347] = { "Griffe du chromatique", 4, 77, 2, 15, "INVTYPE_WEAPON", 1, 80000, 0, "Arme", "Dague", 135660 },
    [20741] = { "Lettre du commandant", 1, 1, 12, 0, "", 1, 0, 0, "Quête", "Quête", 133471 },
    [4338]  = { "Étoffe de mageweave", 1, 40, 7, 5, "", 20, 250, 0, "Artisanat", "Tissu", 132892 },
    [4306]  = { "Étoffe de soie", 1, 30, 7, 5, "", 20, 150, 0, "Artisanat", "Tissu", 132905 },
    [11178] = { "Grand éclat radieux", 3, 55, 7, 12, "", 20, 0, 64, "Artisanat", "Enchantement", 132878 },
    [5784]  = { "Os jaunis", 0, 1, 15, 0, "", 10, 45, 0, "Divers", "Camelote", 133718 },
    [11407] = { "Peau de lynx déchirée", 0, 1, 15, 0, "", 10, 66, 0, "Divers", "Camelote", 134366 },
    [3017]  = { "Croc de loup", 0, 1, 15, 0, "", 10, 25, 0, "Divers", "Camelote", 133723 },
    [21841] = { "Sac de tisse-net", 3, 70, 1, 0, "INVTYPE_BAG", 1, 3000, 0, "Conteneur", "Sac", 133647 },
    [7146]  = { "Clé de Scarlatine", 1, 40, 13, 0, "", 1, 0, 256, "Clé", "Clé", 134241 },
    [17031] = { "Rune de téléportation", 1, 20, 15, 0, "", 20, 250, 0, "Divers", "Composant", 134419 },
}
for k, v in pairs(more) do S.items[k] = v end
S:Setup({ empty = true })
local function put(bag, slot, id, n, x) S:Put(bag, slot, id, n or 1, x) end
put(0, 1, 6948); put(0, 2, 13446, 5); put(0, 3, 13444, 4); put(0, 4, 8766, 20); put(0, 5, 8766, 13)
put(0, 6, 17031, 15); put(0, 7, 20741, 1, { quest = true }); put(0, 8, 5784, 4)
put(1, 1, 16914, 1, { bound = true, new = true }); put(1, 2, 18820, 1, { bound = true }); put(1, 3, 13001); put(1, 4, 19347, 1, { new = true })
put(1, 5, 6070); put(1, 6, 14047, 20); put(1, 7, 14047, 20); put(1, 8, 14047, 12); put(1, 9, 14342, 3)
put(2, 1, 12360, 4); put(2, 2, 4338, 20); put(2, 3, 4306, 17); put(2, 4, 11178, 6); put(2, 5, 11407, 3); put(2, 6, 3017, 6)
put(2, 7, 2447, 14); put(2, 8, 765, 9); put(2, 9, 2140); put(2, 10, 7146)
put(3, 1, 118, 2); put(3, 2, 4540, 20); put(4, 1, 21841); put(4, 2, 3300, 2)
put(5, 1, 2589, 20); put(5, 2, 2770, 11); put(5, 3, 10940, 8)
S.money = 5055741
local ns = S:LoadAddon()
S:Login()
local BR = ns.BR
BR.Locks:Toggle(0, 1, false)        -- pierre de foyer verrouillée
BR.Locks:Toggle(1, 2, false)        -- bijou verrouillé
ToggleAllBags(); S:Advance(0.3)
S:AssertNoErrors("maquette")
local view = MOCK_VIEW or "categories"
local L = ns.L
local plan = ns.BR.UI and ns.Layout or nil
local Layout = (BR.Layout or ns.Layout)
assert(Layout and Layout.Build, "Layout introuvable (BR.Layout / ns.Layout)")
local plan = Layout.Build({
    view = view, bags = BR:InventoryBags(),
    getBag = function(b) return BR.Data:GetBag(b) end,
    categorize = function(r) return BR.Categories:Get(r) end,
    categories = BR.Categories.list, collapsed = {},
})
local cols = BagRatDB.settings.columns or 10
local w, h = Layout.Place(plan, { columns = cols, size = 37, spacing = 4, header = 20, gap = 8 })
local out = { width = w, height = h, sections = {}, money = S.money }
local search = MOCK_SEARCH and BR.Search:Compile(MOCK_SEARCH)
for _, sec in ipairs(plan.sections) do
    local s = { label = sec.labelIsKey and L[sec.label] or sec.label, header = sec.header, count = sec.count, y = sec.y,
                special = sec.special, buttons = {} }
    for i, id in ipairs(sec.ids) do
        local bag, slot = Layout.Split(id)
        local r = BR.Data:GetItem(bag, slot)
        local b = { x = sec.x[i], y = sec.yy[i], bag = bag, slot = slot }
        if r then
            b.name, b.quality, b.count, b.icon = r.name, r.quality, r.count, r.icon
            b.junk, b.new, b.quest = r.isJunk, r.isNew, r.isQuest
            b.locked = BR.Locks:IsLocked(bag, slot, r.itemID)
            b.match = (not search) or search(r)
            b.classID = r.classID
        else
            b.free = sec.counts and sec.counts[i]
            b.kind = sec.kinds and sec.kinds[i]
        end
        s.buttons[#s.buttons + 1] = b
    end
    out.sections[#out.sections + 1] = s
end
local free, total = BR.Data:FreeSpace(BR:InventoryBags())
out.free, out.total = free, total
-- sacs tels que Blizzard les montre (pour la maquette « avant »)
out.bags = {}
for _, bag in ipairs(BR:InventoryBags()) do
    local info = BR.Data:GetBag(bag)
    local bb = { bag = bag, size = info.size, kind = info.kind, slots = {} }
    for s2 = 1, info.size do
        local r = info.slots[s2]
        bb.slots[s2] = r and { quality = r.quality, count = r.count, name = r.name, junk = r.isJunk, classID = r.classID } or false
    end
    out.bags[#out.bags + 1] = bb
end
return out
