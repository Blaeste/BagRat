-- Bag Rat : test d'intégration avec le simulateur (tout le .toc chargé, scénarios de jeu). Écrit par le leader.
local S = Sim()

local function fresh(opts, saved)
    S.errors, S.chat = {}, {}
    S:Setup(opts)
    local ns = S:LoadAddon(saved)
    S:Login()
    S:AssertNoErrors("connexion")
    return ns, ns.BR
end

local function check(cond, msg) if not cond then error(msg, 2) end end

------------------------------------------------------------------------------------------------
-- 1. chargement, connexion, base de données, ouverture des sacs par la touche B
------------------------------------------------------------------------------------------------
local ns, BR = fresh()
check(BR and BR.UI and BR.Data and BR.Categories and BR.Search and BR.Locks and BR.Sort, "tous les modules existent")
check(type(BagRatDB) == "table" and BagRatDB.settings and BagRatDB.settings.view == "categories", "BagRatDB avec défauts, vue catégories")
check(BR.char and BagRatDB.chars, "données du personnage (V2)")
local inv = BR:InventoryBags()
check(#inv == 6 and inv[1] == 0 and inv[6] == 5, "sacs 0..5")
local bank = BR:BankBags()
check(#bank >= 1 and bank[1] == 6, "banque = onglet 1 = sac 6 (Forever)")
check(BR.Data:GetBag(0) and BR.Data:GetBag(0).size == 16, "scan du sac à dos")
check(BR.Data:GetItem(0, 1) and BR.Data:GetItem(0, 1).itemID == 6948, "pierre de foyer lue")

ToggleAllBags()
S:Advance(0.1)
check(BR.UI:IsShown("inventory"), "B ouvre la fenêtre Bag Rat")
check(not ContainerFrameCombinedBags:IsVisible(), "sacs Blizzard pas visibles")
S:AssertNoErrors("ouverture")

------------------------------------------------------------------------------------------------
-- 2. anti-figement : une rafale de loot = un seul rafraîchissement, et pas de remise en page pour une pile
------------------------------------------------------------------------------------------------
local changed = 0
BR:On("BAGS_CHANGED", function() changed = changed + 1 end)
for i = 1, 25 do S:Loot(2589, 1, false) end           -- 25 BAG_UPDATE dans la même image
S:Fire("BAG_UPDATE_DELAYED")
S:Advance(0.2)
check(changed == 1, "25 BAG_UPDATE regroupés en 1 BAGS_CHANGED (vu " .. changed .. ")")

local sp = S.stats.setPoint
S:Loot(4540, 1)                                         -- complète une pile existante (pain)
S:Advance(0.2)
local delta = S.stats.setPoint - sp
check(delta <= 2, "compléter une pile ne remet pas la fenêtre en page (SetPoint: " .. delta .. ")")
S:AssertNoErrors("loot")

-- un nouvel objet : remise en page autorisée, mais une seule fois pour une rafale de 10
sp = S.stats.setPoint
for i = 1, 10 do S:Loot(2140 + 0, 1, false) end          -- dagues (non empilables) : 10 nouveaux emplacements
S:Fire("BAG_UPDATE_DELAYED"); S:Advance(0.3)
local burst = S.stats.setPoint - sp
check(burst > 0, "les nouveaux objets apparaissent")
S.burstSetPoints = burst

-- souris au-dessus de la fenêtre avec un objet au curseur : pas de saut
S.mouseOver = BagRatInventoryFrame
C_Container.PickupContainerItem(0, 1)
sp = S.stats.setPoint
S:Loot(2516, 50)                                         -- nouvelles balles
S:Advance(0.2)
check(S.stats.setPoint - sp <= 2, "pas de remise en page sous la souris quand on tient un objet")
ClearCursor(); S.mouseOver = nil
S:Fire("CURSOR_CHANGED"); S:Advance(0.6)
S:AssertNoErrors("souris")

------------------------------------------------------------------------------------------------
-- 3. bascule de vue, recherche
------------------------------------------------------------------------------------------------
BR.UI:SetView("single"); S:Advance(0.1)
check(BagRatDB.settings.view == "single", "vue sac unique enregistrée")
BR.UI:SetView("categories"); S:Advance(0.1)
local f = BR.Search:Compile("q:epic")
check(f(BR.Data:GetItem(2, 1)) == false, "Thunderfury n'est pas épique (légendaire)")
check(BR.Search:Compile("q:légendaire")(BR.Data:GetItem(2, 1)), "recherche par qualité FR")
check(BR.Search:Compile("etoffe")(BR.Data:GetItem(1, 2)), "recherche sans accents")
BR.UI:SetSearch("pierre"); S:Advance(0.1)
BR.UI:SetSearch(""); S:Advance(0.1)
S:AssertNoErrors("vue/recherche")

------------------------------------------------------------------------------------------------
-- 4. banque : fenêtre Bag Rat, BankFrame Blizzard jamais caché (sinon la banque se ferme)
------------------------------------------------------------------------------------------------
S:OpenBank()
check(BR.atBank, "BR.atBank")
check(BR.UI:IsShown("bank"), "fenêtre banque ouverte")
check(BankFrame:IsShown(), "BankFrame n'est pas caché (Hide fermerait la banque)")
check(BankFrame:GetParent() ~= UIParent, "BankFrame reparenté hors de la vue")
check(S.atBank, "la banque est restée ouverte")
local bag6 = BR.Data:GetBag(6)
check(bag6 and bag6.size == 48 and bag6.icon, "onglet 1 lu, icône non nil")
S:CloseBank()
check(not BR.UI:IsShown("bank"), "fenêtre banque fermée")
S:AssertNoErrors("banque")

------------------------------------------------------------------------------------------------
-- 5. verrous + tri : le verrou ne bouge pas, rien d'incompatible dans un sac spécial, fin propre
------------------------------------------------------------------------------------------------
ns, BR = fresh({ quiver = true })
S:Loot(2512, 200); S:Loot(2512, 200); S:Loot(2512, 120)   -- flèches : carquois plein + débordement
S:Advance(0.2)
BR.Locks:Toggle(0, 3, false)                               -- verrouille le pain (0:3)
check(BR.Locks:IsLocked(0, 3, 4540), "verrou posé")
local before = S:Get(0, 3)
S.pickups = 0; S.badMoves = 0
S:Slash("/bagrat sort")
S:Advance(25)
check(S:Get(0, 3) == before, "l'emplacement verrouillé n'a pas bougé")
check(S.badMoves == 0, "aucun objet incompatible proposé à un sac spécial")
check(S.cursor == nil, "curseur vide à la fin")
check(S.pickups < 400, "pas de tri sans fin (" .. S.pickups .. " prises)")
check(S.serverSorts == nil or S.serverSorts == 0, "verrous présents : pas de tri serveur")
-- deuxième tri : rien à faire
S.pickups = 0
S:Slash("/bagrat sort"); S:Advance(25)
check(S.pickups == 0, "re-trier un sac trié ne bouge rien (" .. S.pickups .. ")")
S:AssertNoErrors("tri")

BagRatDB.settings.sortMode = "server"
-- sans verrou, mode serveur : un clic = un tri serveur, anti-rebond
BR.Locks:Toggle(0, 3, false)
S.serverSorts = 0
S:Slash("/bagrat sort"); S:Slash("/bagrat sort"); S:Advance(0.5)
check(S.serverSorts == 1, "tri serveur une seule fois (anti-rebond) : " .. S.serverSorts)

-- combat : aucun appel protégé
S:EnterCombat()
S.protectedInCombat = 0
BR.Locks:Toggle(0, 3, false)
S:Slash("/bagrat sort"); S:Advance(5)
check(S.protectedInCombat == 0, "aucun déplacement d'objet en combat")
S:LeaveCombat()
S:AssertNoErrors("combat")

------------------------------------------------------------------------------------------------
-- 6. marchand : vendre les gris (jamais automatique, verrous respectés, aucune suppression)
------------------------------------------------------------------------------------------------
ns, BR = fresh()
S:Put(0, 9, 4865, 1); S:Put(0, 10, 5371, 3); S:Put(0, 11, 9999, 1)   -- 2 gris vendables + 1 gris sans valeur
S:Fire("BAG_UPDATE", 0); S:Fire("BAG_UPDATE_DELAYED"); S:Advance(0.2)
BR.Locks:Toggle(0, 10, false)                                        -- l'écaille est protégée
S.sold = nil
S:OpenMerchant()
S:Advance(1)
check(S.sold == nil, "rien n'est vendu tout seul à l'ouverture du marchand")
check(BR.Actions and BR.Actions.SellJunk, "BR.Actions:SellJunk existe")
BR.Actions:SellJunk()
S:Advance(3)
local soldSet = {}
for _, id in ipairs(S.sold or {}) do soldSet[id] = true end
check(soldSet[3300] and soldSet[4865], "les gris non verrouillés sont vendus")
check(not soldSet[5371], "le gris verrouillé n'est pas vendu")
check(S:Get(0, 11) ~= nil, "le gris sans valeur n'est ni vendu ni détruit")
check(not S.deleted, "aucune suppression")
S:CloseMerchant()
S:AssertNoErrors("marchand")

------------------------------------------------------------------------------------------------
-- 7. dépôt des composants à la banque
------------------------------------------------------------------------------------------------
local lockedSave = BR.Locks:IsLocked(0, 10, 5371)
BR.Locks:Toggle(0, 10, false)                         -- aucun cadenas : le dépôt du jeu est permis
check(BR.Locks:Count() == 0, "plus aucun verrou")
S:OpenBank()
S.autoDeposits = 0
BR.Actions:DepositReagents()
S:Advance(1)
check(S.autoDeposits == 1, "dépôt via C_Bank.AutoDepositItemsIntoBank")
BR.Locks:Toggle(0, 10, false)                         -- remet le verrou pour le test de rechargement
S:CloseBank()

------------------------------------------------------------------------------------------------
-- 8. données V2, rechargement avec les SavedVariables, commandes
------------------------------------------------------------------------------------------------
local saved = BagRatDB
local realm = saved.chars and next(saved.chars)
check(realm, "BagRatDB.chars[realm]")
local me = saved.chars[realm] and next(saved.chars[realm])
check(me and saved.chars[realm][me].bags and saved.chars[realm][me].bags[0], "sacs du perso enregistrés pour la V2")
ns, BR = fresh(nil, saved)
check(BR.Locks:IsLocked(0, 10, 5371), "le verrou survit au rechargement")
S:Slash("/bagrat"); S:Advance(0.1)
S:Slash("/br options"); S:Advance(0.1)
S:Slash("/bagrat stats"); S:Advance(0.1)
S:AssertNoErrors("commandes")
check(type(BagRat_OnCompartmentClick) == "function", "compartiment d'addons")
check(BagRatMinimapButton, "bouton minimap nommé pour MiniDock")

------------------------------------------------------------------------------------------------
-- 9. corrections après relecture
------------------------------------------------------------------------------------------------
-- 9a. un carquois de rechange rangé dans le sac n'est jamais proposé au carquois équipé
ns, BR = fresh({ quiver = true })
S:Put(0, 12, 2101, 1); S:Put(0, 13, 2512, 200)
S:Fire("BAG_UPDATE", 0); S:Fire("BAG_UPDATE_DELAYED"); S:Advance(0.2)
BR.Locks:Toggle(0, 1, false)                 -- un verrou : tri Bag Rat (pas serveur)
S.badMoves = 0
S:Slash("/bagrat sort"); S:Advance(25)
check(S.badMoves == 0, "carquois rangé : aucun mouvement refusé (" .. S.badMoves .. ")")
check(S.cursor == nil, "curseur vide")

-- 9b. option coupée : le sac de composants (emplacement 5) n'est pas touché par le tri Bag Rat
check(BagRatDB.settings.sortReagentBag == true, "sac de composants rangé par défaut")
BagRatDB.settings.sortReagentBag = false
local before5 = S:Snapshot({ 5 })
S:Put(5, 3, 118, 1); S:Fire("BAG_UPDATE", 5); S:Fire("BAG_UPDATE_DELAYED"); S:Advance(0.2)
before5 = S:Snapshot({ 5 })
S:Slash("/bagrat sort"); S:Advance(25)
check(S:Snapshot({ 5 }) == before5, "sac de composants inchangé par le tri")
BagRatDB.settings.sortReagentBag = true
S:Slash("/bagrat sort"); S:Advance(25)
check(S:Snapshot({ 5 }) ~= before5 and S.cursor == nil, "option remise : le sac de composants est rangé")
S:AssertNoErrors("sac de composants")

-- 9c. objet inconnu du serveur : pas de relecture sans fin
ns, BR = fresh()
local n = 0
BR:On("BAGS_CHANGED", function() n = n + 1 end)
S.itemsUnknown[2140] = true
S:Fire("BAG_UPDATE", 0); S:Fire("BAG_UPDATE_DELAYED")
S:Advance(5)
check(n <= 5, "objet inconnu : " .. n .. " rafraîchissements en 5 s (attendu : quelques-uns)")
S.itemsUnknown[2140] = nil
S:AssertNoErrors("objet inconnu")

-- 9d. le petit mot du rat sort à la première ouverture
S.chat = {}
ToggleAllBags(); S:Advance(0.2)
local said = false
for _, m in ipairs(S.chat) do if m:find("gris") then said = true end end
check(said, "message « Ton rat a trouvé N objets gris »")

-- 9e. /bagrat reset remet l'échelle tout de suite
BagRatDB.settings.scale = 1.4
BR.UI:Refresh("inventory", true)
check(BagRatInventoryFrame:GetScale() == 1.4, "échelle appliquée sans réouverture")
S:Slash("/bagrat reset"); S:Advance(0.1)
check(BagRatInventoryFrame:GetScale() == 1, "reset : échelle 1 tout de suite")

-- 9f. dépôt : avec un cadenas, pas de dépôt automatique du jeu
BR.Locks:Toggle(0, 1, false)
S:OpenBank(); S.autoDeposits = 0
BR.Actions:DepositReagents(); S:Advance(3)
check(S.autoDeposits == 0, "un cadenas existe : dépôt un par un, pas AutoDeposit")
S:CloseBank()
S:AssertNoErrors("corrections")

-- 9g. Bagnon chargé : Bag Rat ne prend ni les sacs ni la banque, et le dit une fois
S.loadedAddons = { Bagnon = true }
ns, BR = fresh()
local told = false
for _, m in ipairs(S.chat) do if m:find("Bagnon") then told = true end end
check(told, "message : Bagnon est actif")
ToggleAllBags(); S:Advance(0.2)
check(not BR.UI:IsShown("inventory"), "avec Bagnon, la touche B n'ouvre pas Bag Rat")
S:OpenBank()
check(not BR.UI:IsShown("bank") and BankFrame:GetParent() == UIParent, "avec Bagnon, la banque n'est pas prise")
S:CloseBank()
S:Slash("/bagrat"); S:Advance(0.1)
check(BR.UI:IsShown("inventory"), "/bagrat ouvre quand même Bag Rat")
S.loadedAddons = nil
S:AssertNoErrors("Bagnon")
