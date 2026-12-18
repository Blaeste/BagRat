-- Bag Rat : tests des actions (vente des gris, dépôt des composants, petit mot du rat)
local said, timers = {}, {}
local combat = false
local clock = 0
local BAG
local sold, used = {}, {}
local function Reset(content)
    BAG = content
    said, sold, used, timers = {}, {}, {}, {}
end
-- id -> { quality, sellPrice, classID, noValue }
local ITEMS = {
    [1] = { 0, 10 }, [2] = { 0, 25 }, [3] = { 0, 5, 15, true }, [4] = { 3, 999, 2 },
    [5] = { 1, 3, 7 }, [6] = { 1, 3, 5 },
}
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and 20 or 0 end,
    GetContainerItemInfo = function(b, s)
        local it = b == 0 and BAG[s]
        if not it then return nil end
        local d = ITEMS[it.id]
        return { itemID = it.id, stackCount = it.n or 1, quality = d[1], hasNoValue = d[4] or false }
    end,
    UseContainerItem = function(b, s, _, bankType)
        local it = BAG[s]
        if bankType then used[#used + 1] = { s, bankType } else sold[#sold + 1] = it.id end
        BAG[s] = nil
    end,
}
C_Item = {
    GetItemInfo = function(id) local d = ITEMS[id]; return "x", nil, d[1], 1, 1, "", "", 1, "", 0, d[2] end,
    GetItemInfoInstant = function(id) return id, "", "", "", 0, ITEMS[id][3] end,
}
Enum = { BankType = { Character = 0 } }
InCombatLockdown = function() return combat end
GetTime = function() return clock end
GetCoinTextureString = function(c) return c .. "c" end

local ns = { L = setmetatable({}, { __index = function(_, k) return k end }), BR = {} }
local BR = ns.BR
local subs = {}
BR.Print = function(m) said[#said + 1] = m end
BR.On = function(_, msg, fn) subs[msg] = subs[msg] or {}; table.insert(subs[msg], fn) end
BR.Fire = function(_, msg, ...) for _, fn in ipairs(subs[msg] or {}) do fn(msg, ...) end end
BR.After = function(_, sec, fn) timers[#timers + 1] = fn end
BR.InventoryBags = function() return { 0 } end
BR.db = { settings = {} }
BR.char = { lockedSlots = {}, lockedItems = {} }
LoadAddonFile("Locks.lua", ns)
LoadAddonFile("Actions.lua", ns)
local A = BR.Actions

local function Pump()
    local n = 0
    while #timers > 0 and n < 500 do
        local fn = table.remove(timers, 1)
        fn()
        n = n + 1
    end
end

-- boutons d'en-tête enregistrés au LOGIN
local buttons = {}
BR.UI = { AddHeaderButton = function(_, id, def) buttons[id] = def end }
BR:Fire("LOGIN")
assert(buttons.sellJunk and buttons.deposit, "boutons d'en-tête attendus")
BR.atMerchant = false
assert(buttons.sellJunk.shown("inventory") == false, "bouton vendre caché hors marchand")
BR.atMerchant = true
assert(buttons.sellJunk.shown("inventory") == true, "bouton vendre visible chez le marchand")
assert(buttons.sellJunk.where == "inventory" and buttons.deposit.where == "bank")

-- vente : gris sans valeur ignoré, gris verrouillé ignoré, objets normaux jamais vendus
Reset({ [1] = { id = 1, n = 2 }, [2] = { id = 2 }, [3] = { id = 3 }, [4] = { id = 4 }, [5] = { id = 1 } })
BR.char.lockedSlots["0:5"] = true
A:SellJunk()
Pump()
assert(#sold == 2 and sold[1] == 1 and sold[2] == 2, "vend 2 gris (" .. #sold .. ")")
assert(BAG[3] and BAG[4] and BAG[5], "sans valeur, normal et verrouillé gardés")
assert(said[#said]:find("45c"), "message avec la somme : " .. tostring(said[#said]))
BR.char.lockedSlots = {}

-- hors marchand / en combat : refus
BR.atMerchant = false
Reset({ [1] = { id = 1 } })
A:SellJunk(); Pump()
assert(#sold == 0, "pas de vente sans marchand")
BR.atMerchant = true
combat = true
A:SellJunk(); Pump()
assert(#sold == 0, "pas de vente en combat")
combat = false

-- le marchand part au milieu : arrêt
Reset({ [1] = { id = 1 }, [2] = { id = 1 }, [3] = { id = 1 }, [4] = { id = 1 } })
A:SellJunk()
assert(#sold == 1 and A:IsSelling())
BR.atMerchant = false
BR:Fire("MERCHANT_CLOSED")
Pump()
assert(#sold == 1 and not A:IsSelling(), "arrêt quand le marchand ferme")
BR.atMerchant = true

-- combat au milieu : arrêt
Reset({ [1] = { id = 1 }, [2] = { id = 1 }, [3] = { id = 1 } })
A:SellJunk()
combat = true
Pump()
assert(#sold == 1, "arrêt en combat")
combat = false

-- plus de 12 gris : avertissement d'abord, vente au second clic seulement
local many = {}
for s = 1, 15 do many[s] = { id = 2 } end
Reset(many)
A:SellJunk(); Pump()
assert(#sold == 0, "pas de vente au premier clic au-delà de 12")
assert(said[#said]:find("12"), "avertissement du rachat limité")
clock = clock + 1
A:SellJunk(); Pump()
assert(#sold == 15, "second clic : tout est vendu (" .. #sold .. ")")
-- l'avertissement expire
for s = 1, 15 do many[s] = { id = 2 } end
Reset(many)
A:SellJunk()
clock = clock + 10
A:SellJunk(); Pump()
assert(#sold == 0, "confirmation expirée : nouvel avertissement")

-- dépôt : API du jeu si aucun composant verrouillé
local auto = 0
C_Bank = { AutoDepositItemsIntoBank = function(t) assert(t == 0); auto = auto + 1 end }
BR.atBank = true
Reset({ [1] = { id = 5 }, [2] = { id = 6 }, [3] = { id = 4 } })
A:DepositReagents(); Pump()
assert(auto == 1 and #used == 0, "dépôt par l'API du jeu")
-- composant verrouillé : repli qui le respecte
Reset({ [1] = { id = 5 }, [2] = { id = 6 }, [3] = { id = 4 }, [4] = { id = 5 } })
BR.char.lockedSlots["0:4"] = true
A:DepositReagents(); Pump()
assert(auto == 1, "pas d'API du jeu quand un composant est verrouillé")
assert(#used == 2 and used[1][1] == 1 and used[2][1] == 2 and used[1][2] == 0, "dépôt des 2 composants libres seulement")
assert(BAG[3] and BAG[4], "arme et composant verrouillé gardés")
BR.char.lockedSlots = {}
-- banque fermée / combat
BR.atBank = false
Reset({ [1] = { id = 5 } })
A:DepositReagents(); Pump()
assert(#used == 0 and auto == 1)
BR.atBank = true
combat = true
A:DepositReagents(); Pump()
assert(#used == 0 and auto == 1)
combat = false

-- petit mot du rat : une fois par session
Reset({ [1] = { id = 1 }, [2] = { id = 2 }, [3] = { id = 4 } })
A:Greet()
assert(said[1] and said[1]:find("objets gris"), "le rat signale les gris")
A:Greet()
assert(#said == 1, "une seule fois par session")
