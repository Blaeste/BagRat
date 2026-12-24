-- Bag Rat : tests du planificateur de tri (pur). Le simulateur ci-dessous imite le JEU, pas le planificateur :
-- prendre A puis poser sur B = déplacer (B vide), fusionner (même objet, B incomplet), échanger sinon ;
-- le jeu REFUSE de poser un objet incompatible dans un sac spécial (le test échoue alors).
local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
ns.BR = {}
LoadAddonFile("Sort.lua", ns)
local Sort = ns.BR.Sort
assert(Sort and Sort.Plan, "BR.Sort:Plan manquant")

-- générateur pseudo-aléatoire maison : mêmes tirages partout
local seed = 12345
local function rnd(a, b)
    seed = (seed * 1103515245 + 12345) % 2147483648
    return a + (seed % (b - a + 1))
end

local function band(a, b)
    local r, p = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return r
end
local function compatible(it, fam) return fam == 0 or band(it.itemFamily or 0, fam) ~= 0 end

-- catalogue : id -> modèle
local CAT = {
    [100] = { key = Sort.MakeKey(2, 7, 3, 20, "Epee"), maxStack = 1, itemFamily = 0 },
    [101] = { key = Sort.MakeKey(4, 2, 2, 15, "Bottes"), maxStack = 1, itemFamily = 0 },
    [102] = { key = Sort.MakeKey(0, 5, 1, 5, "Pain"), maxStack = 20, itemFamily = 0 },
    [103] = { key = Sort.MakeKey(0, 5, 1, 5, "Eau"), maxStack = 20, itemFamily = 0 },
    [104] = { key = Sort.MakeKey(7, 9, 1, 1, "Peacebloom"), maxStack = 20, itemFamily = 32 },  -- herbe
    [105] = { key = Sort.MakeKey(6, 2, 1, 5, "Fleche"), maxStack = 200, itemFamily = 1 },      -- flèche
    [106] = { key = Sort.MakeKey(15, 0, 1, 1, "Fragment d'ame"), maxStack = 1, itemFamily = 4 },
    [107] = { key = Sort.MakeKey(1, 2, 1, 10, "Carquois range"), maxStack = 1, itemFamily = 0 }, -- sac rangé : PAS 1
    [108] = { key = Sort.MakeKey(15, 0, 0, 1, "Os casse"), maxStack = 5, itemFamily = 0 },
    [109] = { key = Sort.MakeKey(6, 3, 1, 5, "Balle"), maxStack = 200, itemFamily = 2 },       -- munition (giberne)
}

local function Item(id, count)
    local c = CAT[id]
    return { itemID = id, count = count or c.maxStack, maxStack = c.maxStack, itemFamily = c.itemFamily, key = c.key }
end

