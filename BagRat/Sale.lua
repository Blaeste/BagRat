-- Bag Rat : petite icône « que faire de cet objet ? » : pièce = marchand, éclat = désenchanter, marteau = hôtel des ventes.
-- Les gris ont toujours leur pièce. Le reste vient de Hammer & Dust, s'il est installé ; sinon, rien ne s'affiche.
local ADDON, ns = ...
local BR = ns.BR

local Sale = {}
BR.Sale = Sale

local CROP = { 0.08, 0.92, 0.08, 0.92 }
Sale.ICON = {
    vendor = { "Interface\\MoneyFrame\\UI-GoldIcon" },
    de = { "Interface\\Icons\\INV_Enchant_Disenchant", CROP },
    ah = { "Interface\\Minimap\\Tracking\\Auctioneer" },
}

local cache = {}                                  -- [lien + lié + quantité] = "vendor" | "de" | "ah" | false
local NONE = { noDE = true }

local function HD()
    local hd = _G.HammerAndDust
    if type(hd) == "table" and type(hd.DE) == "table" and hd.DE.Compare and hd.DE.ItemInfo then return hd end
end

function Sale:HasHammerAndDust() return HD() ~= nil end
function Sale:Clear() BR.wipe(cache) end

-- avis de Hammer & Dust, mêmes règles que sa fenêtre du marchand ; nil = pas encore d'infos
local function Ask(hd, rec)
    local info = hd.DE:ItemInfo(rec.link)
    if not info then return nil end
    local enchanter = hd.Merchant and hd.Merchant.IsEnchanter and hd.Merchant.IsEnchanter()
    local cmp = hd.DE:Compare(rec.link, rec.isBound, rec.count or 1, (not enchanter) and NONE or nil)
    local best = cmp and cmp.best
    if best == "ah" then return "ah" end
    if (best == "vendor" or best == "de") and not rec.noValue and (info.sellPrice or 0) > 0 then return best end
    return false
end

-- réglage saleMode : "off" | "color" (zone colorée, regroupée par le tri) | "sections" (groupes à part, deux vues)
function Sale:Mode() return BR.db and BR.db.settings.saleMode or "off" end
Sale.COLOR = { ah = { 0.25, 0.6, 1 }, de = { 0.75, 0.35, 1 }, vendor = { 1, 0.75, 0.15 } }
Sale.RANK = { ah = 1, de = 2, vendor = 3 }          -- ordre dans la zone à vendre

Sale.SECTIONS = {
    { key = "sale_ah", label = "À vendre à l'HV", mark = "ah" },
    { key = "sale_vendor", label = "À vendre au marchand", mark = "vendor" },
    { key = "sale_de", label = "À désenchanter", mark = "de" },
}
local KEY_OF = { ah = "sale_ah", vendor = "sale_vendor", de = "sale_de" }

local function Settings() return BR.db and BR.db.settings or {} end

-- avec Hammer & Dust et les couleurs, un gris est « à vendre au marchand » comme les autres : même pièce, même fond,
-- et pas d'icône ternie qui le ferait paraître différent
function Sale:JunkLikeVendor(rec, locked)
    return HD() ~= nil and self:Mode() == "color" and self:Verdict(rec, locked) == "vendor"
end

-- section d'un objet, ou nil (objet verrouillé ou à garder : il reste à sa place)
function Sale:SectionOf(rec, locked)
    local v = self:Verdict(rec, locked)
    return v and KEY_OF[v]
end

-- icône à montrer, ou nil
function Sale:Mark(rec, locked)
    if Settings().saleIcons == false then return nil end
    return self:Verdict(rec, locked)
end

-- "vendor", "de", "ah" ou nil ; locked = l'objet a un cadenas (on le garde)
function Sale:Verdict(rec, locked)
    if not rec or locked or rec.pending or not rec.link then return nil end
    local hd = HD()
    if hd and hd.IsExcluded then
        local ok, never = pcall(hd.IsExcluded, rec.itemID)
        if ok and never then return nil end
    end
    if rec.isJunk then return "vendor" end
    if not hd or rec.isQuest or rec.questID or rec.startsQuest then return nil end
    local key = rec.link .. (rec.isBound and "b" or "f") .. (rec.count or 1)
    local v = cache[key]
    if v == nil then
        local ok, r = pcall(Ask, hd, rec)
        if not ok then r = false end
        if r == nil then return nil end
        v = r
        cache[key] = v
    end
    return v or nil
end

local queued = false
local function Changed()
    Sale:Clear()
    if queued then return end
    queued = true
    BR:After(0.2, function()
        queued = false
        local IB = BR.ItemButtons
        if IB then IB:ForVisible(function(b) IB:UpdateLock(b) end) end
        if Sale:Mode() == "sections" then
            for _, w in pairs(BR.UI and BR.UI.windows or {}) do BR.Layout:Run(w) end
        end
    end)
end

if BR.On then
    BR:On("LOGIN", function()
        local hd = HD()
        if hd and hd.On then
            for _, msg in ipairs({ "READY", "DB_UPDATED", "EXCLUDE_CHANGED" }) do pcall(hd.On, hd, msg, Changed) end
        end
    end)
end
