# Bag Rat — architecture V1 (contrat entre codeurs)

Addon WoW **Forever** (`## Interface: 16001`, `WOW_PROJECT_ID == 18`, client « Mainline » moderne).
Remplaçant complet des sacs et de la banque. SavedVariables : `BagRatDB`.
Ce fichier est **le contrat**. Si tu as besoin de changer une signature, écris-le dans ta note et préviens le leader ;
ne modifie jamais le fichier d'un autre codeur.

## Faits Forever vérifiés (cache BagBrother de l'utilisateur, lecture seule)

- Sacs portés : `0` (sac à dos) à `NUM_TOTAL_EQUIPPED_BAG_SLOTS` (= 5 sur ce client ; le sac 5 existe, 14 places).
  Repli : `NUM_BAG_SLOTS`. Trousseau : `BR:Keyring()` (**-1 sur Forever**, le numéro de l'ancienne banque), si `HasKey()` ou s'il contient une clé.
- **Banque = onglets modernes** : le sac `6` est « Onglet 1 » (48 places, `bankType 0`). Aucun objet dans `BANK_CONTAINER (-1)`.
  Liste des onglets : `C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)` → `{ID, name, icon, depositFlags}`.
  Repli si l'API manque : anciens sacs `BANK_CONTAINER` + `NUM_BANKBAGSLOTS`. Toujours **détecter** (`if C_Bank and C_Bank.X then`).
  C'est la cause des « ? » de Bagnon : ne jamais afficher une icône de sac nil → repli `134400` (sac) ou l'icône de l'onglet.
- Tri serveur : `C_Container.SortBags()`, banque : `C_Container.SortBank(Enum.BankType.Character)` ou `C_Container.SortBankBags()`.
- Dépôt : `C_Bank.AutoDepositItemsIntoBank(Enum.BankType.Character)` si présent.
- Clic droit à la banque : `C_Container.UseContainerItem(bag, slot, nil, Enum.BankType.Character)`.
- Boutons d'objets : `CreateFrame("ItemButton", name, bagParent, "ContainerFrameItemButtonTemplate")`,
  `bagParent:SetID(bag)` (un cadre parent par sac), `button:SetID(slot)`.
- Masquer Blizzard : les `ContainerFrameN` / `ContainerFrameCombinedBags` → reparentés vers un cadre caché ;
  `BankFrame` → **ne pas le cacher** (cela ferme la banque) : le reparenter vers un cadre minuscule (`SetScale(0.001)`).
  Événement banque : `PLAYER_INTERACTION_MANAGER_FRAME_SHOW/HIDE` avec `Enum.PlayerInteractionType.Banker`, plus `BANKFRAME_OPENED/CLOSED`.
- Infos objet : `C_Container.GetContainerItemInfo(bag, slot)` → table `{iconFileID, stackCount, isLocked, quality, isReadable,
  hasLoot, hyperlink, isFiltered, hasNoValue, itemID, isBound}` ; `C_Item.GetItemInfoInstant(id)` ; `C_Item.GetItemInfo(link)`
  (peut être `nil` au début → `GET_ITEM_INFO_RECEIVED`) ; `C_Container.GetContainerItemQuestInfo(bag, slot)` ;
  `C_NewItems.IsNewItem(bag, slot)` ; `C_Container.GetContainerNumFreeSlots(bag)` → `free, family` ;
  `C_Item.GetItemFamily(id)` ; `C_Item.GetDetailedItemLevelInfo(link)`.

**Interdit** : copier du code de Bagnon/BagBrother (lecture d'API seulement), toucher aux addons installés.

## Règles communes

- En-tête de chaque fichier : `local ADDON, ns = ...` puis `local BR = ns.BR` et `local L = ns.L`.
- Aucune globale sauf : `BagRatDB`, `SLASH_BAGRAT1/2`, `SlashCmdList.BAGRAT`, `BagRat_OnCompartmentClick`,
  et les **noms de cadres** `BagRat*` (nécessaires aux gabarits et à MiniDock).
- Textes : clé = texte **français** dans le code (`L["..."]`), traduction anglaise dans **ton** fichier de locale
  (`Locales\enUS_Core.lua`, `enUS_UI.lua`, `enUS_Features.lua`). Ton sobre et drôle, mais clair (« Ton rat a trouvé 3 objets gris »).
- **Jamais de fonction protégée en combat** : tout ce qui déplace / utilise / trie / vend vérifie `InCombatLockdown()`
  et s'arrête net avec un message. Aucune suppression d'objet, nulle part (`DeleteCursorItem` interdit).
- Performance : jamais de travail par objet dans un `OnUpdate` permanent. Les événements en rafale sont **regroupés**.
- API absentes : toujours tester l'existence (`C_Bank and C_Bank.Foo`) et dégrader proprement.
- Syntaxe : `python "C:\Eso strat\earn\LabRats2-Reformulate\hammer-and-dust-1.5.1\tools\luacheck_lite.py" BagRat`
  (faux positifs connus : globales voulues ci-dessus).
- Tests hors jeu : Lua 5.1 via Python `lupa` (`from lupa import luajit21`). Le simulateur `tools/sim/` (fait par le leader)
  charge tout le `.toc` avec une fausse API WoW. Tes tests unitaires : `tests/test_<ton_domaine>.lua`, lancés par
  `python tools/run_tests.py` (chaque test = fichier Lua qui fait `error()` en cas d'échec).

## Ordre du .toc (fichier du leader)

```
Locale.lua            (leader, partagé)
Locales\enUS_Core.lua (codeur 1)
Locales\enUS_UI.lua   (codeur 2)
Locales\enUS_Features.lua (codeur 3)
Core.lua         (codeur 1)
Data.lua         (codeur 1)
Categories.lua   (codeur 1)
Search.lua       (codeur 1)
Theme.lua        (partagé, lecture seule : kit ns.Kit d'AuraGrid)
ItemButton.lua   (codeur 2)
Layout.lua       (codeur 2)
Frame.lua        (codeur 2)
Blizzard.lua     (codeur 2)
Locks.lua        (codeur 3)
Sort.lua         (codeur 3)
Actions.lua      (codeur 3 : vendre les gris, déposer les composants)
Options.lua      (codeur 3)
Minimap.lua      (codeur 3)
```
Le chargement se fait dans cet ordre, mais **tout le travail se fait à `PLAYER_LOGIN`** ou plus tard : à ce moment tous
les modules existent. N'appelle pas un autre module au chargement du fichier.

## Codeur 1 — Données et moteur (`Core.lua`, `Data.lua`, `Categories.lua`, `Search.lua`)

### Core.lua
```lua
ns.BR = BR                      -- créé ici, avant tout le reste
BR.VERSION = "0.1.0"
BR.IsForever = (WOW_PROJECT_ID == 18)
BR.Print(msg)                   -- "|cffc9a66bBag Rat|r : msg" dans le chat
BR.db                           -- = BagRatDB après ADDON_LOADED (avec défauts)
BR.char                         -- = BagRatDB.chars[realm][name] (données V2 + verrous de CE perso)
BR:On(message, fn)              -- abonnement à un message interne ; fn(message, ...)
BR:Fire(message, ...)           -- diffuse un message interne (appel direct, synchrone)
BR:InventoryBags()  -> {0,1,2,3,4,5[,KEYRING]}   (liste triée, calculée à la demande)
BR:BankBags()       -> {6,7,...} onglets achetés, ou repli anciens sacs ; {} si rien
BR:IsBankBag(bag)   -> bool
BR.atBank           -- bool, vrai entre ouverture et fermeture de la banque
BR.atMerchant       -- bool
BR:After(sec, fn)   -- C_Timer.After protégé (pcall + message d'erreur unique)
```
Défauts de `BagRatDB` :
```lua
BagRatDB = {
  version = 1,
  settings = {
    view = "categories",      -- ou "single" (sac unique)
    showNew = true,           -- surbrillance des nouveaux objets
    dimJunk = true,           -- gris grisés
    sortMode = "addon",       -- "addon" (tri Bag Rat) | "server" (tri du jeu, seulement sans verrou)
    reverseSort = false,
    sortReagentBag = true,    -- le tri range aussi le sac de composants
    columns = 10, iconSize = 37, scale = 1,
    lang = "auto", minimap = true, minimapAngle = 200,
    replaceBags = true, replaceBank = true,
    collapsed = {},           -- [catKey] = true : catégorie repliée
    pos = {},                 -- pos.inventory / pos.bank = {point, x, y}
  },
  chars = {},                 -- [realm][name] = voir V2 ci-dessous
}
```
Structure **V2** (écrite dès la V1, pas encore affichée) : `BagRatDB.chars[realm][name] = { class, faction, level, money,
updated = time(), bags = { [bag] = { size, family, link, items = { [slot] = "itemID;count" ou lien court } } },
bank = { [bag] = {...} , tabs = { {ID, name, icon} } }, lockedSlots = { ["bag:slot"] = itemID }` (0.2.2 : jamais sur une place vide, voir `Locks:Clean`)`, lockedItems = { [itemID] = true } }`.
Les verrous de **ce** personnage vivent dans `BR.char.lockedSlots / lockedItems` (codeur 3 les lit/écrit).

**Regroupement des événements (anti-figement)** — c'est le cœur de la promesse « ne fige pas le jeu » :
- `BAG_UPDATE(bag)` → marque `dirty[bag] = true`, rien d'autre.
- `BAG_UPDATE_DELAYED` (ou, au pire, un minuteur de 0,05 s) → **un seul** `BR:Fire("BAGS_CHANGED", dirtySet)` puis vide `dirty`.
- `ITEM_LOCK_CHANGED(bag, slot)` → `BR:Fire("ITEM_LOCK", bag, slot)` (le bouton seul se met à jour, pas de mise en page).
- `BAG_UPDATE_COOLDOWN` → `Fire("COOLDOWNS")`. `QUEST_ACCEPTED/QUEST_REMOVED/UNIT_QUEST_LOG_CHANGED` → tous les sacs sales.
- `BAG_NEW_ITEMS_UPDATED` → `Fire("NEW_ITEMS")`. `PLAYER_MONEY` → `Fire("MONEY")`.
- Banque : à l'ouverture `BR.atBank = true; Fire("BANK_OPENED")`, à la fermeture `Fire("BANK_CLOSED")`.
  `PLAYERBANKSLOTS_CHANGED`, `BANK_TABS_CHANGED`, `BANK_TAB_SETTINGS_UPDATED` → sacs de banque sales.
- Marchand : `MERCHANT_SHOW/CLOSED` → `BR.atMerchant` + `Fire("MERCHANT_OPENED"/"MERCHANT_CLOSED")`.
- `PLAYER_LOGIN` → `Fire("LOGIN")` (tous les modules s'initialisent sur ce message), puis un premier scan complet.
- `PLAYER_REGEN_DISABLED/ENABLED` → `Fire("COMBAT", true/false)`.

### Data.lua
```lua
BR.Data:ScanBag(bag)          -- relit un sac (appelé par Core pour chaque sac sale AVANT de diffuser BAGS_CHANGED)
BR.Data:GetBag(bag) -> { bag, size, family, free, kind, icon, name, link, slots = { [slot] = rec|false } }
   -- kind : "backpack","bag","quiver","ammo","soul","herb","enchant","engineering","mining","leather","gem",
   --        "keyring","reagent","bank","special" ; icon jamais nil
BR.Data:GetItem(bag, slot) -> rec ou nil (emplacement vide)
BR.Data:AllSlots(bags) -> itérateur (bag, slot, rec|nil) dans l'ordre physique
BR.Data:FreeSpace(bags) -> free, total, freeByKind = { [kind] = {free,total} }
```
`rec` (une table **réutilisée** par emplacement, pas recréée à chaque scan) :
`{ bag, slot, itemID, link, icon, count, quality, locked, isBound, noValue, readable, name, ilvl, reqLevel, classID, subClassID,
   equipLoc, sellPrice, maxStack, family, isQuest, questID, questActive, isNew, isJunk, pending }`
- `pending = true` si `C_Item.GetItemInfo` a renvoyé nil : Data écoute `GET_ITEM_INFO_RECEIVED` et remet le sac en sale (regroupé).
- `isJunk = quality == 0 and not noValue` (Enum.ItemQuality.Poor).
- Données V2 : Data recopie le sac dans `BR.char.bags/bank` (format court) à chaque scan, sans coût notable.

### Categories.lua
```lua
BR.Categories.list -> { {key="new", label="Nouveaux"}, {key="equipment", label="Équipement"}, {key="consumable", label="Consommables"},
   {key="reagent", label="Composants / métiers"}, {key="quest", label="Quête"}, {key="ammo", label="Munitions"},
   {key="recipe", label="Recettes"}, {key="container", label="Sacs"}, {key="keys", label="Clés"},
   {key="misc", label="Divers"}, {key="junk", label="Gris"} }        -- ordre d'affichage
BR.Categories:Get(rec) -> key   -- rapide, pur, sans appel d'API
```
Règles : `new` si `rec.isNew and settings.showNew` ; `quest` si `isQuest` ou classID 12 ; `junk` si `isJunk` ;
équipement = classID 2 (arme) / 4 (armure) avec `equipLoc ~= ""` ; consommables 0 ; composants 7 (Tradeskill) + 5 (Reagent) ;
munitions 6 ; recettes 9 ; sacs 1 ; clés 13 ; sinon `misc`. Labels traduits à l'affichage par `L[label]`.

### Search.lua
```lua
BR.Search:Compile(text) -> fn(rec) -> bool   -- nil si texte vide (= tout correspond) ; mise en cache du dernier texte
```
Syntaxe (insensible à la casse **et aux accents**) : mots simples = nom contient ; plusieurs mots = ET ; `|` = OU ;
`q:épique` / `q:epic` / `q:4` (noms FR et EN des qualités) ; `ilvl>=60`, `ilvl<20`, `ilvl:60` ;
`t:arme` (`itemType`/`itemSubType` localisés) ; `s:tête` / `s:head` (emplacement via `_G[equipLoc]`) ;
mots-clés `nouveau/new`, `quête/quest`, `gris/junk`, `lié/bound`, `verrou/locked` (via `BR.Locks:IsLocked` si présent).
Pur, sans API (sauf `_G` pour les noms d'emplacements) → **tests unitaires obligatoires** `tests/test_search.lua`, `tests/test_categories.lua`.

## Codeur 2 — Interface (`ItemButton.lua`, `Layout.lua`, `Frame.lua`, `Blizzard.lua`)

### Fenêtres
Deux fenêtres de même classe : `BR.UI.inventory` (`BagRatInventoryFrame`) et `BR.UI.bank` (`BagRatBankFrame`), look « jeu de base »
via `ns.Kit` (pierre, cadre de métal). Déplaçables, **restent dans l'écran** (`SetClampedToScreen(true)`), position dans `settings.pos`.
Une seule **barre de recherche partagée** : taper dans l'une filtre les deux (`BR.UI:SetSearch(text)` → `Fire("SEARCH_CHANGED", text)`).
Barre du haut : logo, titre, recherche, boutons d'en-tête. Bas : argent, **jauge de place libre avec un petit rat** (« 12 / 80 »),
barre des sacs (icônes correctes, onglets de banque avec leur vraie icône, jamais « ? »).
```lua
BR.UI:Toggle(which) / :Show(which) / :Hide(which)    -- which = "inventory" | "bank"
BR.UI:IsShown(which)
BR.UI:SetView(view)            -- "categories" | "single" ; enregistre settings.view ; remise en page
BR.UI:Refresh(which, full)     -- full=true force la remise en page
BR.UI:AddHeaderButton(id, def) -- API pour le codeur 3 ; def = { icon=, tooltip=fn|string, onClick=fn(self, mouseBtn, which),
                               --   where = "inventory"|"bank"|"both", shown = fn(which) -> bool, order = n }
BR.UI:SetLockMode(on)          -- mode cadenas : un clic sur un objet appelle BR.Locks:Toggle(bag, slot, IsShiftKeyDown())
BR.UI:GetLockMode()
```
Boutons d'en-tête fournis par le codeur 2 : **bascule catégories / sac unique**, **mode cadenas**, (barre des sacs).
Fournis par le codeur 3 via `AddHeaderButton` : trier, vendre les gris (visible seulement chez le marchand),
déposer les composants (banque), options.

### ItemButton.lua
- Un cadre parent par sac (`SetID(bag)`), boutons `ContainerFrameItemButtonTemplate` (`SetID(slot)`), **réserve** réutilisée :
  jamais détruits, créés hors combat (pré-création à `LOGIN` pour tous les emplacements connus).
- Mise à jour d'un bouton = icône, nombre, bord de qualité, temps de recharge, objet de quête, nouveau (lueur),
  gris désaturé (`settings.dimJunk`), **cadenas** si `BR.Locks:IsLocked(bag, slot, itemID)`, filtre de recherche (alpha 0,25).
- `ITEM_LOCK` → met à jour ce seul bouton. `COOLDOWNS` → recharge des boutons visibles seulement.
- Mode cadenas : un petit cadre « attrape-clic » par bouton, montré seulement dans ce mode (pas de modification du OnClick
  du gabarit → **aucune taint**).
- Clic droit à la banque : garde le comportement du gabarit ; vérifier que le dépôt/retrait fonctionne avec les onglets.

### Layout.lua (anti-figement)
- Vue catégories : en-têtes de catégorie (repliables, `settings.collapsed`), grille d'objets ; les emplacements vides sont
  regroupés en **un bouton « place libre » par type de sac** (vrai emplacement vide, avec le compte « ×12 ») pour pouvoir y déposer.
- Vue sac unique : tous les emplacements dans l'ordre physique, sacs spéciaux séparés par un fin trait et leur icône.
- **Mise en page incrémentale** : calcule la liste ordonnée `(bag,slot)` par section ; si elle est identique à la précédente,
  ne fait **que** mettre à jour le contenu des boutons (pas de SetPoint). Sinon remise en page complète (une seule par lot).
- **Pas de saut sous la souris** : si la fenêtre est survolée et que le curseur tient un objet ou qu'un clic a eu lieu
  il y a moins de 0,4 s, la remise en page est reportée (contenus mis à jour sur place) jusqu'à `OnLeave` / curseur vide.
- Mesure : `debugprofilestop()` autour de la mise en page ; si > 8 ms, garde la valeur max dans `BR.UI.stats` (vu par `/bagrat stats`).

### Blizzard.lua
- Si `settings.replaceBags` : `hooksecurefunc` sur `ToggleAllBags`, `OpenAllBags`, `CloseAllBags`, `ToggleBackpack`, `OpenBackpack`,
  `CloseBackpack`, `ToggleBag`, `OpenBag`, `CloseBag` → ouvre/ferme `BR.UI.inventory` ; les cadres de sacs Blizzard sont
  reparentés vers un cadre caché (écrit **ton propre** code). Pas d'écrasement de fonctions globales Blizzard.
- Si `settings.replaceBank` : à l'ouverture de la banque, `BankFrame` reparenté vers un cadre minuscule (jamais `Hide`),
  `BR.UI.bank` + inventaire affichés ; à la fermeture, tout est remis.
- Échap ferme les fenêtres (`tinsert(UISpecialFrames, "BagRatInventoryFrame")`, idem banque).

## Codeur 3 — Fonctionnalités (`Locks.lua`, `Sort.lua`, `Actions.lua`, `Options.lua`, `Minimap.lua`)

### Locks.lua
```lua
BR.Locks:IsLocked(bag, slot, itemID) -> bool   -- verrou d'emplacement OU d'objet
BR.Locks:Toggle(bag, slot, byItem)              -- byItem = verrouiller l'objet partout (Maj+clic en mode cadenas)
BR.Locks:Count() -> n
```
Stockage : `BR.char.lockedSlots["bag:slot"]`, `BR.char.lockedItems[itemID]`. Après changement : `BR:Fire("LOCKS_CHANGED")`.

### Sort.lua (tri fiable)
- **Planificateur pur** `BR.Sort:Plan(snapshot) -> moves` (testé hors jeu, `tests/test_sort.lua`) :
  entrée = liste d'emplacements `{bag, slot, family(bag), itemID, count, maxStack, itemFamily, key, locked}` ;
  1) complète les piles partielles, 2) range dans l'ordre (classe, sous-classe, qualité desc., ilvl desc., nom, id),
  3) les objets compatibles vont d'abord dans les **sacs spéciaux** (carquois, sac d'âmes, herbes…), un objet non compatible
  n'y va **jamais**, 4) les emplacements/objets **verrouillés ne bougent pas et ne reçoivent rien**.
  Doit converger : appliquer le plan à l'instantané donne un état trié ; replanifier sur l'état trié donne **0 mouvement**.
- **Exécuteur** : un mouvement à la fois (`C_Container.PickupContainerItem` ×2), attend que les deux emplacements soient
  déverrouillés ; sécurités : arrêt au combat, plafond de mouvements (2 × nombre d'emplacements), délai max 20 s,
  arrêt si aucun progrès sur 2 passes, refus si le curseur tient déjà un objet, `ClearCursor()` à la fin. Message de fin.
- **Sac de composants** (sac 5, 0.4.1) : le jeu ne donne pas sa famille ; `Snapshot` lui en invente une (`2^30`). Y entre ce que
  `GetItemInfo` dit `isCraftingReagent`, ou ce qu'on y a déjà vu ; un refus du jeu est retenu pour la session. Option `sortReagentBag`.
- **Mode** : `sortMode="addon"` (défaut) → tri Bag Rat. `"server"` → `C_Container.SortBags`, seulement sans verrou.
  Le tri serveur n'est jamais relancé automatiquement (un clic = un appel ; anti-rebond 3 s). Banque : idem avec les API banque.
- Bouton d'en-tête « Trier » (inventaire et banque), clic droit = menu court : sens inverse.

### Actions.lua
- **Vendre les gris** (bouton visible seulement chez le marchand) : vend les `isJunk` non verrouillés, un par 0,15 s, s'arrête si
  le marchand ferme ou en combat ; message « Ton rat a vendu 5 objets gris pour 1 po 2 pa » (`GetCoinTextureString`).
  Jamais automatique, jamais de suppression. Au-delà de 12 objets, préviens qu'au-delà de 12 le rachat n'est pas possible.
- **Déposer les composants** (banque) : `C_Bank.AutoDepositItemsIntoBank(Enum.BankType.Character)` si présent ; sinon repli :
  dépose les composants (classID 5 et 7) non verrouillés par `UseContainerItem(bag, slot, nil, bankType)`, regroupé, hors combat.
- Message drôle et sobre à l'ouverture si des gris sont présents (une fois par session, option) : « Ton rat a trouvé 3 objets gris ».

### Options.lua, Minimap.lua, commandes
- Panneau d'options (style AuraGrid, `ns.Kit`) : vue, nouveaux objets, griser les gris, mode de tri, colonnes, taille des icônes,
  échelle, remplacer sacs / banque (après `/reload`), langue, bouton minimap.
- Bouton minimap `BagRatMinimapButton` (pour MiniDock) + `BagRat_OnCompartmentClick` : clic gauche = sacs, clic droit = options.
- `/bagrat` (`/br`) : ouvre les sacs ; `/bagrat options` ; `/bagrat sort` ; `/bagrat stats` (temps de mise en page) ; `/bagrat reset`.

## Leader
`BagRat.toc`, `Locale.lua`, `Theme.lua` (copie), logos, README, CHANGELOG, simulateur `tools/sim/`, `tools/run_tests.py`, maquettes.

## Ajouts 0.2.0

- **Tri** : `Sort:Plan` décompose chaque cycle en deux séries d'échanges indépendants ; chaque mouvement porte le contenu attendu
  (`id, count, toID, toCount`). L'exécuteur lance d'un coup tous ceux qui sont prêts (20 au plus par vérification).
- **Verrous** : `Locks:Follow(dirty)`, appelé par `BR:Flush` avant `BAGS_CHANGED`, déplace le verrou avec son objet (arrivée de moins de 2 s).
- **Place choisie** : `BR.char.place[itemID]`, `BR.char.order[catégorie]`, `BR.char.pins[fenêtre][itemID] = { key, index }` (objets verrouillés).
  Logique pure dans `Layout.Move / Hit / CapturePins`, calque de dépôt dans `Drop.lua` (aucun bouton du jeu modifié).
- **Tiroirs** : réglages `questDrawer`, `keyDrawer` ; ouverts dans `win.open`, vidé à la fermeture de la fenêtre.
- **Icônes de vente** : `Sale:Mark(rec, locked)` lit `_G.HammerAndDust` s'il existe (`DE:Compare`, `IsExcluded`), sous `pcall`.

## Ajouts 0.2.1

- **Sections de vente** : réglage `saleMode` (`off | color | sections`), `Sale:SectionOf(rec, locked)`, clés `sale_ah / sale_vendor / sale_de` (jamais épinglées).
- **Initiateurs de quête** : `rec.startsQuest` (questID non actif, ou ligne `ITEM_STARTS_QUEST` de l'infobulle).
- **Garder ou jeter** : `Need:Verdict(rec)` ; index objet -> quêtes lu dans Questie par tranches de 2 ms (`QuestieLoader`, sous `pcall`). Avis seulement.
- **Bruit du tri** : `Noise.lua`, messages `SORT_START / SORT_DONE` ; `Sound_EnableSFX` coupé puis remis (`BagRatDB.sfxOff` = à remettre).
  Le son vient de `tools/sound/make_rat.py` (synthétique).
- **Suivi** : `Track.lua`, `BR.char.tracked` ; molette par `OnMouseUp`, jamais `RegisterForClicks` (le gabarit utiliserait l'objet).
- **Niveau d'objet** : réglage `itemLevel` (`right | center | left | off`), `ItemButtons:UpdateLevel(b, rec)` lit `rec.ilvl` (Data), seulement si `Categories:IsGear(rec)`.
- **Zone colorée** (0.2.3, `saleMode="color"`) : `Sort:Snapshot` marque `tail`, `Sort:Plan` remplit ces objets depuis la fin du sac.
- **Banque de guilde** (0.3.0, `Guild.lua`) : onglet N = faux sac `1000 + N`. Tout accès à un emplacement passe par `BR:NumSlots / SlotInfo / SlotID / PickupSlot`, jamais par `C_Container` en direct. Boutons à part (`Guild:CreateButton`). Tri : un déplacement à la fois, deuxième clic pour confirmer. Pas encore vue en jeu.
- **Garde-fou** (0.3.0, `Guard.lua`, réglage `sellGuard`) : un seul calque, posé sur l'objet survolé quand le geste en cours (marchand, HV, désenchantement) contredit le cadenas ou `Sale:Verdict`. Au marchand « oui » vend ; ailleurs « oui » libère l'objet 20 s et le joueur reclique. Glisser un objet sur le marchand n'est pas couvert.