-- bags = { {bag=, size=, family=} } ; content = { ["bag:slot"] = item } ; locks = { ["bag:slot"] = true }
local function Build(bags, content, locks)
    local snap = {}
    for _, b in ipairs(bags) do
        for s = 1, b.size do
            local e = { bag = b.bag, slot = s, family = b.family or 0 }
            local it = content[b.bag .. ":" .. s]
            if it then
                for k, v in pairs(it) do e[k] = v end
            end
            e.locked = locks and locks[b.bag .. ":" .. s] or false
            snap[#snap + 1] = e
        end
    end
    return snap
end

local function Copy(snap)
    local c = {}
    for i, e in ipairs(snap) do
        local d = {}
        for k, v in pairs(e) do d[k] = v end
        c[i] = d
    end
    return c
end

local function Index(snap)
    local idx = {}
    for i, e in ipairs(snap) do idx[e.bag .. ":" .. e.slot] = i end
    return idx
end

local function Clear(e) e.itemID, e.count, e.maxStack, e.itemFamily, e.key = nil, nil, nil, nil, nil end
local function Put(e, it) e.itemID, e.count, e.maxStack, e.itemFamily, e.key = it.itemID, it.count, it.maxStack, it.itemFamily, it.key end
local function Take(e)
    if not e.itemID then return nil end
    return { itemID = e.itemID, count = e.count, maxStack = e.maxStack, itemFamily = e.itemFamily, key = e.key }
end

-- applique les mouvements comme le ferait le jeu
local function Apply(snap, moves)
    local st = Copy(snap)
    local idx = Index(st)
    for n, m in ipairs(moves) do
        local a, b = st[idx[m.fromBag .. ":" .. m.fromSlot]], st[idx[m.toBag .. ":" .. m.toSlot]]
        assert(a and b, "mouvement vers un emplacement inconnu")
        assert(not a.locked and not b.locked, "mouvement " .. n .. " touche un verrou")
        local src, dst = Take(a), Take(b)
        assert(src, "mouvement " .. n .. " : source vide (le curseur prendrait la cible)")
        if not dst then
            assert(compatible(src, b.family), "mouvement " .. n .. " : objet incompatible posé dans un sac spécial")
            Put(b, src); Clear(a)
        elseif dst.itemID == src.itemID and dst.count < dst.maxStack then
            local give = math.min(src.count, dst.maxStack - dst.count)
            dst.count = dst.count + give
            src.count = src.count - give
            Put(b, dst)
            if src.count == 0 then Clear(a) else Put(a, src) end
        else
            assert(compatible(src, b.family), "mouvement " .. n .. " : objet incompatible posé dans un sac spécial")
            assert(compatible(dst, a.family), "mouvement " .. n .. " : l'objet échangé ne peut pas aller dans la source")
            Put(b, src); Put(a, dst)
        end
    end
    return st
end

local function Before(a, b)
    if a.key ~= b.key then return a.key < b.key end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    return a.count >= b.count
end

-- vérifie qu'un état est rangé et cohérent avec l'état de départ
local function Check(label, before, after)
    local tot0, tot1 = {}, {}
    for i, e in ipairs(before) do
        if e.itemID then tot0[e.itemID] = (tot0[e.itemID] or 0) + e.count end
        local f = after[i]
        if f.itemID then tot1[f.itemID] = (tot1[f.itemID] or 0) + f.count end
        if e.locked then
            assert(e.itemID == f.itemID and e.count == f.count, label .. " : un emplacement verrouillé a changé")
        end
        if f.itemID then assert(compatible(f, f.family), label .. " : objet incompatible dans un sac spécial") end
    end
    for id, c in pairs(tot0) do assert(tot1[id] == c, label .. " : quantité perdue pour l'objet " .. id) end
    for id, c in pairs(tot1) do assert(tot0[id] == c, label .. " : quantité apparue pour l'objet " .. id) end
    -- une seule pile partielle par objet (hors verrous)
    local partial = {}
    for _, f in ipairs(after) do
        if f.itemID and not f.locked and f.count < f.maxStack then
            assert(not partial[f.itemID], label .. " : deux piles partielles de " .. f.itemID)
            partial[f.itemID] = true
        end
    end
    -- sacs normaux : objets dans l'ordre, places libres à la fin
    local prev, gap
    for _, f in ipairs(after) do
        if not f.locked and f.family == 0 then
            if f.itemID then
                assert(not gap, label .. " : place libre avant un objet dans les sacs normaux")
                if prev then assert(Before(prev, f), label .. " : ordre faux (" .. prev.itemID .. " avant " .. f.itemID .. ")") end
                prev = f
            else
                gap = true
            end
        end
    end
    -- sacs spéciaux remplis d'abord : aucun objet compatible ne reste dehors s'il y a de la place dedans
    for _, sp in ipairs(after) do
        if sp.family ~= 0 and not sp.locked and not sp.itemID then
            for _, f in ipairs(after) do
                if f.itemID and not f.locked and f.family == 0 and f.itemFamily ~= 0 and compatible(f, sp.family) then
                    error(label .. " : " .. f.itemID .. " devrait être dans le sac spécial " .. sp.bag)
                end
            end
        end
    end
    -- convergence : replanifier un état trié = 0 mouvement
    local again = Sort:Plan(after)
    assert(#again == 0, label .. " : replanifier l'état trié donne " .. #again .. " mouvement(s)")
end

local function Run(label, snap, maxMoves)
    local moves, stuck = Sort:Plan(snap)
    assert(stuck == 0, label .. " : " .. stuck .. " objet(s) impossible(s) à placer")
    local after = Apply(snap, moves)
    Check(label, snap, after)
    if maxMoves then assert(#moves <= maxMoves, label .. " : trop de mouvements (" .. #moves .. ")") end
    return moves, after
end

---------------------------------------------------------------------------
-- 1. Convergence sur un cas simple
---------------------------------------------------------------------------
do
    local bags = { { bag = 0, size = 8 } }
    local snap = Build(bags, {
        ["0:1"] = Item(103), ["0:3"] = Item(100), ["0:4"] = Item(102), ["0:8"] = Item(101),
    })
    local moves, after = Run("simple", snap)
    assert(#moves > 0, "simple : il fallait bouger")
    assert(#Sort:Plan(after) == 0)
    -- et un sac vide ou déjà rangé ne bouge pas
    assert(#Sort:Plan(Build(bags, {})) == 0, "sac vide : 0 mouvement")
end

---------------------------------------------------------------------------
-- 2. Verrous : rien ne sort, rien n'entre
---------------------------------------------------------------------------
do
    local bags = { { bag = 0, size = 6 }, { bag = 1, size = 4 } }
    local snap = Build(bags, {
        ["0:1"] = Item(108, 3), ["0:2"] = Item(100), ["0:4"] = Item(102, 5), ["1:2"] = Item(102, 7), ["1:4"] = Item(101),
    }, { ["0:1"] = true, ["0:3"] = true, ["1:2"] = true })
    local moves = Run("verrous", snap)
    for _, m in ipairs(moves) do
        for _, k in ipairs({ m.fromBag .. ":" .. m.fromSlot, m.toBag .. ":" .. m.toSlot }) do
            assert(k ~= "0:1" and k ~= "0:3" and k ~= "1:2", "verrous : mouvement sur " .. k)
        end
    end
    -- la pile verrouillée de pain (7) ne reçoit pas la pile libre (5)
end

---------------------------------------------------------------------------
-- 3. Carquois plein + flèches en trop (le tri sans fin de Bagnon)
---------------------------------------------------------------------------
do
    local bags = { { bag = 0, size = 10 }, { bag = 1, size = 3, family = 1 } }
    local snap = Build(bags, {
        ["1:1"] = Item(105), ["1:2"] = Item(105), ["1:3"] = Item(105, 150),
        ["0:1"] = Item(105, 120), ["0:2"] = Item(105), ["0:5"] = Item(107), ["0:6"] = Item(102), ["0:9"] = Item(105, 30),
    })
    local moves, after = Run("carquois", snap)
    -- carquois : trois piles pleines de flèches ; le reste dehors, le carquois rangé n'y entre jamais
    for s = 1, 3 do
        local e = after[10 + s]
        assert(e.itemID == 105 and e.count == 200, "carquois : la place " .. s .. " devrait avoir 200 flèches")
    end
    -- rejouer sur l'état trié : rien (pas de va-et-vient)
    assert(#Sort:Plan(after) == 0)
    -- même cas, carquois vide au départ : les flèches y entrent, pas la balle ni le carquois rangé
    local snap2 = Build(bags, { ["0:1"] = Item(109), ["0:2"] = Item(107), ["0:3"] = Item(105, 50), ["0:4"] = Item(100) })
    local _, after2 = Run("carquois vide", snap2)
    assert(after2[11].itemID == 105, "les flèches vont dans le carquois")
    assert(not after2[12].itemID and not after2[13].itemID, "rien d'autre dans le carquois")
end

---------------------------------------------------------------------------
-- 4. Piles partielles fusionnées
---------------------------------------------------------------------------
do
    local bags = { { bag = 0, size = 8 } }
    local snap = Build(bags, {
        ["0:2"] = Item(102, 7), ["0:4"] = Item(102, 7), ["0:6"] = Item(102, 7), ["0:7"] = Item(103, 1), ["0:8"] = Item(103, 19),
    })
    local _, after = Run("piles", snap)
    local piles = {}
    for _, e in ipairs(after) do if e.itemID then piles[#piles + 1] = e.itemID .. "x" .. e.count end end
    assert(table.concat(piles, ",") == "103x20,102x20,102x1", "piles : " .. table.concat(piles, ","))
end

---------------------------------------------------------------------------
-- 5. Sac d'âmes (et sac d'herbes) : seuls les ayants droit y entrent
---------------------------------------------------------------------------
do
    local bags = { { bag = 0, size = 6 }, { bag = 1, size = 4, family = 4 }, { bag = 2, size = 3, family = 32 } }
    local snap = Build(bags, {
        ["0:1"] = Item(106), ["0:2"] = Item(100), ["0:3"] = Item(106), ["0:4"] = Item(104, 4),
        ["1:2"] = Item(106), ["0:6"] = Item(106), ["0:5"] = Item(106), ["2:3"] = Item(104, 20),
    })
    local _, after = Run("sac d'âmes", snap)
    local shards = 0
    for i = 7, 10 do if after[i].itemID == 106 then shards = shards + 1 end end
    assert(shards == 4, "sac d'âmes plein de fragments")
    for i = 1, 6 do
        local e = after[i]
        assert(e.itemID ~= 104, "les herbes vont dans le sac d'herbes")
    end
end

---------------------------------------------------------------------------
-- 6. États aléatoires : 200 tirages, graine fixe
---------------------------------------------------------------------------
do
    local ids = { 100, 101, 102, 103, 104, 105, 106, 107, 108, 109 }
    local FAM = { 1, 4, 32, 2, 3 }   -- 3 = flèches + balles : force les détours
    local worst = 0
    for draw = 1, 200 do
        local bags = { { bag = 0, size = rnd(4, 16) } }
        for b = 1, rnd(0, 3) do bags[#bags + 1] = { bag = b, size = rnd(1, 12) } end
        if rnd(0, 1) == 1 then bags[#bags + 1] = { bag = #bags, size = rnd(1, 6), family = FAM[rnd(1, #FAM)] } end
        if rnd(0, 2) == 0 then bags[#bags + 1] = { bag = #bags, size = rnd(1, 6), family = FAM[rnd(1, #FAM)] } end
        local content, locks = {}, {}
        for _, b in ipairs(bags) do
            for s = 1, b.size do
                if rnd(1, 100) <= 70 then
                    local id = ids[rnd(1, #ids)]
                    local it = Item(id, rnd(1, CAT[id].maxStack))
                    if rnd(1, 3) == 1 then it.count = it.maxStack end
                    if compatible(it, b.family or 0) then content[b.bag .. ":" .. s] = it end
                end
                if rnd(1, 100) <= 8 then locks[b.bag .. ":" .. s] = true end
            end
        end
        local snap = Build(bags, content, locks)
        local ok, err = pcall(Run, "tirage " .. draw, snap, 2 * #snap)
        if not ok then error(err, 0) end
        local moves = Sort:Plan(snap)
        if #moves > worst then worst = #moves end
        -- inverse : même garanties sauf l'ordre (vérifié par la convergence)
        local rmoves, rstuck = Sort:Plan(snap, { reverse = true })
        assert(rstuck == 0, "inverse " .. draw .. " : objet bloqué")
        local rafter = Apply(snap, rmoves)
        assert(#Sort:Plan(rafter, { reverse = true }) == 0, "inverse " .. draw .. " : ne converge pas")
    end
    print(string.format("      200 tirages OK (pire cas : %d mouvements)", worst))
end

---------------------------------------------------------------------------
-- 7. Exécuteur contre un faux jeu : curseur, emplacements « en cours » d'un tour, refus des sacs spéciaux
---------------------------------------------------------------------------
do
    local GAME = {}
    local cursor, combat, clock = nil, false, 0
    local busy = {}                                        -- emplacements verrouillés jusqu'au prochain tour
    local INFO = {
        [102] = { "Pain", 1, 5, 20, 0, 0 }, [103] = { "Eau", 1, 5, 20, 0, 0 }, [100] = { "Epee", 3, 20, 1, 2, 7 },
        [105] = { "Fleche", 1, 5, 200, 6, 2 }, [107] = { "Carquois", 1, 10, 1, 1, 2 },
    }
    local FAMILY = { [105] = 1, [107] = 1 }                -- le jeu dit « 1 » pour un carquois rangé : piège !
    local function Slot(b, s) return GAME[b].slots[s] end
    C_Container = {
        GetContainerNumSlots = function(b) return GAME[b] and GAME[b].size or 0 end,
        GetContainerNumFreeSlots = function(b) return 0, GAME[b].family end,
        GetContainerItemInfo = function(b, s)
            local it = Slot(b, s)
            if not it then return nil end
            return { itemID = it.id, stackCount = it.n, quality = INFO[it.id][2], isLocked = busy[b .. ":" .. s] or false }
        end,
        PickupContainerItem = function(b, s)
            if not cursor then
                if Slot(b, s) then cursor = { b = b, s = s } end
                return
            end
            local a, src, dst = cursor, Slot(cursor.b, cursor.s), Slot(b, s)
            local function ok(it, bag) return GAME[bag].family == 0 or (FAMILY[it.id] and INFO[it.id][5] ~= 1) end
            if not ok(src, b) or (dst and dst.id ~= src.id and not ok(dst, a.b)) then return end   -- refus : le curseur garde l'objet
            if dst and dst.id == src.id and dst.n < INFO[dst.id][4] then
                local give = math.min(src.n, INFO[dst.id][4] - dst.n)
                dst.n, src.n = dst.n + give, src.n - give
                if src.n == 0 then GAME[a.b].slots[a.s] = nil end
            else
                GAME[b].slots[s], GAME[a.b].slots[a.s] = src, dst
            end
            busy[b .. ":" .. s], busy[a.b .. ":" .. a.s] = true, true
            cursor = nil
        end,
    }
    C_Item = {
        GetItemInfo = function(id)
            local i = INFO[id]
            return i[1], nil, i[2], i[3], 1, "", "", i[4], "", 0, 1, i[5], i[6]
        end,
        GetItemFamily = function(id) return FAMILY[id] or 0 end,
    }
    GetCursorInfo = function() return cursor and "item" or nil end
    ClearCursor = function() cursor = nil end
    InCombatLockdown = function() return combat end
    GetTime = function() return clock end
    local frames = {}
    CreateFrame = function()
        local f = { scripts = {} }
        function f:SetScript(k, fn) self.scripts[k] = fn end
        frames[#frames + 1] = f
        return f
    end

    local said = {}
    local ens = { L = ns.L, BR = {} }
    local BR = ens.BR
    BR.Print = function(m) said[#said + 1] = m end
    BR.InventoryBags = function() return { 0, 1 } end
    BR.db = { settings = { sortMode = "addon" } }
    BR.char = { lockedSlots = {}, lockedItems = {} }
    LoadAddonFile("Guild.lua", ens)
    LoadAddonFile("Locks.lua", ens)
    LoadAddonFile("Sort.lua", ens)
    local runner = frames[#frames]

    local function Setup()
        GAME[0] = { size = 6, family = 0, slots = {
            [1] = { id = 105, n = 50 }, [2] = { id = 102, n = 5 }, [3] = { id = 107, n = 1 },
            [4] = { id = 103, n = 20 }, [5] = { id = 102, n = 12 }, [6] = { id = 100, n = 1 } } }
        GAME[1] = { size = 2, family = 1, slots = { [2] = { id = 105, n = 200 } } }
        cursor, combat, busy, said = nil, false, {}, {}
    end
    local function Pump(limit)
        for _ = 1, limit or 2000 do
            if not BR.Sort:IsRunning() then return end
            busy = {}                                      -- le serveur libère les emplacements entre deux tours
            clock = clock + 0.05
            local fn = runner.scripts.OnUpdate
            if fn then fn(runner, 0.05) end
        end
    end

    Setup()
    BR.char.lockedSlots["0:6"] = true                      -- l'épée ne bouge pas
    BR.Sort:Start("inventory")
    assert(BR.Sort:IsRunning(), "exécuteur : n'a pas démarré")
    Pump()
    assert(not BR.Sort:IsRunning(), "exécuteur : ne s'arrête pas")
    assert(said[#said]:find("Rangé"), "exécuteur : message de fin attendu, reçu : " .. tostring(said[#said]))
    assert(cursor == nil, "exécuteur : curseur pas vidé")
    assert(GAME[0].slots[6].id == 100, "exécuteur : l'épée verrouillée a bougé")
    assert(GAME[1].slots[1].id == 105 and GAME[1].slots[2].id == 105, "exécuteur : flèches pas dans le carquois")
    local snap = BR.Sort:Snapshot({ 0, 1 })
    assert(#BR.Sort:Plan(snap) == 0, "exécuteur : l'état final n'est pas trié")
    for _, e in ipairs(snap) do
        if e.itemID == 107 then assert(e.bag == 0, "le carquois rangé est entré dans le carquois") end
    end

    -- combat pendant le tri : arrêt net, curseur vidé
    Setup()
    BR.Sort:Start("inventory")
    local fn = runner.scripts.OnUpdate
    fn(runner, 0.05)
    combat = true
    busy = {}
    fn(runner, 0.05)
    assert(not BR.Sort:IsRunning(), "combat : le tri continue")
    assert(said[#said]:find("combat"), "combat : message attendu")
    assert(cursor == nil)

    -- refus si le curseur tient déjà un objet ; refus en combat
    Setup()
    cursor = { b = 0, s = 4 }
    BR.Sort:Start("inventory")
    assert(not BR.Sort:IsRunning(), "curseur plein : ne doit pas démarrer")
    cursor, combat = nil, true
    BR.Sort:Start("inventory")
    assert(not BR.Sort:IsRunning(), "combat : ne doit pas démarrer")

    -- mode serveur sans verrou : tri serveur, un clic = un appel, anti-rebond 3 s
    Setup()
    BR.char.lockedSlots = {}
    BR.db.settings.sortMode = "server"
    local calls = 0
    C_Container.SortBags = function() calls = calls + 1 end
    BR.Sort:Run("inventory")
    BR.Sort:Run("inventory")
    assert(calls == 1, "anti-rebond : " .. calls .. " appels")
    clock = clock + 3.1
    BR.Sort:Run("inventory")
    assert(calls == 2, "après 3 s, nouvel appel permis")
    -- serveur avec un verrou : tri Bag Rat, jamais le serveur
    BR.char.lockedSlots["0:2"] = true
    clock = clock + 5
    BR.Sort:Run("inventory")
    assert(calls == 2 and BR.Sort:IsRunning(), "serveur + verrou : doit utiliser le tri Bag Rat")
    Pump()
    assert(GAME[0].slots[2].id == 102 and GAME[0].slots[2].n == 5, "serveur + verrou : la pile verrouillée a changé")
end

---------------------------------------------------------------------------
-- 8. Sac de composants (sac 5) : rangé avec le reste, option pour le laisser tranquille, refus du jeu retenus
---------------------------------------------------------------------------
do
    local GAME, cursor, busy, clock, silent = {}, nil, {}, 0, false
    -- [id] = nom, classe, sous-classe, pile, composant selon le jeu, accepté par le sac 5
    local INFO = {
        [201] = { "Lin", 7, 5, 20, true, true }, [202] = { "Herbe", 7, 9, 20, true, true },
        [203] = { "Pioche", 7, 11, 1, false, false }, [204] = { "Pain", 0, 5, 20, false, false },
        [205] = { "Bizarre", 7, 1, 20, true, false },      -- le jeu dit « composant », mais le sac n'en veut pas
        [206] = { "Discret", 7, 2, 20, false, true },      -- l'inverse : déjà dans le sac sans être annoncé
    }
    Enum = { BagIndex = { ReagentBag = 5 } }
    C_Container = {
        GetContainerNumSlots = function(b) return GAME[b] and GAME[b].size or 0 end,
        GetContainerNumFreeSlots = function() return 0, 0 end,
        GetContainerItemInfo = function(b, s)
            local it = GAME[b].slots[s]
            return it and { itemID = it.id, stackCount = it.n, quality = 1, isLocked = busy[b .. ":" .. s] or false } or nil
        end,
        PickupContainerItem = function(b, s)
            if not cursor then if GAME[b].slots[s] then cursor = { b = b, s = s } end return end
            local a, src, dst = cursor, GAME[cursor.b].slots[cursor.s], GAME[b].slots[s]
            local function ok(it, bag) return bag ~= 5 or INFO[it.id][6] end
            if not ok(src, b) or (dst and dst.id ~= src.id and not ok(dst, a.b)) then
                if silent then cursor = nil end             -- refus muet : tout revient en place, rien ne le dit
                return
            end
            if dst and dst.id == src.id and dst.n < INFO[dst.id][4] then
                local give = math.min(src.n, INFO[dst.id][4] - dst.n)
                dst.n, src.n = dst.n + give, src.n - give
                if src.n == 0 then GAME[a.b].slots[a.s] = nil end
            else
                GAME[b].slots[s], GAME[a.b].slots[a.s] = src, dst
            end
            busy[b .. ":" .. s], busy[a.b .. ":" .. a.s] = true, true
            cursor = nil
        end,
    }
    C_Item = {
        GetItemInfo = function(id)
            local i = INFO[id]
            return i[1], nil, 1, 5, 1, "", "", i[4], "", 0, 1, i[2], i[3], 0, 0, nil, i[5]
        end,
        GetItemFamily = function() return 0 end,
    }
    InCombatLockdown = function() return false end
    GetTime = function() return clock end
    GetCursorInfo = function() return cursor and "item" or nil end
    ClearCursor = function() cursor = nil end

    local function Fresh(settings)
        local frames, said, ens = {}, {}, { L = ns.L, BR = {} }
        CreateFrame = function()
            local f = { scripts = {} }
            function f:SetScript(k, fn) self.scripts[k] = fn end
            frames[#frames + 1] = f
            return f
        end
        local BR = ens.BR
        BR.Print = function(m) said[#said + 1] = m end
        BR.InventoryBags = function() return { 0, 1, 5 } end
        BR.db, BR.char = { settings = settings or {} }, { lockedSlots = {}, lockedItems = {} }
        for _, f in ipairs({ "Guild.lua", "Locks.lua", "Sort.lua" }) do LoadAddonFile(f, ens) end
        local runner = frames[#frames]
        return BR, said, function()
            for _ = 1, 3000 do
                if not BR.Sort:IsRunning() then return end
                busy, clock = {}, clock + 0.05
                if runner.scripts.OnUpdate then runner.scripts.OnUpdate(runner, 0.05) end
            end
            error("sac de composants : le tri ne s'arrête pas")
        end
    end
    local function Total()
        local t = {}
        for _, b in pairs(GAME) do for _, it in pairs(b.slots) do t[it.id] = (t[it.id] or 0) + it.n end end
        return t
    end
    local function Where(id, bag) local n = 0; for _, it in pairs(GAME[bag].slots) do if it.id == id then n = n + it.n end end return n end
    local function Setup()
        GAME = {
            [0] = { size = 6, slots = { [1] = { id = 201, n = 7 }, [2] = { id = 203, n = 1 }, [4] = { id = 204, n = 3 }, [5] = { id = 205, n = 2 } } },
            [1] = { size = 4, slots = { [3] = { id = 202, n = 5 }, [4] = { id = 206, n = 4 } } },
            [5] = { size = 6, slots = { [2] = { id = 206, n = 9 }, [6] = { id = 201, n = 15 } } },
        }
        cursor, busy = nil, {}
    end
    local function SameTotals(a, b, label)
        for id, n in pairs(a) do assert(b[id] == n, label .. " : objet " .. id .. " perdu ou créé") end
    end

    for _, mode in ipairs({ "curseur", "muet" }) do
        silent = mode == "muet"
        Setup()
        local before = Total()
        local BR, said, pump = Fresh()
        BR.Sort:Start("inventory"); pump()
        local label = "sac de composants, refus " .. mode
        assert(said[#said]:find("Rangé"), label .. " : " .. tostring(said[#said]))
        assert(cursor == nil, label .. " : curseur pas vidé")
        SameTotals(before, Total(), label)
        assert(Where(201, 5) == 22 and Where(202, 5) == 5 and Where(206, 5) == 13, label .. " : composants pas dans leur sac")
        assert(Where(203, 5) == 0 and Where(204, 5) == 0 and Where(205, 5) == 0, label .. " : intrus dans le sac")
        assert(BR.Sort.refusedReagents[205] and not BR.Sort.refusedReagents[201], label .. " : refus mal retenu")
        assert(GAME[5].slots[1] and not GAME[5].slots[6], label .. " : le sac lui-même n'est pas rangé")
        BR.Sort:Start("inventory"); pump()
        assert(said[#said]:find("Déjà rangé"), label .. " : deuxième tri, " .. tostring(said[#said]))
    end

    -- option coupée : le sac ne bouge pas d'un poil
    Setup()
    local BR, _, pump = Fresh({ sortReagentBag = false })
    BR.Sort:Start("inventory"); pump()
    assert(GAME[5].slots[2].n == 9 and GAME[5].slots[6].n == 15 and Where(202, 5) == 0, "option coupée : le sac de composants a changé")

    -- cadenas dans le sac de composants : respecté
    Setup()
    BR, _, pump = Fresh()
    BR.char.lockedSlots["5:6"] = true
    BR.Sort:Start("inventory"); pump()
    assert(GAME[5].slots[6].id == 201 and GAME[5].slots[6].n == 15, "cadenas : la pile verrouillée a changé")

    -- tirages : sacs très pleins ou non, avec refus ; on finit toujours rangé, rien ne se perd
    local ids = { 201, 202, 203, 204, 205, 206 }
    for draw = 1, 300 do
        silent = draw % 2 == 0
        GAME = { [0] = { size = 6, slots = {} }, [1] = { size = 4, slots = {} }, [5] = { size = rnd(1, 6), slots = {} } }
        local fill = rnd(1, 10)
        for b, bag in pairs(GAME) do
            for s = 1, bag.size do
                local id = ids[rnd(1, 6)]
                if rnd(1, 10) <= fill and (b ~= 5 or INFO[id][6]) then bag.slots[s] = { id = id, n = rnd(1, INFO[id][4]) } end
            end
        end
        local before, said2 = Total()
        BR, said2, pump = Fresh({ reverseSort = draw % 3 == 0 })
        BR.Sort:Start("inventory"); pump()
        SameTotals(before, Total(), "tirage " .. draw)
        assert(said2[#said2]:find("angé"), "tirage " .. draw .. " : " .. tostring(said2[#said2]))
        for _, it in pairs(GAME[5].slots) do assert(INFO[it.id][6], "tirage " .. draw .. " : intrus") end
    end
    print("      sac de composants : 300 tirages OK")
end
