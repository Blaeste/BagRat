-- Bag Rat : recherche. Insensible à la casse ET aux accents (« epee » trouve « Épée »).
-- Syntaxe : mots = ET, « | » = OU, « ! » devant un mot = NON,
--   q:épique / q:epic / q:4 / q>=rare      qualité (noms FR et EN)
--   ilvl>=60  ilvl<20  ilvl:60             niveau d'objet
--   t:arme                                 type / sous-type (textes du client)
--   s:tête / s:head                        emplacement d'équipement
--   nouveau/new, quête/quest, gris/junk, lié/bound, verrou/locked
local ADDON, ns = ...
local BR = ns.BR

local Search = {}
BR.Search = Search

---------------------------------------------------------------------------
-- Normalisation : minuscules, sans accents
---------------------------------------------------------------------------
-- Lettres U+00C0 à U+00FF (octets C3 80 à C3 BF), dans l'ordre
local LATIN1 = {
    "a","a","a","a","a","a","ae","c","e","e","e","e","i","i","i","i",     -- À..Ï
    "d","n","o","o","o","o","o","x","o","u","u","u","u","y","th","ss",    -- Ð..ß
    "a","a","a","a","a","a","ae","c","e","e","e","e","i","i","i","i",     -- à..ï
    "d","n","o","o","o","o","o","/","o","u","u","u","u","y","th","y",     -- ð..ÿ
}
local ACCENTS = {}
for i, s in ipairs(LATIN1) do ACCENTS["\195" .. string.char(127 + i)] = s end
ACCENTS["\197\146"] = "oe"   -- Œ
ACCENTS["\197\147"] = "oe"   -- œ

local normCache = {}
local normCount = 0

