-- Bag Rat : objets de quête, à garder ou plus utiles ? Un AVIS seulement : rien n'est jamais jeté ni vendu d'ici.
-- Le jeu sait quelles quêtes sont faites ou en cours ; Questie (facultatif) sait quelles quêtes demandent quel objet.
-- Prudence : « plus utile » seulement si TOUTES les quêtes connues de l'objet sont faites ou impossibles pour ce perso.
local ADDON, ns = ...
local BR = ns.BR
local L = ns.L

local Need = {}
BR.Need = Need

Need.ICON = {
    keep = "Interface\\RaidFrame\\ReadyCheck-Ready",
    toss = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    unknown = "Interface\\RaidFrame\\ReadyCheck-Waiting",
}

local BUDGET = 2                                  -- ms par image pour lire la base de Questie
local ALLIANCE, HORDE = 1101, 690                 -- masques de races des quêtes de faction
local index                                       -- [itemID] = { questID, ... } ; nil = pas (encore) lu
local building = false

local function On() return not BR.db or BR.db.settings.questVerdict ~= false end
local function Quests() return C_QuestLog or {} end
local function Done(q) local C = Quests(); return C.IsQuestFlaggedCompleted and C.IsQuestFlaggedCompleted(q) or false end
local function Active(q) local C = Quests(); return C.IsOnQuest and C.IsOnQuest(q) or false end

local function QuestieDB()
    if not (type(QuestieLoader) == "table" and type(Questie) == "table" and Questie.started) then return nil end
    local ok, db = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
    if ok and type(db) == "table" and db.QueryQuestSingle and type(db.QuestPointers) == "table" then return db end
end

local function Field(db, quest, field)
    local ok, v = pcall(db.QueryQuestSingle, quest, field)
    return ok and v or nil
end

local function Title(quest)
    local C = Quests()
    local t = C.GetTitleForQuestID and C.GetTitleForQuestID(quest)
    if t and t ~= "" then return t end
    local db = QuestieDB()
    return db and Field(db, quest, "name") or ("#" .. quest)
end

