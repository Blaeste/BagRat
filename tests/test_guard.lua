-- Bag Rat 0.3.0 : avertissement avant de vendre, mettre à l'HV ou désenchanter un objet prévu pour autre chose
local S = Sim()
local function check(c, m) if not c then error(m, 2) end end
local ADVICE = { [2140] = "de", [6070] = "ah", [118] = "vendor", [2589] = "ah" }
_G.HammerAndDust = {
    DE = { ItemInfo = function() return { sellPrice = 10 } end,
        Compare = function(_, link) return { best = ADVICE[tonumber(link:match("item:(%d+)"))] } end },
    Merchant = { IsEnchanter = function() return true end }, IsExcluded = function() return false end, On = function() end,
}
local popup
local show, hide = StaticPopup_Show, StaticPopup_Hide
_G.StaticPopup_Show = function(which, a, b, data) popup = { which = which, text = a .. " " .. b, data = data } end
_G.StaticPopup_Hide = function() popup = nil end
local targeting, isDE = false, false
_G.SpellIsTargeting = function() return targeting end
_G.IsCurrentSpell = function(id) return isDE and id == 13262 end

S.errors, S.chat, S.cursor, S.mouseOver, S.combat = {}, {}, nil, nil, false
S:Setup()
local BR = S:LoadAddon().BR
S:Login()
BR.UI:Show("inventory"); BR.UI:SetView("single"); S:Advance(0.2)
local G = BR.Guard
local function btn(bag, slot) return _G["BagRatBag" .. bag .. "Item" .. slot] end
-- survole un bouton ; renvoie le calque s'il le protège
local function hover(bag, slot)
    local b = btn(bag, slot)
    S.mouseOver = b
    b._scripts.OnEnter(b)
    for _, f in ipairs(S.frames) do if f.target == b and f:IsShown() then return f end end
end
local function yes() local p = popup; popup = nil; StaticPopupDialogs.BAGRAT_GUARD.OnAccept(nil, p.data) end
local function sold() return S.sold and #S.sold or 0 end

check(not hover(0, 3), "loin de tout : rien")
---------------------------------------------------------------- marchand
BR.Locks:Toggle(0, 3)                                     -- pain, verrouillé
S:OpenMerchant()
local f = hover(0, 3)
check(f and f.mouse == "RightButton", "verrouillé : protégé du clic droit")
f._scripts.OnClick(f, "RightButton")
check(popup and popup.text:find("verrouill") and sold() == 0, "question, rien de vendu")
yes()
check(sold() == 1 and S.sold[1] == 4540, "oui : vendu")
f = hover(0, 6); check(f, "à désenchanter : protégé")
f._scripts.OnClick(f, "RightButton"); check(popup.text:find("désenchanter"), "raison : désenchanter")
popup = nil                                               -- « non »
check(sold() == 1 and S:Get(0, 6), "non : rien n'est vendu")
f = hover(0, 5); check(f, "à vendre à l'HV : protégé")
f._scripts.OnClick(f, "RightButton"); check(popup.text:find("HV"), "raison : HV")
S:Put(0, 5, 4865, 1); yes()
check(sold() == 1, "objet changé entre-temps : rien n'est vendu")
check(not hover(0, 2) and not hover(0, 4), "conseillé marchand, ou gris : aucun obstacle")
BagRatDB.settings.sellGuard = false
check(not hover(0, 6), "réglage coupé")
BagRatDB.settings.sellGuard = true
f = hover(0, 6); f._scripts.OnClick(f, "RightButton")
S:CloseMerchant()
check(popup == nil and not f:IsShown(), "marchand fermé : question et calque retirés")
G:Accept({ bag = 0, slot = 6, itemID = 2140, action = "sell" })
check((S.uses or 0) == 1, "marchand parti : jamais d'utilisation de l'objet")

---------------------------------------------------------------- hôtel des ventes
S:Fire("AUCTION_HOUSE_SHOW")
check(not hover(1, 2), "objet pour l'HV : libre")
f = hover(0, 2); check(f, "objet pour le marchand : protégé")
f._scripts.OnClick(f, "RightButton"); check(popup.text:find("marchand"), "raison : marchand"); yes()
check((S.uses or 0) == 1 and not f:IsShown(), "oui : le calque s'efface, on reclique")
check(not hover(0, 2) and hover(0, 6), "seul cet objet est libéré")
S:Fire("AUCTION_HOUSE_CLOSED")
check(not hover(0, 6), "HV fermé")

---------------------------------------------------------------- désenchantement
local rec = BR.Data:GetItem(1, 1)                         -- 6070, conseillé HV
rec.classID, rec.quality = 4, 2
targeting = true
check(not hover(1, 1), "autre sort : rien")
isDE = true
S:Fire("CURRENT_SPELL_CAST_CHANGED")
f = hover(1, 1); check(f and f.mouse == "LeftButton", "désenchanter un objet pour l'HV : protégé du clic gauche")
f._scripts.OnClick(f, "LeftButton"); check(popup.text:find("HV"), "raison"); yes()
check(not hover(1, 1), "oui : on reclique")
local r2 = BR.Data:GetItem(0, 6); r2.classID, r2.quality = 4, 2
check(not hover(0, 6), "à désenchanter : libre")
check(not hover(0, 1), "pas une pièce d'équipement : le jeu refuse déjà")
targeting, isDE = false, false
S:AssertNoErrors("garde-fou")
_G.HammerAndDust, _G.SpellIsTargeting, _G.IsCurrentSpell = nil, nil, nil
_G.StaticPopup_Show, _G.StaticPopup_Hide = show, hide
