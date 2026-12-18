-- Bag Rat : tests de l'interface (codeur 2) avec le simulateur : fenêtres, boutons, pas de saut, cadenas, banque.
local S = Sim()

local function check(cond, msg) if not cond then error(msg, 2) end end

local function fresh(opts)
    S.errors, S.chat = {}, {}
    S:Setup(opts)
    local ns = S:LoadAddon()
    S:Login()
    S:AssertNoErrors("connexion")
    return ns, ns.BR
end

local ns, BR = fresh({ bankTabs = 2, quiver = true })

------------------------------------------------------------------------------------------------
-- 1. ouverture par les fonctions du jeu (hooks imbriqués : une seule bascule par image)
------------------------------------------------------------------------------------------------
check(not BR.UI:IsShown("inventory"), "fermée au départ")
ToggleBackpack(); S:Advance(0.05)
check(BR.UI:IsShown("inventory"), "ToggleBackpack ouvre")
ToggleAllBags(); S:Advance(0.05)
check(not BR.UI:IsShown("inventory"), "ToggleAllBags referme")
OpenAllBags(); CloseAllBags(); S:Advance(0.05)
check(not BR.UI:IsShown("inventory"), "ouvrir puis fermer dans la même image = fermé")
CloseAllBags(); OpenBackpack(); S:Advance(0.05)
check(BR.UI:IsShown("inventory"), "le dernier ordre gagne")
-- un sac de banque n'ouvre pas la fenêtre des sacs
BR.UI:Hide("inventory")
if ToggleBag then ToggleBag(7); S:Advance(0.05) end
check(not BR.UI:IsShown("inventory"), "ToggleBag(sac de banque) ignoré")
BR.UI:Show("inventory"); S:Advance(0.05)
S:AssertNoErrors("hooks")

------------------------------------------------------------------------------------------------
-- 2. boutons : gabarit du jeu, un parent par sac (SetID), OnClick du gabarit intact
------------------------------------------------------------------------------------------------
local b01 = _G.BagRatBag0Item1
check(b01, "bouton nommé BagRatBag0Item1")
check(b01._isTemplate == "ContainerFrameItemButtonTemplate", "gabarit ContainerFrameItemButtonTemplate")
check(b01:GetID() == 1 and b01:GetParent():GetID() == 0, "SetID(slot) et parent SetID(bag)")
check(b01:GetBagID() == 0, "GetBagID du gabarit lit le parent")
check(b01._icon == 134414 or b01._icon ~= nil, "icône posée")
check(b01:IsShown(), "pierre de foyer visible")
local onClick = b01:GetScript("OnClick")
-- tous les boutons de l'inventaire sont pré-créés (16+18+14+14+16+14)
local n = 0
for bag = 0, 5 do
    for slot = 1, 18 do if _G["BagRatBag" .. bag .. "Item" .. slot] then n = n + 1 end end
end
check(n == 92, "92 boutons pré-créés (vu " .. n .. ")")

------------------------------------------------------------------------------------------------
-- 3. place libre : un bouton par type de sac (vue catégories), vrai emplacement vide
------------------------------------------------------------------------------------------------
local win = BR.UI.windows.inventory
local freeSec
for _, sec in ipairs(win.plan.sections) do if sec.key == "free" then freeSec = sec end end
check(freeSec and freeSec.kinds[1] == "normal", "place libre : « normal » d'abord")
local kinds = table.concat(freeSec.kinds, ",")
check(kinds == "normal,quiver,reagent", "un bouton par type de sac (vu " .. kinds .. ")")
local fb = win.placed[freeSec.ids[1]]
check(fb and fb.brFree and fb.brFree > 1 and fb.brFreeText:GetText():find("×"), "compte ×N sur le bouton libre")
check(BR.Data:GetItem(fb.brBag, fb.brSlot) == nil, "le bouton libre est un emplacement vide")

------------------------------------------------------------------------------------------------
-- 4. incrémental : ITEM_LOCK / recharge / argent ne déplacent rien
------------------------------------------------------------------------------------------------
local sp = S.stats.setPoint
BR:Fire("ITEM_LOCK", 0, 1)
BR:Fire("COOLDOWNS")
BR:Fire("MONEY")
check(S.stats.setPoint == sp, "ITEM_LOCK/COOLDOWNS/MONEY : aucun SetPoint")
-- même liste : contenu seulement
sp = S.stats.setPoint
BR:Fire("BAGS_CHANGED", { [0] = true })
check(S.stats.setPoint - sp <= 1, "même liste : pas de remise en page")

------------------------------------------------------------------------------------------------
-- 5. pas de saut sous la souris après un clic ; libéré en sortant de la fenêtre
------------------------------------------------------------------------------------------------
S.mouseOver = BagRatInventoryFrame
b01:GetScript("OnMouseDown")(b01, "LeftButton")      -- clic sur un objet
sp = S.stats.setPoint
S:Loot(2140, 1)                                      -- un nouvel objet arrive
S:Advance(0.1)
check(S.stats.setPoint - sp <= 1, "clic récent + survol : remise en page reportée")
check(win.deferred, "remise en page en attente")
S.mouseOver = nil
BagRatInventoryFrame:GetScript("OnLeave")(BagRatInventoryFrame)
S:Advance(0.2)
check(not win.deferred and S.stats.setPoint > sp, "en sortant : remise en page faite")
S:AssertNoErrors("souris")

