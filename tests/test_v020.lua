-- Bag Rat 0.2.0 : demandes du joueur après l'essai en jeu (scénarios complets dans le simulateur)
local S = Sim()
local function check(c, m) if not c then error(m, 2) end end
local function fresh(opts, saved)
    S.errors, S.chat, S.cursor, S.mouseOver = {}, {}, nil, nil
    S:Setup(opts)
    local ns = S:LoadAddon(saved)
    S:Login()
    S:AssertNoErrors("connexion")
    return ns.BR
end
local function changed(...)
    for _, b in ipairs({ ... }) do S:Fire("BAG_UPDATE", b) end
    S:Fire("BAG_UPDATE_DELAYED"); S:Advance(0.6)
end
local function drag(b1, s1, b2, s2)
    C_Container.PickupContainerItem(b1, s1); C_Container.PickupContainerItem(b2, s2); S:Advance(0.6)
end
local function win(BR) return BR.UI.windows.inventory end
local function section(BR, key)
    for _, sec in ipairs(win(BR).plan.sections) do if sec.key == key then return sec end end
end
-- position visible (section, rang) d'un objet
local function where(BR, itemID)
    for _, sec in ipairs(win(BR).plan.sections) do
        for i, id in ipairs(sec.ids) do
            local r = BR.Data:GetItem(BR.Layout.Split(id))
            if r and r.itemID == itemID then return sec.key, i, sec end
        end
    end
end
-- prend l'objet et le dépose en vrai sur la cible, par le calque (souris simulée)
local function dropOn(BR, bag, slot, hit)
    C_Container.PickupContainerItem(bag, slot)
    local w = win(BR)
    check(w.dropLayer and w.dropLayer:IsShown(), "calque de dépôt visible pendant qu'on tient un objet")
    local sb, ss = BR.Drop:Source()
    check(sb == bag and ss == slot, "objet tenu reconnu")
    BR.Drop:Apply(w, sb, ss, hit)
    BR.Drop:Update()
    S:Advance(0.6)
    check(not w.dropLayer:IsShown(), "calque caché après le dépôt")
    check(S.cursor == nil, "curseur vide après le dépôt")
end

---------------------------------------------------------------- 1. cadenas, sac unique
local BR = fresh()
BR.UI:Show("inventory"); BR.UI:SetView("single")
BR.Locks:Toggle(0, 3)                                     -- pain
drag(0, 3, 2, 10)                                         -- déplacé à la main vers une place vide
check(BR.Locks:IsSlotLocked(2, 10) and not BR.Locks:IsSlotLocked(0, 3), "le cadenas suit l'objet")
check(BagRatBag2Item10.brLock:IsShown() and not BagRatBag0Item3.brLock:IsShown(), "dessin du cadenas au bon endroit")
S.badMoves = 0
BR.Sort:Run("inventory"); S:Advance(3)
check(not BR.Sort:IsRunning(), "tri fini en moins de 3 s")
check(S:Get(2, 10) and S:Get(2, 10).id == 4540, "après le tri, l'objet verrouillé est resté où on l'a mis")
drag(2, 10, 0, 1)                                         -- échange avec un autre objet
check(BR.Locks:IsSlotLocked(0, 1) and not BR.Locks:IsSlotLocked(2, 10), "échange : le cadenas suit")
check(BR.Locks:Count() == 1, "toujours un seul cadenas")
-- deux objets verrouillés échangés entre eux
local other
for s = 2, 16 do if S:Get(0, s) then other = s break end end
BR.Locks:Toggle(0, other)
local idA, idB = S:Get(0, 1).id, S:Get(0, other).id
drag(0, 1, 0, other)
check(BR.char.lockedSlots["0:1"] == idB and BR.char.lockedSlots["0:" .. other] == idA, "deux cadenas échangés")
-- objet consommé : le cadenas s'en va, sans suivre un vieil objet identique
BR.Locks:Clear()
S:Put(3, 1, 2140, 1); changed(3); S:Advance(3)
BR.Locks:Toggle(3, 1)
S.bags[3].slots[1] = nil; changed(3)
check(BR.Locks:Count() == 1, "pas retiré tout de suite (déplacement en cours ?)")
S:Advance(3)
check(BR.Locks:Count() == 0 and not BagRatBag3Item1.brLock:IsShown(), "objet parti : plus de cadenas sur du vide")
-- pile verrouillée versée sur une autre : le cadenas suit
S:Put(3, 1, 2447, 3); S:Put(3, 2, 2447, 4); changed(3); S:Advance(3)
BR.Locks:Toggle(3, 1); drag(3, 1, 3, 2); S:Advance(3)
check(BR.Locks:IsSlotLocked(3, 2) and BR.Locks:Count() == 1, "pile fusionnée : le cadenas suit")
-- cadenas orphelins de la 0.2.1 : nettoyés après la connexion, mais jamais si les sacs ne sont pas encore chargés
do
    local old = BagRatDB; BR.Locks:Clear(); BR.char.lockedSlots["3:9"] = 2140; BR.char.lockedSlots["6:40"] = 2140
    local real = C_Container.GetContainerItemID
    BR.char.lockedSlots["0:1"] = S:Get(0, 1) and S:Get(0, 1).id or nil
    C_Container.GetContainerItemID = function() return nil end
    BR.Locks:Clean(); check(BR.char.lockedSlots["3:9"], "sacs pas encore chargés : on ne touche à rien")
    C_Container.GetContainerItemID = real
    BR = fresh(nil, old); S:Advance(10)
    check(not BR.char.lockedSlots["3:9"], "cadenas orphelin retiré")
    check(BR.char.lockedSlots["6:40"], "banque fermée : ses cadenas attendent")
    BR.UI:Show("inventory"); BR.UI:SetView("single")