local function normalize(s)
    if s == nil then return "" end
    s = tostring(s)
    local n = normCache[s]
    if n then return n end
    n = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")   -- couleurs éventuelles
    n = n:gsub("\226\128\153", "'")                       -- apostrophe typographique
    n = n:gsub("[\195\197][\128-\191]", ACCENTS):lower()
    -- le cache ne grossit pas sans fin (noms d'objets : quelques milliers au plus)
    if normCount > 5000 then normCache = {}; normCount = 0 end
    normCache[s] = n
    normCount = normCount + 1
    return n
end
Search.Normalize = normalize

local function contains(hay, needle)
    return hay:find(needle, 1, true) ~= nil
end

---------------------------------------------------------------------------
-- Qualités (noms déjà normalisés)
---------------------------------------------------------------------------
local QUALITY_NAMES = {
    [0] = { "poor", "mediocre", "gris", "grey", "gray", "junk" },
    [1] = { "common", "commun", "commune", "classique", "blanc", "white" },
    [2] = { "uncommon", "inhabituel", "inhabituelle", "peu commun", "bonne", "vert", "green" },
    [3] = { "rare", "bleu", "blue" },
    [4] = { "epic", "epique", "violet", "purple" },
    [5] = { "legendary", "legendaire", "orange" },
    [6] = { "artifact", "artefact" },
    [7] = { "heirloom", "heritage" },
}

-- valeur de qualité depuis un texte : nombre, nom exact, puis début de nom
local function qualityFromText(v)
    local n = tonumber(v)
    if n then return n end
    for q = 0, 7 do
        local client = _G["ITEM_QUALITY" .. q .. "_DESC"]
        if client and normalize(client) == v then return q end
        for _, name in ipairs(QUALITY_NAMES[q]) do
            if name == v then return q end
        end
    end
    for q = 0, 7 do
        for _, name in ipairs(QUALITY_NAMES[q]) do
            if name:sub(1, #v) == v then return q end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Emplacements : nom du client (_G[equipLoc]) + alias anglais et français
---------------------------------------------------------------------------
local SLOT_ALIASES = {
    INVTYPE_HEAD = "head tete casque",
    INVTYPE_NECK = "neck cou collier",
    INVTYPE_SHOULDER = "shoulder epaule epaules",
    INVTYPE_BODY = "shirt chemise",
    INVTYPE_CHEST = "chest torse",
    INVTYPE_ROBE = "chest robe torse",
    INVTYPE_WAIST = "waist belt taille ceinture",
    INVTYPE_LEGS = "legs jambes",
    INVTYPE_FEET = "feet boots pieds bottes",
    INVTYPE_WRIST = "wrist bracers poignets",
    INVTYPE_HAND = "hands gloves mains gants",
    INVTYPE_FINGER = "finger ring doigt anneau bague",
    INVTYPE_TRINKET = "trinket bijou",
    INVTYPE_CLOAK = "back cloak dos cape",
    INVTYPE_WEAPON = "one-hand one hand une main",
    INVTYPE_SHIELD = "shield off hand bouclier main gauche",
    INVTYPE_2HWEAPON = "two-hand two hand deux mains",
    INVTYPE_WEAPONMAINHAND = "main hand main droite",
    INVTYPE_WEAPONOFFHAND = "off hand main gauche",
    INVTYPE_HOLDABLE = "held in off-hand off hand tenu en main gauche",
    INVTYPE_RANGED = "ranged distance",
    INVTYPE_RANGEDRIGHT = "ranged distance",
    INVTYPE_THROWN = "thrown jete arme de jet",
    INVTYPE_RELIC = "relic relique",
    INVTYPE_AMMO = "ammo munitions",
    INVTYPE_TABARD = "tabard",
    INVTYPE_BAG = "bag sac",
    INVTYPE_QUIVER = "quiver carquois",
}

local slotCache = {}
local function slotText(loc)
    if not loc or loc == "" then return "" end
    local s = slotCache[loc]
    if s then return s end
    s = normalize(_G[loc] or "") .. " " .. (SLOT_ALIASES[loc] or "")
    slotCache[loc] = s
    return s
end

---------------------------------------------------------------------------
-- Mots-clés
---------------------------------------------------------------------------
local function isLocked(rec)
    local Locks = BR.Locks
    if not (Locks and Locks.IsLocked) then return false end
    return Locks:IsLocked(rec.bag, rec.slot, rec.itemID) and true or false
end

local KEYWORDS = {
    new = function(r) return r.isNew and true or false end,
    quest = function(r) return r.isQuest and true or false end,
    junk = function(r) return r.isJunk and true or false end,
    bound = function(r) return r.isBound and true or false end,
    locked = isLocked,
}
KEYWORDS.nouveau, KEYWORDS.nouveaux, KEYWORDS.nouveaute = KEYWORDS.new, KEYWORDS.new, KEYWORDS.new
KEYWORDS.quete, KEYWORDS.quetes = KEYWORDS.quest, KEYWORDS.quest
KEYWORDS.gris, KEYWORDS.trash = KEYWORDS.junk, KEYWORDS.junk
KEYWORDS.lie, KEYWORDS.liee, KEYWORDS.soulbound = KEYWORDS.bound, KEYWORDS.bound, KEYWORDS.bound
KEYWORDS.verrou, KEYWORDS.verrouille, KEYWORDS.lock, KEYWORDS.cadenas = isLocked, isLocked, isLocked, isLocked

---------------------------------------------------------------------------
-- Compilation
---------------------------------------------------------------------------
local function compare(a, op, b)
    if a == nil or b == nil then return false end
    if op == ">=" then return a >= b
    elseif op == "<=" then return a <= b
    elseif op == ">" then return a > b
    elseif op == "<" then return a < b
    end
    return a == b   -- ":" et "="
end

local function never() return false end

local KEY_ALIAS = {
    q = "q", quality = "q", qualite = "q",
    ilvl = "ilvl", il = "ilvl", niveau = "ilvl",
    t = "t", type = "t",
    s = "s", slot = "s", emplacement = "s",
}

local function nameTerm(word)
    return function(r) return contains(normalize(r.name), word) end
end

-- un mot de recherche (déjà normalisé) -> prédicat
local function compileTerm(tok)
    local key, op, val = tok:match("^(%a+)([<>:=]=?)(.+)$")
    local kind = key and KEY_ALIAS[key]
    if kind then
        if kind == "ilvl" then
            local n = tonumber(val)
            if not n then return never end
            return function(r) return compare(r.ilvl, op, n) end
        elseif kind == "q" then
            local q = qualityFromText(val)
            if not q then return never end
            return function(r) return compare(r.quality, op, q) end
        elseif kind == "t" then
            return function(r)
                return contains(normalize(r.itemType), val) or contains(normalize(r.itemSubType), val)
            end
        elseif kind == "s" then
            return function(r) return contains(slotText(r.equipLoc), val) end
        end
    end
    local kw = KEYWORDS[tok]
    if kw then return kw end
    return nameTerm(tok)
end

local function allOf(terms)
    if #terms == 1 then return terms[1] end
    return function(r)
        for i = 1, #terms do
            if not terms[i](r) then return false end
        end
        return true
    end
end

local function anyOf(groups)
    if #groups == 1 then return groups[1] end
    return function(r)
        for i = 1, #groups do
            if groups[i](r) then return true end
        end
        return false
    end
end

local lastText, lastFn

-- texte -> fn(rec) -> bool ; nil si le texte est vide (= tout correspond)
function Search:Compile(text)
    if text == lastText then return lastFn end
    local groups = {}
    for part in (normalize(text or "") .. "|"):gmatch("([^|]*)|") do
        local terms = {}
        for tok in part:gmatch("%S+") do
            local neg = tok:match("^!(.+)$")
            if neg then
                local f = compileTerm(neg)
                terms[#terms + 1] = function(r) return not f(r) end
            elseif tok ~= "!" then
                terms[#terms + 1] = compileTerm(tok)
            end
        end
        if #terms > 0 then groups[#groups + 1] = allOf(terms) end
    end
    local fn = (#groups > 0) and anyOf(groups) or nil
    lastText, lastFn = text, fn
    return fn
end

-- pratique pour l'interface : rec correspond-il au texte ?
function Search:Matches(text, rec)
    local fn = self:Compile(text)
    if not fn then return true end
    return rec ~= nil and fn(rec) or false
end