------------------------------------------------------------------------------------------------
-- 6. vue sac unique, catégorie repliée
------------------------------------------------------------------------------------------------
BR.UI:SetView("single")
local placedSingle = 0
for _ in pairs(win.placed) do placedSingle = placedSingle + 1 end
check(placedSingle == 92, "sac unique : tous les emplacements (vu " .. placedSingle .. ")")
check(win.plan.sections[2] and win.plan.sections[2].special, "carquois séparé")
BR.UI:SetView("categories")
local h1 = win.headers[1]
local key = h1.key
h1:Click()
check(BagRatDB.settings.collapsed[key], "clic sur l'en-tête : catégorie repliée")
check(win.plan.sections[1].collapsed and #win.plan.sections[1].ids == 0, "repliée = en-tête seul")
h1:Click()
check(not BagRatDB.settings.collapsed[key], "dépliée")
S:AssertNoErrors("vues")

------------------------------------------------------------------------------------------------
-- 7. recherche partagée : alpha seulement, les deux cases synchronisées
------------------------------------------------------------------------------------------------
sp = S.stats.setPoint
BR.UI:SetSearch("pierre")
check(S.stats.setPoint == sp, "la recherche ne remet rien en page")
check(b01:GetAlpha() == 1, "la pierre de foyer correspond")
check(_G.BagRatBag0Item3:GetAlpha() == 0.25, "le pain est estompé")
check(BagRatBankFrameSearch:GetText() == "pierre", "case de la banque synchronisée")
BR.UI:SetSearch("")
check(_G.BagRatBag0Item3:GetAlpha() == 1, "recherche vidée")

------------------------------------------------------------------------------------------------
-- 8. mode cadenas : attrape-clic par-dessus, OnClick du gabarit jamais touché
------------------------------------------------------------------------------------------------
BR.UI:SetLockMode(true)
check(BR.UI:GetLockMode() and b01.brCatch:IsShown(), "attrape-clic visible")
_G.BagRatBag0Item3.brCatch:Click()
check(BR.Locks:IsLocked(0, 3, 4540), "clic en mode cadenas : verrouillé")
check(_G.BagRatBag0Item3.brLock:IsShown(), "cadenas affiché")
BR.UI:SetLockMode(false)
check(not b01.brCatch:IsShown(), "attrape-clic caché")
check(b01:GetScript("OnClick") == onClick, "OnClick du gabarit intact")

------------------------------------------------------------------------------------------------
-- 9. boutons d'en-tête : ceux du codeur 2 + ceux ajoutés par AddHeaderButton
------------------------------------------------------------------------------------------------
local clicked
BR.UI:AddHeaderButton("test", { icon = 133784, tooltip = "Test", order = 99, where = "inventory",
    onClick = function(_, btn, which) clicked = which end })
local hb = win.hbuttons.test
check(hb and hb:IsShown(), "bouton ajouté visible")
hb:Click("LeftButton")
check(clicked == "inventory", "onClick(self, bouton, which)")
check(not (BR.UI.windows.bank.hbuttons.test and BR.UI.windows.bank.hbuttons.test:IsShown()), "where=inventory : pas dans la banque")
check(win.hbuttons.view and win.hbuttons.lock, "vue + cadenas présents")

------------------------------------------------------------------------------------------------
-- 10. banque : onglets avec leur icône, jamais de « ? »
------------------------------------------------------------------------------------------------
S:OpenBank()
local bw = BR.UI.windows.bank
check(bw.frame:IsShown(), "fenêtre banque")
check(BankFrame:IsShown() and BankFrame:GetParent() ~= UIParent, "BankFrame visible mais reparenté")
local icons = {}
for i, b in ipairs(bw.bagBar.buttons) do if b:IsShown() then icons[i] = b.icon:GetTexture() end end
check(icons[1] ~= nil and icons[2] ~= nil, "icônes des onglets")
for _, b in ipairs(win.bagBar.buttons) do check(b.icon:GetTexture() ~= nil, "icône de sac jamais nil") end
check(_G.BagRatBag6Item1 and _G.BagRatBag6Item1:GetParent():GetID() == 6, "boutons de la banque (onglet 1 = sac 6)")
-- fermer la fenêtre banque ferme la banque
bw.frame:Hide()
S:Advance(0.1)
S:CloseBank()
check(BankFrame:GetParent() == UIParent, "BankFrame remis à sa place à la fermeture")
S:AssertNoErrors("banque")

------------------------------------------------------------------------------------------------
-- 11. combat : pas de création de bouton ; rattrapé à la sortie
------------------------------------------------------------------------------------------------
S:EnterCombat()
S:SetBag(5, 20, 0, 4500)                              -- sac plus grand équipé en combat
S:Put(5, 20, 2589, 1)
S:Fire("BAG_UPDATE", 5); S:Fire("BAG_UPDATE_DELAYED"); S:Advance(0.2)
check(_G.BagRatBag5Item20 == nil, "aucun bouton créé en combat")
S:LeaveCombat(); S:Advance(0.1)
check(_G.BagRatBag5Item20 ~= nil and _G.BagRatBag5Item20:IsShown(), "créé et posé à la sortie du combat")
S:AssertNoErrors("combat")

check(BR.UI.stats.count > 0, "temps de mise en page mesurés")
