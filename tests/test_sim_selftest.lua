-- vérifie le simulateur lui-même (indépendant de l'addon)
local S = Sim()
S:Setup()
assert(C_Container.GetContainerNumSlots(6) == 48, "onglet de banque 1 = sac 6, 48 places")
local info = C_Container.GetContainerItemInfo(0, 1)
assert(info and info.itemID == 6948 and info.stackCount == 1)
-- échange par le curseur
C_Container.PickupContainerItem(0, 1)
assert(GetCursorInfo() == "item")
C_Container.PickupContainerItem(0, 10)
assert(S.cursor == nil)
assert(S:Get(0, 10).id == 6948 and S:Get(0, 1) == nil)
assert(S:Get(0, 10).locked, "verrou serveur bref")
S:Advance(0.1)
assert(not S:Get(0, 10).locked)
-- fusion de piles
S:Put(0, 11, 2589, 15)
C_Container.PickupContainerItem(0, 5)   -- 7 étoffes
C_Container.PickupContainerItem(0, 11)  -- 15 -> 20, reste 2
S:Advance(0.1)
assert(S:Get(0, 11).count == 20 and S:Get(0, 5).count == 2, "fusion partielle")
-- sac spécial : refuse un objet incompatible
S:Setup({ quiver = true })
C_Container.PickupContainerItem(0, 1)
C_Container.PickupContainerItem(3, 1)
assert(S.badMoves == 1 and S:Get(0, 1).id == 6948, "le carquois refuse la pierre de foyer")
-- loot : regroupement d'événements
local f = CreateFrame("Frame"); local n = 0
f:RegisterEvent("BAG_UPDATE"); f:SetScript("OnEvent", function() n = n + 1 end)
S:Loot(2512, 20)
assert(n == 1 and S:Get(3, 1).id == 2512, "les flèches vont dans le carquois")
-- minuteurs
local hit = false
C_Timer.After(0.5, function() hit = true end)
S:Advance(0.4); assert(not hit); S:Advance(0.2); assert(hit)
-- vente
S:Setup(); S.atMerchant = true
local m = S.money
C_Container.UseContainerItem(0, 4)   -- 2 pattes de lapin à 4 pc
assert(S.money == m + 8 and S:Get(0, 4) == nil)
S:AssertNoErrors()
