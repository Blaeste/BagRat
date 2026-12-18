-- tests de la recherche (BR.Search:Compile) : pur, sans API
local ns = {}
GetLocale = function() return "frFR" end
LoadAddonFile("Locale.lua", ns)
ns.BR = {}
LoadAddonFile("Search.lua", ns)
local S = ns.BR.Search

local function check(cond, msg) if not cond then error(msg, 2) end end
local function m(text, rec) return S:Matches(text, rec) end

local epee = { bag = 0, slot = 1, itemID = 10, name = "Épée longue du Cœur", quality = 4, ilvl = 60,
    itemType = "Arme", itemSubType = "Épées à une main", equipLoc = "INVTYPE_WEAPON" }
local casque = { bag = 0, slot = 2, itemID = 11, name = "Casque de fer", quality = 2, ilvl = 18,
    itemType = "Armure", itemSubType = "Plaques", equipLoc = "INVTYPE_HEAD", isBound = true, isNew = true }
local gris = { bag = 1, slot = 3, itemID = 12, name = "Dent cassée", quality = 0, ilvl = 1, isJunk = true, equipLoc = "" }
local quete = { bag = 1, slot = 4, itemID = 13, name = "Lettre scellée", quality = 1, isQuest = true, equipLoc = "" }
local sansNom = { bag = 2, slot = 1, itemID = 14 }   -- infos pas encore reçues

-- vide = tout correspond
check(S:Compile("") == nil, "texte vide -> nil")
check(S:Compile("   ") == nil, "espaces -> nil")
check(S:Compile(nil) == nil, "nil -> nil")
check(S:Compile(" | ") == nil, "OU vide -> nil")

-- casse et accents
check(m("epee", epee), "epee trouve Épée")
check(m("ÉPÉE", epee), "ÉPÉE trouve Épée")
check(m("EPEE", epee), "EPEE trouve Épée")
check(m("coeur", epee), "coeur trouve Cœur")
check(m("cassee", gris), "cassee trouve cassée")
check(not m("epee", casque), "epee ne trouve pas le casque")

-- ET / OU / NON
check(m("epee longue", epee), "deux mots = ET")
check(not m("epee fer", epee), "ET : les deux mots doivent y être")
check(m("epee | casque", epee) and m("epee | casque", casque), "OU")
check(not m("epee | casque", gris), "OU : ni l'un ni l'autre")
check(m("!epee", casque) and not m("!epee", epee), "! = NON")
check(m("fer|dent", gris), "OU sans espaces")

-- qualité
check(m("q:epic", epee) and m("q:épique", epee) and m("q:4", epee), "q: epic / épique / 4")
check(m("q:EPIQUE", epee), "q: insensible à la casse")
check(not m("q:rare", epee), "q:rare ne prend pas l'épique")
check(m("q>=rare", epee) and not m("q>=rare", casque), "q>=rare")
check(m("q<3", casque), "q<3")
check(m("q:inhabituel", casque) and m("q:uncommon", casque), "q: noms FR/EN de 2")
check(m("q:poor", gris) and m("q:mediocre", gris), "q: médiocre")
check(m("q:leg", { quality = 5 }), "q: début de nom")
check(not m("q:zzz", epee), "q: inconnu ne trouve rien")

-- niveau d'objet
check(m("ilvl>=60", epee) and not m("ilvl>=60", casque), "ilvl>=60")
check(m("ilvl<20", casque) and not m("ilvl<20", epee), "ilvl<20")
check(m("ilvl:60", epee) and not m("ilvl:61", epee), "ilvl:60")
check(m("ilvl=18", casque), "ilvl=18")
check(not m("ilvl>0", quete), "ilvl absent ne correspond pas")
check(not m("ilvl>=abc", epee), "ilvl non numérique")

-- type / sous-type
check(m("t:arme", epee) and not m("t:arme", casque), "t:arme")
check(m("t:armure", casque), "t:armure")
check(m("t:epees", epee), "t: sous-type sans accent")
check(m("t:plaque", casque), "t: sous-type partiel")

-- emplacement
_G.INVTYPE_HEAD = "Tête"
check(m("s:tête", casque) and m("s:tete", casque), "s:tête (nom du client)")
check(m("s:head", casque), "s:head (alias anglais)")
check(not m("s:head", epee), "s:head pas pour l'épée")
check(m("s:une", epee) or m("s:one", epee), "s: arme à une main")
check(not m("s:head", gris), "s: objet non équipable")

-- mots-clés
check(m("nouveau", casque) and m("new", casque) and not m("new", epee), "nouveau / new")
check(m("quête", quete) and m("quest", quete) and not m("quest", epee), "quête / quest")
check(m("gris", gris) and m("junk", gris) and not m("gris", epee), "gris / junk")
check(m("lié", casque) and m("bound", casque) and not m("bound", epee), "lié / bound")
check(not m("verrou", epee), "verrou sans module Locks = faux")
ns.BR.Locks = { IsLocked = function(_, bag, slot, id) return bag == 0 and slot == 1 and id == 10 end }
check(m("verrou", epee) and m("locked", epee) and not m("locked", casque), "verrou / locked via BR.Locks")
check(m("!gris", epee) and not m("!gris", gris), "NON sur mot-clé")
check(m("gris | quête", quete) and m("gris | quête", gris), "mots-clés en OU")
check(m("q:epic epee ilvl>=50", epee), "combinaison ET de filtres")

-- infos manquantes : jamais d'erreur
check(not m("epee", sansNom), "nom nil")
check(not m("t:arme", sansNom), "type nil")
check(not m("s:head", sansNom), "emplacement nil")
check(not m("q:epic", sansNom), "qualité nil")

-- cache du dernier texte
local f1 = S:Compile("epee")
check(S:Compile("epee") == f1, "même texte -> même fonction")
check(S:Compile("casque") ~= f1, "autre texte -> autre fonction")

-- normalisation
check(S.Normalize("ÀÉÎÕÜ ç ß") == "aeiou c ss", "Normalize : " .. S.Normalize("ÀÉÎÕÜ ç ß"))
check(S.Normalize("|cffff0000Rouge|r") == "rouge", "Normalize retire les couleurs")
check(S.Normalize("Sac d’âmes") == "sac d'ames", "apostrophe typographique")