---------------------------------------------------------------------------
-- Index objet -> quêtes, lu une seule fois, par petites tranches
---------------------------------------------------------------------------
local function Collect(db)
    local map = {}
    local function Add(item, quest)
        if type(item) ~= "number" or item <= 0 then return end
        local list = map[item]
        if not list then list = {}; map[item] = list end
        if list[#list] ~= quest then list[#list + 1] = quest end
    end
    for quest in pairs(db.QuestPointers) do
        local goals = Field(db, quest, "objectives")
        if goals then
            for _, o in ipairs(goals[3] or {}) do Add(o[1], quest) end      -- objets demandés
            for _, o in ipairs(goals[6] or {}) do Add(o[3], quest) end      -- objets à utiliser
        end
        for _, item in ipairs(Field(db, quest, "requiredSourceItems") or {}) do Add(item, quest) end
        Add(Field(db, quest, "sourceItemId"), quest)
        local by = Field(db, quest, "startedBy")
        for _, item in ipairs(by and by[3] or {}) do Add(item, quest) end   -- objets qui lancent la quête
        coroutine.yield()
    end
    return map
end

local function Redraw()
    local IB = BR.ItemButtons
    if IB then IB:ForVisible(function(b) IB:UpdateNeed(b) end) end
end

-- lance la lecture si Questie est prêt ; sans effet si c'est déjà fait
function Need:Build()
    if index or building or not On() then return end
    local db = QuestieDB()
    if not db then return end
    building = true
    local co = coroutine.create(function() return Collect(db) end)
    local f = CreateFrame("Frame")
    f:SetScript("OnUpdate", function()
        if BR.inCombat then return end
        local t0 = debugprofilestop and debugprofilestop() or 0
        local n = 0
        repeat
            local ok, map = coroutine.resume(co)
            n = n + 1
            if not ok or coroutine.status(co) == "dead" then
                f:SetScript("OnUpdate", nil)
                building = false
                index = ok and map or {}
                return Redraw()
            end
        until n >= 200 or (debugprofilestop and debugprofilestop() - t0 > BUDGET)
    end)
end

---------------------------------------------------------------------------
-- Avis
---------------------------------------------------------------------------
local function Impossible(db, quest)
    local band = bit and bit.band
    if not (db and band) then return false end
    local classes = Field(db, quest, "requiredClasses") or 0
    local _, _, class = UnitClass("player")
    if classes ~= 0 and class and band(classes, 2 ^ (class - 1)) == 0 then return true end
    local races = Field(db, quest, "requiredRaces") or 0
    local faction = UnitFactionGroup("player")
    if races ~= 0 and faction == "Alliance" and band(races, ALLIANCE) == 0 and band(races, HORDE) ~= 0 then return true end
    if races ~= 0 and faction == "Horde" and band(races, HORDE) == 0 and band(races, ALLIANCE) ~= 0 then return true end
    for _, other in ipairs(Field(db, quest, "exclusiveTo") or {}) do
        if Done(other) then return true end
    end
    return false
end

local function Repeatable(db, quest)
    local flags = db and Field(db, quest, "specialFlags")
    return flags and bit and bit.band(flags, 1) ~= 0 or false
end

-- renvoie "keep" | "toss" | "unknown" (nil : pas un objet de quête), raison, questID
-- raison : "active", "later", "done", "nodb", "nolink"
function Need:Verdict(rec)
    if not rec or rec.pending or not On() or BR.Layout.DrawerOf(rec) ~= "quest" then return nil end
    if rec.questActive then return "keep", "active", rec.questID end
    local list = {}
    if rec.questID then list[1] = rec.questID end
    for _, q in ipairs(index and index[rec.itemID] or {}) do list[#list + 1] = q end
    for _, q in ipairs(list) do if Active(q) then return "keep", "active", q end end
    local db = QuestieDB()
    for _, q in ipairs(list) do
        if Repeatable(db, q) or not (Done(q) or Impossible(db, q)) then return "keep", "later", q end
    end
    -- sans Questie, on ne connaît que la quête que l'objet lance : elle est faite, mais une autre pourrait le demander
    if #list > 0 and (index or rec.startsQuest) then return "toss", "done", list[1] end
    return "unknown", index and "nolink" or "nodb"
end

function Need:Text(rec)
    local v, why, quest = self:Verdict(rec)
    if not v then return nil end
    if why == "active" then
        if not quest then return L["À garder : quête en cours"], 0.3, 1, 0.3 end
        return L["À garder : quête en cours « %s »"]:format(Title(quest)), 0.3, 1, 0.3
    elseif why == "later" then
        return L["À garder : quête pas encore faite « %s »"]:format(Title(quest)), 0.3, 1, 0.3
    elseif why == "done" then
        return L["Plus utile : ses quêtes sont faites « %s »"]:format(Title(quest)), 1, 0.35, 0.3
    elseif why == "nolink" then
        return L["Garder ou jeter ? Aucune quête connue pour cet objet."], 0.75, 0.75, 0.75
    end
    return L["Garder ou jeter ? Il faut Questie pour le savoir."], 0.75, 0.75, 0.75
end

---------------------------------------------------------------------------
-- Infobulle : le jeu la reconstruit sans arrêt, on ajoute donc la ligne à chaque reconstruction
---------------------------------------------------------------------------
function Need:AddLine(tip)
    local b = tip and tip.GetOwner and tip:GetOwner()
    if not (b and b.brBag and b.brSlot) then return end
    local text, r, g, bl = self:Text(BR.Data:GetItem(b.brBag, b.brSlot))
    if text then tip:AddLine(text, r, g, bl, true) end
end

if BR.On then
    BR:On("LOGIN", function()
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
                if tip == GameTooltip then pcall(Need.AddLine, Need, tip) end
            end)
        end
        -- Questie met quelques secondes à démarrer
        local tries = 0
        local function Try()
            tries = tries + 1
            Need:Build()
            if not index and not building and type(QuestieLoader) == "table" and tries < 24 then BR:After(5, Try) end
        end
        Try()
    end)
    BR:On("SETTINGS_CHANGED", function(_, key) if key == "questVerdict" then Need:Build() end end)
    BR:On("QUESTS", function() BR:After(1, Redraw) end)
end
