-- Bag Rat : tests des verrous (BR.Locks)
local fired = {}
local items = { ["0:1"] = 100, ["0:2"] = 100, ["1:3"] = 200 }
C_Container = {
    GetContainerItemID = function(b, s) return items[b .. ":" .. s] end,
    GetContainerNumSlots = function(b) return (b == 0 or b == 1) and 4 or 0 end,
}
local ns = { L = setmetatable({}, { __index = function(_, k) return k end }), BR = {} }
local BR = ns.BR
BR.Fire = function(_, msg) fired[#fired + 1] = msg end
BR.Print = function() end
LoadAddonFile("Guild.lua", ns)
LoadAddonFile("Locks.lua", ns)
local Locks = BR.Locks

-- avant LOGIN (pas de BR.char) : rien n'est verrouillé, pas d'erreur
assert(Locks:IsLocked(0, 1) == false)
assert(Locks:Count() == 0)
Locks:Toggle(0, 1)                                   -- ignoré proprement
assert(#fired == 0)

BR.char = {}
-- verrou d'emplacement
Locks:Toggle(0, 1)
assert(Locks:IsLocked(0, 1), "emplacement verrouillé")
assert(not Locks:IsLocked(0, 2), "l'autre emplacement reste libre")
assert(BR.char.lockedSlots["0:1"] == 100, "stockage bag:slot = objet")
assert(fired[#fired] == "LOCKS_CHANGED", "message LOCKS_CHANGED")
assert(Locks:Count() == 1)
Locks:Toggle(0, 1)
assert(not Locks:IsLocked(0, 1), "second clic : déverrouillé")
assert(Locks:Count() == 0)

-- verrou d'objet (Maj+clic) : partout où il est
Locks:Toggle(0, 2, true)
assert(BR.char.lockedItems[100] == true)
assert(Locks:IsLocked(0, 1) and Locks:IsLocked(0, 2), "objet verrouillé partout")
assert(Locks:IsLocked(3, 3, 100), "itemID fourni : verrouillé même ailleurs")
assert(not Locks:IsLocked(1, 3), "autre objet libre")
-- clic simple sur un emplacement verrouillé seulement par son objet : retire le verrou d'objet
Locks:Toggle(0, 1)
assert(not Locks:IsLocked(0, 1) and not Locks:IsLocked(0, 2), "clic simple retire le verrou d'objet")
assert(BR.char.lockedSlots["0:1"] == nil, "pas de verrou d'emplacement ajouté en plus")
-- Maj+clic sur une place vide : rien
Locks:Toggle(0, 4, true)
assert(Locks:Count() == 0)

-- emplacement vide : refusé
Locks:Toggle(1, 4)
assert(Locks:Count() == 0, "pas de cadenas sur du vide")
items["1:4"] = 300
Locks:Toggle(1, 4)
assert(Locks:IsLocked(1, 4, nil))

-- AnyIn
assert(Locks:AnyIn({ 1 }) == true, "verrou dans le sac 1")
assert(Locks:AnyIn({ 0 }) == false, "aucun verrou dans le sac 0")
Locks:Toggle(1, 3, true)
assert(Locks:AnyIn({ 0, 1 }) == true)
Locks:Toggle(1, 4)
assert(Locks:AnyIn({ 1 }) == true, "verrou d'objet présent dans le sac 1")
assert(Locks:AnyIn({ 0 }) == false, "l'objet 200 n'est pas dans le sac 0")
assert(Locks:Count() == 1)

-- Clear
Locks:Clear()
assert(Locks:Count() == 0 and not Locks:IsLocked(1, 3))
assert(fired[#fired] == "LOCKS_CHANGED")