end
-- ancien format 0.1.0 (true) : converti
BR.Locks:Clear(); BR.char.lockedSlots["0:1"] = true; changed(0)
check(BR.char.lockedSlots["0:1"] == S:Get(0, 1).id, "verrou 0.1.0 converti")
S:AssertNoErrors("cadenas")

---------------------------------------------------------------- 2. vue catégories : poser où on veut
BR = fresh()
BR.UI:Show("inventory"); S:Advance(0.6)
local before = S:Snapshot({ 0, 1, 2, 3, 4, 5 })
check(where(BR, 4540) == "consumable", "pain dans Consommables")
local _, _, equip = where(BR, 6070)
dropOn(BR, 0, 3, { sec = equip })                        -- sur l'en-tête Équipement
local k, i = where(BR, 4540)
check(k == "equipment" and i == 1, "déposé sur l'en-tête : premier de la catégorie (" .. tostring(k) .. " " .. tostring(i) .. ")")
check(S:Snapshot({ 0, 1, 2, 3, 4, 5 }) == before, "les sacs n'ont pas bougé")
-- réordonner dans la catégorie
local sec = section(BR, "equipment")
dropOn(BR, 0, 3, { sec = sec, i = #sec.ids })
k, i = where(BR, 4540)
check(k == "equipment" and i == #section(BR, "equipment").ids, "glissé en dernier")
-- l'ordre survit au tri et au rechargement
BR.Sort:Run("inventory"); S:Advance(3)
k, i = where(BR, 4540)
check(k == "equipment" and i == #section(BR, "equipment").ids, "le tri ne change pas la place choisie")
local saved = BagRatDB
-- souris réelle : Hit retrouve chaque bouton, même après un rafraîchissement sans changement
changed(0)
for _, s in ipairs(win(BR).plan.sections) do
    for n = 1, #s.ids do
        local h = BR.Layout.Hit(win(BR).plan, s.x[n] + 5, s.yy[n] + 5, 39)
        check(h and h.sec == s and h.i == n, "le point sous la souris désigne le bon bouton")
    end
end
-- retour automatique
BR.Drop:Put(win(BR), 4540, nil)
check(where(BR, 4540) == "consumable", "retour en catégorie automatique")
S:AssertNoErrors("dépôt")

---------------------------------------------------------------- 3. verrouillé en vue catégories : rien ne le bouge
BR = fresh()
BR.UI:Show("inventory"); S:Advance(0.6)
local bread = where(BR, 2140)
BR.Locks:Toggle(0, 6); S:Advance(0.6)
local key, rank = where(BR, 2140)
check(key == bread, "verrouiller ne change pas la catégorie")
for n = 1, 4 do S:Loot(19019, 1) end                      -- du butin dans la même catégorie
S:Put(0, 9, 6070, 1); S:Put(0, 10, 6070, 1); changed(0)
BR.Sort:Run("inventory"); S:Advance(3)
local k2, r2 = where(BR, 2140)
check(k2 == key and r2 == rank, "butin + tri : même catégorie, même rang (" .. k2 .. " " .. r2 .. " / " .. rank .. ")")
BR.UI:SetView("single"); S:Advance(0.2); BR.UI:SetView("categories"); S:Advance(0.2)
k2, r2 = where(BR, 2140)
check(k2 == key and r2 == rank, "changer de vue : même place")
S:AssertNoErrors("verrou en catégories")

---------------------------------------------------------------- 4. tiroirs quête / clés, dans les deux vues
BR = fresh()
S:Put(2, 8, 2901, 1); changed(2)
BR.UI:Show("inventory")
for _, view in ipairs({ "single", "categories" }) do
    BR.UI:SetView(view); S:Advance(0.2)
    BagRatDB.settings.questDrawer = false; BR.UI:Refresh("inventory", true)
    check(where(BR, 745), view .. " : sans l'option, l'objet de quête est visible")
    BagRatDB.settings.questDrawer = true; BR.UI:Refresh("inventory", true)
    check(not where(BR, 745), view .. " : caché")
    local q = section(BR, "quest")
    check(q and q.header and q.collapsed and q.count == 1, view .. " : tiroir fermé, compteur 1")
    local head
    for _, h in ipairs(win(BR).headers) do if h:IsShown() and h.key == "quest" then head = h end end
    head:GetScript("OnClick")(head)
    check(where(BR, 745) == "quest", view .. " : un clic ouvre le tiroir")
    head:GetScript("OnClick")(head)
    check(not where(BR, 745), view .. " : un clic le referme")
    head:GetScript("OnClick")(head)
    BR.UI:Hide("inventory"); BR.UI:Show("inventory")
    check(not where(BR, 745), view .. " : refermé à la réouverture")
end
BR.UI:SetView("single"); BR.Locks:Toggle(0, 7); S:Advance(0.6)
check(where(BR, 745) == "bags", "verrouillé : il reste dans le grand sac")
S:AssertNoErrors("tiroirs")

---------------------------------------------------------------- 5. trousseau : numéro -1 sur Forever
S.items[7146] = { "Clé écarlate", 1, 40, 13, 0, "", 1, 0, 256, "Clé", "Clé", 134241 }
KEYRING_CONTAINER = -1
HasKey = function() return true end
GetKeyRingSize = function() return 12 end
local realSlots = C_Container.GetContainerNumSlots
C_Container.GetContainerNumSlots = function(b) if b == -1 then return 0 end return realSlots(b) end
S:Setup(); S:SetBag(-1, 12, 256); S:Put(-1, 2, 7146, 1)
S.errors = {}
BR = S:LoadAddon().BR; S:Login()
local inv = BR:InventoryBags()
check(inv[#inv] == -1 and not BR:IsBankBag(-1), "le trousseau (-1) est dans l'inventaire, pas dans la banque")
local _, total = BR.Data:FreeSpace(inv)
check(total == 92, "les places du trousseau ne comptent pas (" .. total .. ")")
BR.UI:Show("inventory")
check(where(BR, 7146) == "keys", "clé visible en vue catégories")
BR.UI:SetView("single")
check(where(BR, 7146) == "keys" and #section(BR, "keys").ids == 1, "clé visible en sac unique, sans places vides")
BagRatDB.settings.keyDrawer = true; BR.UI:Refresh("inventory", true)
check(not where(BR, 7146) and section(BR, "keys").count == 1, "tiroir des clés")
S.pickups = 0
BR.Sort:Run("inventory"); S:Advance(3)
check(S:Get(-1, 2).id == 7146, "le tri ne touche pas au trousseau")
S:AssertNoErrors("trousseau")
C_Container.GetContainerNumSlots = realSlots
KEYRING_CONTAINER, HasKey, GetKeyRingSize = nil, nil, nil

---------------------------------------------------------------- 6. icônes de vente
BR = fresh()
BR.UI:Show("inventory"); S:Advance(0.2)
local function mark(b, s) return _G["BagRatBag" .. b .. "Item" .. s].brMark end
check(mark(0, 4) == "vendor" and BagRatBag0Item4.brSale:IsShown(), "sans Hammer & Dust : pièce sur le gris")
check(mark(1, 1) == nil and mark(0, 5) == nil, "sans Hammer & Dust : rien ailleurs")
local best, enchanter, never = { [6070] = "vendor", [2589] = "ah", [2140] = "de" }, true, {}
local calls, subs = 0, {}
HammerAndDust = {
    DE = {
        ItemInfo = function(_, link) return { id = tonumber(link:match("item:(%d+)")), sellPrice = 10 } end,
        Compare = function(_, link, _, _, opts)
            calls = calls + 1
            local v = best[tonumber(link:match("item:(%d+)"))]
            if v == "de" and opts and opts.noDE then v = "vendor" end
            return { best = v }
        end,
    },
    Merchant = { IsEnchanter = function() return enchanter end },
    IsExcluded = function(id) return never[id] or false end,
    On = function(_, msg, fn) subs[msg] = fn end,
}
BR = fresh()
BR.UI:Show("inventory"); S:Advance(0.2)
check(mark(1, 1) == "vendor" and mark(0, 5) == "ah" and mark(0, 6) == "de", "pièce, marteau, désenchanter")
check(mark(0, 7) == nil, "objet de quête : aucune icône")
local c0 = calls
changed(0, 1, 2)
check(calls == c0, "avis gardé en mémoire : pas de recalcul à chaque butin")
BR.Locks:Toggle(1, 1); check(mark(1, 1) == nil, "objet verrouillé : pas d'icône de vente"); BR.Locks:Toggle(1, 1)
-- 0.2.1 : sections « à vendre » dans les deux vues
for _, view in ipairs({ "single", "categories" }) do
    BR.UI:SetView(view)
    BagRatDB.settings.saleMode = "off"; BR.UI:Refresh("inventory", true)
    check(not section(BR, "sale_ah"), view .. " : option coupée, pas de section")
    BagRatDB.settings.saleMode = "sections"; BagRatDB.settings.saleIcons = false; BR.UI:Refresh("inventory", true)
    check(where(BR, 2589) == "sale_ah" and where(BR, 2140) == "sale_de", view .. " : HV et désenchanter")
    check(where(BR, 6070) == "sale_vendor" and where(BR, 3300) == "sale_vendor", view .. " : marchand, gris compris")
    check(mark(0, 5) == nil, "icônes coupées : les sections marchent quand même")
    BagRatDB.settings.saleIcons = true
    local count = 0
    for _, sec in ipairs(win(BR).plan.sections) do if sec.key ~= "free" then count = count + #sec.ids end end
    check(view ~= "single" or count == 92, "aucun emplacement perdu (" .. count .. ")")
    BR.Locks:Toggle(1, 1); S:Advance(0.6); BR.UI:Refresh("inventory", true)
    check(where(BR, 6070) ~= "sale_vendor", view .. " : verrouillé, il n'est pas à vendre")
    BR.Locks:Toggle(1, 1); BR.UI:Refresh("inventory", true)
end
BR.UI:SetView("categories")
BR.Drop:Put(win(BR), 4540, "sale_ah")
check(where(BR, 4540) == "sale_ah", "rangé à la main dans une section de vente")
BagRatDB.settings.saleMode = "off"; BR.UI:Refresh("inventory", true)
check(where(BR, 4540) == "consumable", "option coupée : retour à sa catégorie")
-- 0.2.3 : zone colorée dans le grand sac, regroupée par le tri
BagRatDB.settings.saleMode = "color"; BagRatDB.settings.sortMode = "server"
BR.UI:SetView("single"); BR.UI:Refresh("inventory", true); S.serverSorts = 0
check(not section(BR, "sale_ah") and BagRatBag0Item5.brZone:IsShown() and BagRatBag0Item5.brColor == BR.Sale.COLOR.ah, "couleur HV, sans section")
check(not BagRatBag0Item1.brZone:IsShown(), "objet à garder : pas de couleur")
do  -- objet estompé : sans fond coloré, sinon il ressort plus que les résultats
    local b5 = BagRatBag0Item5
    BR.UI:SetSearch("zzzz")
    check(b5:GetAlpha() == 0.25 and not b5.brZone:IsShown() and not b5.brVeil:IsShown(), "recherche : fond retiré si l'objet ne correspond pas")
    BR.ItemButtons:UpdateLock(b5); check(not b5.brZone:IsShown(), "fond toujours retiré après une mise à jour de l'objet")
    BR.UI:SetSearch(BR.Data:GetItem(0, 5).name)
    check(b5:GetAlpha() == 1 and b5.brZone:IsShown() and b5.brVeil:IsShown(), "résultat de la recherche : fond gardé")
    BR.UI:SetSearch("zzzz"); BR.UI:SetSearch("")
    check(b5.brZone:IsShown(), "recherche vidée : fond revenu")
end
BR.Locks:Toggle(0, 3)                                     -- le pain ne doit pas bouger
BR.Sort:Run("inventory"); S:Advance(4)
check(not BR.Sort:IsRunning() and S.serverSorts == 0, "tri Bag Rat, pas celui du jeu")
local groups, lastRank, sawFree, RANK = {}, 0, false, { [2589] = 1, [2140] = 2, [6070] = 3, [3300] = 3, [4865] = 3 }
for b = 0, 4 do
    for s = 1, S.bags[b].size do
        local x = S:Get(b, s)
        if not (b == 0 and s == 3) then
            if not x then sawFree = true
            else
                local r = RANK[x.id] or 0
                check(r >= lastRank, "ordre : gardés, HV, désenchanter, marchand (" .. b .. ":" .. s .. ")")
                if r > 0 then check(sawFree, "des places libres séparent les deux zones") end
                lastRank = r
            end
        end
    end
end
check(lastRank == 3 and S:Get(4, 16), "la zone à vendre finit au bout du sac")
check(S:Get(0, 3).id == 4540, "objet verrouillé resté en place")
S.pickups = 0; BR.Sort:Start("inventory"); S:Advance(2)
check(S.pickups == 0, "déjà trié : rien ne bouge")
BR.Locks:Toggle(0, 3)
BagRatDB.settings.saleMode = "off"; BagRatDB.settings.sortMode = "addon"
do                                                        -- réglage 0.2.1 repris
    local old = BagRatDB; old.settings.saleSections = true
    BR = fresh(nil, old); BR.UI:Show("inventory"); S:Advance(0.2)
    check(BagRatDB.settings.saleMode == "color" and BagRatDB.settings.saleSections == nil, "ancienne case reprise")
    BagRatDB.settings.saleMode = "off"; BR.UI:SetView("categories")
end
never[6070] = true; subs.EXCLUDE_CHANGED(); S:Advance(0.5)
check(mark(1, 1) == nil, "« jamais vendre » dans Hammer & Dust : pas d'icône")
enchanter = false; subs.DB_UPDATED(); S:Advance(0.5)
check(mark(0, 6) == "vendor", "pas enchanteur : jamais l'icône désenchanter")
HammerAndDust.DE.Compare = function() error("cassé") end
subs.DB_UPDATED(); S:Advance(0.5)
check(mark(0, 4) == "vendor" and mark(0, 5) == nil, "Hammer & Dust en erreur : Bag Rat continue")
BagRatDB.settings.saleIcons = false; BR.UI:Refresh("inventory", true)
check(mark(0, 4) == nil, "option coupée : aucune icône")
HammerAndDust = nil
S:Slash("/br options"); S:Advance(0.1)
S:AssertNoErrors("icônes")

---------------------------------------------------------------- 7. initiateurs de quête (0.2.1)
BR = fresh()
S:Put(2, 9, 2901, 1, { questID = 1234 })                  -- le jeu donne un numéro de quête
ITEM_STARTS_QUEST = "Cet objet permet de lancer une quête"
C_TooltipInfo = { GetItemByID = function(id) return { lines = { { leftText = "x" }, { leftText = id == 4500 and ITEM_STARTS_QUEST or "y" } } } end }
BR.Data:ClearInfoCache()
S:Put(2, 11, 4500, 1); changed(0, 1, 2)                   -- seule l'infobulle le dit
BR.UI:Show("inventory")
BagRatDB.settings.questDrawer = true
for _, view in ipairs({ "single", "categories" }) do
    BR.UI:SetView(view); BR.UI:Refresh("inventory", true)
    local q = section(BR, "quest")
    check(q and q.count == 3 and q.bang and not where(BR, 2901) and not where(BR, 4500), view .. " : initiateurs dans le tiroir, avec « ! »")
end
C_TooltipInfo, ITEM_STARTS_QUEST = nil, nil
S:AssertNoErrors("initiateurs")

---------------------------------------------------------------- 8. objets de quête : garder ou jeter (0.2.1)
local done, log = {}, {}
C_QuestLog = { IsQuestFlaggedCompleted = function(q) return done[q] or false end, IsOnQuest = function(q) return log[q] or false end,
    GetTitleForQuestID = function(q) return "Quête " .. q end }
BR = fresh(); BR.UI:Show("inventory"); BR.UI:SetView("single"); S:Advance(1)
local function verdict(b, s) return BR.Need:Verdict(BR.Data:GetItem(b, s)) end
check(verdict(0, 7) == "unknown" and BR.Need:Text(BR.Data:GetItem(0, 7)):find("Questie"), "sans Questie : on ne sait pas")
check(verdict(0, 1) == nil, "pierre de foyer : pas d'avis")
local Q = {
    [1] = { objectives = { nil, nil, { { 745 } } } },
    [2] = { requiredSourceItems = { 745 } },
    [3] = { objectives = { nil, nil, { { 745 } } }, requiredClasses = 1 },      -- guerrier seulement (le perso est mage)
    [4] = { objectives = { nil, nil, { { 745 } } }, requiredRaces = 690 },      -- Horde seulement (le perso est Alliance)
}
local QDB = { QuestPointers = { [1] = true, [2] = true, [3] = true, [4] = true },
    QueryQuestSingle = function(q, f) return Q[q][f] end }
Questie = { started = false }
QuestieLoader = { ImportModule = function() return QDB end }
BR = fresh(); BR.UI:Show("inventory"); BR.UI:SetView("single")
S:Advance(2); check(verdict(0, 7) == "unknown", "Questie pas encore prêt")
Questie.started = true; S:Advance(8)
check(verdict(0, 7) == "keep", "quêtes 1 et 2 pas faites : à garder")
done[1] = true; check(verdict(0, 7) == "keep", "il reste la quête 2")
done[2] = true
S:Fire("QUEST_REMOVED", 2); S:Advance(2)
local v, why = verdict(0, 7)
check(v == "toss" and why == "done", "tout est fait ou impossible : plus utile")
check(BagRatBag0Item7.brNeed:IsShown() and BagRatBag0Item7.brVerdict == "toss", "croix rouge affichée")
Q[2].specialFlags = 1; check(verdict(0, 7) == "keep", "quête répétable : à garder"); Q[2].specialFlags = nil
log[1] = true; v, why = verdict(0, 7); check(v == "keep" and why == "active", "quête en cours : à garder"); log[1] = nil
BagRatDB.settings.questVerdict = false; BR.UI:Refresh("inventory", true)
check(not BagRatBag0Item7.brNeed:IsShown(), "option coupée")
check(not S.deleted, "rien n'est jamais supprimé")
Questie, QuestieLoader, C_QuestLog = nil, nil, nil
S:AssertNoErrors("garder ou jeter")

---------------------------------------------------------------- 9. bruit de rat pendant le tri (0.2.1)
local sfx, played, realGet, realSet = "1", 0, C_CVar.GetCVar, C_CVar.SetCVar
C_CVar.GetCVar = function(k) if k == "Sound_EnableSFX" then return sfx end end
C_CVar.SetCVar = function(k, v) if k == "Sound_EnableSFX" then sfx = v end end
PlaySoundFile = function(f) played = played + 1; check(f:find("RatDig.ogg"), "bon fichier"); return true, 1 end
StopSound = function() end
BR = fresh(); BR.UI:Show("inventory")
BR.Sort:Start("inventory"); S:Advance(0.1)
check(played == 1 and sfx == "0", "le rat fouille, les bling sont coupés")
S:Advance(4)
check(not BR.Sort:IsRunning() and sfx == "1" and not BagRatDB.sfxOff, "après le tri, les sons sont remis")
local p0 = played
BR.Sort:Start("inventory"); S:Advance(1)
check(played == p0 and sfx == "1", "déjà rangé : aucun bruit")
S:Put(0, 16, 6948, 1); changed(0); BR.Sort:Start("inventory"); S:Advance(0.1)
check(sfx == "0", "coupé"); S:EnterCombat(); S:Advance(1); S:LeaveCombat()
check(sfx == "1", "combat pendant le tri : sons remis")
-- jeu coupé en plein tri : remis à la connexion suivante
local db = BagRatDB; db.sfxOff = true; sfx = "0"
BR = fresh(nil, db); check(sfx == "1" and not BagRatDB.sfxOff, "sons remis à la connexion")
-- effets coupés par le joueur : on n'y touche pas
sfx = "0"; p0 = played; BR.Sort:Start("inventory"); S:Advance(3)
check(sfx == "0" and played == p0, "réglage du joueur respecté")
sfx = "1"; BagRatDB.settings.ratSound = false; S:Put(0, 16, 6948, 1); changed(0)
BR.Sort:Start("inventory"); S:Advance(3); check(played == p0 and sfx == "1", "option coupée")
C_CVar.GetCVar, C_CVar.SetCVar, PlaySoundFile, StopSound = realGet, realSet, nil, nil
S:AssertNoErrors("bruit")

---------------------------------------------------------------- 10. bande de suivi (0.2.1)
BR = fresh(); BR.UI:Show("inventory"); S:Advance(0.3)
local w = win(BR)
local h0 = w.frame:GetHeight()
check(not w.track, "rien à suivre : pas de bande")
local function middle(b, s) local x = _G["BagRatBag" .. b .. "Item" .. s]; x:GetScript("OnMouseUp")(x, "MiddleButton"); S:Advance(0.1) end
local uses = S.uses
middle(0, 5)                                              -- étoffe de lin : 7 + 20
check(w.track and w.track:IsShown() and w.track.cells[1].entry.n == 27, "molette : suivi, total de toutes les piles")
check(w.frame:GetHeight() > h0 and S.uses == uses, "la fenêtre grandit, l'objet n'est pas utilisé")
S:Loot(2589, 3); S:Advance(0.3)
check(w.track.cells[1].entry.n == 30, "le nombre suit le butin")
for s = 1, 16 do for b = 0, 4 do if S:Get(b, s) and S:Get(b, s).id == 2589 then S.bags[b].slots[s] = nil end end end
changed(0, 1, 2, 3, 4)
check(w.track:IsShown() and w.track.cells[1].entry.n == 0, "épuisé : reste affiché à 0")
local db2 = BagRatDB
BR = fresh(nil, db2); BR.UI:Show("inventory"); S:Advance(0.3); w = win(BR)
check(w.track and w.track.cells[1].entry.item == 2589, "suivi gardé après rechargement")
-- monnaies du jeu
local money = { { name = "Emblème", quantity = 123456, iconFileID = 1, currencyTypesID = 9 } }
C_CurrencyInfo = { GetBackpackCurrencyInfo = function(i) return money[i] end }
S:Fire("CURRENCY_DISPLAY_UPDATE"); S:Advance(0.3)
check(w.track.shown == 2 and w.track.cells[1].entry.currency == 9 and w.track.cells[1].text:GetText() == "123k", "monnaie suivie en premier")
local c = w.track.cells[2]; c:GetScript("OnMouseUp")(c, "MiddleButton"); S:Advance(0.2)
check(w.track.shown == 1, "molette sur la bande : retiré")
BagRatDB.settings.showTracking = false; BR.UI:Refresh("inventory", true); S:Advance(0.2)
check(not w.track:IsShown() and w.extra == 0, "option coupée : bande cachée")
C_CurrencyInfo = nil
S:AssertNoErrors("suivi")
