-- Bag Rat : habillage commun (ns.Kit). Repris d'AuraGrid / Hammer & Dust (même auteur). Fichier PARTAGÉ en lecture seule.
-- (pierre, cadre de métal, panneaux en creux, boutons, cases). S'il manque une image au client : repli SOMBRE, jamais d'erreur.
local _, ns = ...

local Kit = {}
ns.Kit = Kit

local max, min, ceil = math.max, math.min, math.ceil

Kit.FONT = "Fonts\\ARIALN.TTF"                -- chiffres et textes
Kit.WHITE = "Interface\\Buttons\\WHITE8X8"
Kit.ROCK = "Interface\\FrameGeneral\\UI-Background-Rock"

-- textes du jeu : or, blanc, gris chaud
local C = {
    well = { 0.043, 0.039, 0.035 }, edge = { 0, 0, 0 },
    gold = { 1, 0.82, 0 }, ink = { 1, 1, 1 }, mut = { 0.66, 0.62, 0.58 }, off = { 0.42, 0.40, 0.36 },
}
Kit.C = C

local function fill(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or 1) end

-- joue fn(0 -> 1) pendant dur secondes sur un AnimationGroup de owner ; fn(1) est TOUJOURS appelé à la fin
-- (cadre caché ou animation remplacée par une autre du même nom)
function Kit.Tween(owner, key, dur, fn, smooth)
    owner.kitTweens = owner.kitTweens or {}
    local tw = owner.kitTweens[key]
    if not tw then
        if not owner.CreateAnimationGroup then fn(1); return end
        tw = {}
        owner.kitTweens[key] = tw
        tw.group = owner:CreateAnimationGroup()
        tw.anim = tw.group:CreateAnimation("Animation")
        function tw.finish()
            local f = tw.fn
            tw.fn = nil
            if f then f(1) end
        end
        tw.group:SetScript("OnUpdate", function()
            if tw.fn then tw.fn(min(1, max(0, tw.anim:GetSmoothProgress() or 1))) end
        end)
        tw.group:SetScript("OnFinished", tw.finish)
        if owner.HookScript then
            owner:HookScript("OnHide", function()
                if not tw.fn then return end
                tw.group:Stop()
                tw.finish()
            end)
        end
    end
    tw.fn = nil
    tw.group:Stop()
    if not owner:IsVisible() then fn(1); return end
    tw.fn = fn
    tw.anim:SetDuration(dur)
    if tw.anim.SetSmoothing then tw.anim:SetSmoothing(smooth or "OUT") end
    fn(0)
    tw.group:Play()
end

-- lueur de survol en fondu ; à appeler APRÈS les SetScript("OnEnter"/"OnLeave") du bouton
function Kit.Glow(b, tex, peak)
    peak = peak or 1
    tex:SetAlpha(0)
    local now = 0
    local function to(v, dur)
        local from = now
        Kit.Tween(b, "glow", dur, function(p)
            now = from + (v - from) * p
            tex:SetAlpha(now)
        end)
    end
    b:HookScript("OnEnter", function() if not b.IsEnabled or b:IsEnabled() then to(peak, 0.1) end end)
    b:HookScript("OnLeave", function() to(0, 0.2) end)
    b:HookScript("OnHide", function() to(0, 0.01) end)
    if b.IsEnabled then b:HookScript("OnDisable", function() to(0, 0.2) end) end     -- un bouton inactif ne reçoit plus OnLeave
end

-- texte courant : Arial Narrow, blanc, ombre du jeu, une ligne
function Kit.Text(parent, size, r, g, b, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(Kit.FONT, size or 11, "")
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- police des titres du jeu (Friz Quadrata, ou celle de la langue du client)
function Kit.TitleFont()
    local f = GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont()
    return f or "Fonts\\FRIZQT__.TTF"
end

-- titre : police du jeu, or du jeu par défaut
function Kit.Title(parent, size, c, layer)
    c = c or C.gold
    local fs = Kit.Text(parent, size, c[1], c[2], c[3], layer)
    fs:SetFont(Kit.TitleFont(), size or 12, "")
    return fs
end

-- largeur du texte ENTIER : GetStringWidth mesure le texte déjà coupé par sa zone
function Kit.TextWidth(fs)
    return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()) or 0
end

-- pose le morceau (x1..x2, y1..y2 en fractions de l'atlas) sur tex ; false si l'atlas n'existe pas
function Kit.AtlasCrop(tex, name, x1, x2, y1, y2)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
    local file = info and (info.file or info.filename)
    if not (file and info.leftTexCoord and info.rightTexCoord and info.topTexCoord and info.bottomTexCoord) then
        return false
    end
    local l, t = info.leftTexCoord, info.topTexCoord
    local w, h = info.rightTexCoord - l, info.bottomTexCoord - t
    tex:SetTexture(file)
    tex:SetTexCoord(l + w * x1, l + w * x2, t + h * y1, t + h * y2)
    return true
end
local crop = Kit.AtlasCrop

-- groupe de textures manipulées ensemble
local Group = {}
Group.__index = Group
function Group:SetAlpha(a) for i = 1, #self do self[i]:SetAlpha(a) end end
function Group:SetShown(v) for i = 1, #self do self[i]:SetShown(v) end end
function Group:Show() self:SetShown(true) end
function Group:Hide() self:SetShown(false) end
function Group:SetVertexColor(...) for i = 1, #self do self[i]:SetVertexColor(...) end end
function Group:SetDesaturated(v) for i = 1, #self do if self[i].SetDesaturated then self[i]:SetDesaturated(v) end end end
function Group:SetBlendMode(m) for i = 1, #self do self[i]:SetBlendMode(m) end end

-- atlas en 9 morceaux : les coins gardent leur taille, bords et centre s'étirent.
-- s = { atlas = nom, x = {gauche, droite}, y = {haut, bas} (zone utile, fractions), m = marge (fraction de l'atlas, en x),
--       my = marge en y (défaut m), d = marge à l'écran (px), out = débord (px), center = false pour un cadre seul }
function Kit.Nine(frame, s, layer, sub)
    local g = setmetatable({}, Group)
    local x1, x2 = s.x and s.x[1] or 0, s.x and s.x[2] or 1
    local y1, y2 = s.y and s.y[1] or 0, s.y and s.y[2] or 1
    local m, my, d, o = s.m, s.my or s.m, s.d, s.out or 0
    local X, Y = { x1, x1 + m, x2 - m, x2 }, { y1, y1 + my, y2 - my, y2 }
    for row = 1, 3 do
        for col = 1, 3 do
            if not (s.center == false and row == 2 and col == 2) then
                local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
                if not crop(t, s.atlas, X[col], X[col + 1], Y[row], Y[row + 1]) then
                    t:Hide()
                    for i = 1, #g do g[i]:Hide() end
                    return nil
                end
                local function at(c, r)              -- coin (c, r) de la grille : ancre et décalage
                    local px = (c == 1 and -o) or (c == 2 and d - o) or (c == 3 and o - d) or o
                    local py = (r == 1 and o) or (r == 2 and o - d) or (r == 3 and d - o) or -o
                    return (r <= 2 and "TOP" or "BOTTOM") .. (c <= 2 and "LEFT" or "RIGHT"), px, py
                end
                local p, px, py = at(col, row)
                t:SetPoint("TOPLEFT", frame, p, px, py)
                p, px, py = at(col + 1, row + 1)
                t:SetPoint("BOTTOMRIGHT", frame, p, px, py)
                g[#g + 1] = t
            end
        end
    end
    return g
end

-- atlas en 3 morceaux (gauche, milieu étiré, droite) ; parts = { {atlas, x1, x2, largeur}, {atlas, x1, x2}, {atlas, x1, x2, largeur} }
-- y1 > y2 : image retournée ; inset : place laissée vide en haut du cadre
function Kit.Three(frame, parts, layer, sub, o, y1, y2, inset)
    local g = setmetatable({}, Group)
    o = o or 0
    for i = 1, 3 do
        local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        g[i] = t
        local p = parts[i]
        if not crop(t, p[1], p[2], p[3], y1 or 0, y2 or 1) then
            for k = 1, i do g[k]:Hide() end
            return nil
        end
    end
    inset = inset or 0
    g[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", -o, o - inset)
    g[1]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -o, -o)
    g[1]:SetWidth(parts[1][4])
    g[3]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", o, o - inset)
    g[3]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, -o)
    g[3]:SetWidth(parts[3][4])
    g[2]:SetPoint("TOPLEFT", g[1], "TOPRIGHT")
    g[2]:SetPoint("BOTTOMRIGHT", g[3], "BOTTOMLEFT")
    return g
end

-- pierre du jeu, à l'échelle 1 (jamais étirée) ; tint = assombrir (1 = couleur d'origine)
function Kit.Rock(frame, tint, layer, sub)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or -8)
    t:SetAllPoints()
    t:SetTexture(Kit.ROCK)
    tint = tint or 0.85
    t:SetVertexColor(tint, tint, tint, 1)
    local function fit()
        local w, h = frame:GetWidth() or 0, frame:GetHeight() or 0
        t:SetTexCoord(0, min(1, max(0.01, w / 1024)), 0, min(1, max(0.01, h / 1024)))
    end
    frame:HookScript("OnSizeChanged", fit)
    fit()
    return t
end

-- cadre plein de t pixels autour d'une région
function Kit.Border(frame, c, t, layer)
    t = t or 1
    local e = setmetatable({}, Group)
    for i = 1, 4 do e[i] = frame:CreateTexture(nil, layer or "BORDER"); fill(e[i], c or C.edge) end
    e[1]:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -t, 0)
    e[1]:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", t, 0)
    e[1]:SetHeight(t)
    e[2]:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -t, 0)
    e[2]:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", t, 0)
    e[2]:SetHeight(t)
    e[3]:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, 0)
    e[3]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 0)
    e[3]:SetWidth(t)
    e[4]:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
    e[4]:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
    e[4]:SetWidth(t)
    return e
end

-- fine bordure grise en creux des panneaux du jeu (modèle InsetFrame)
local function Inset(frame, layer, sub)
    local g = setmetatable({}, Group)
    local function tex(atlas, w, h)
        local t = frame:CreateTexture(nil, layer, nil, sub)
        g[#g + 1] = t
        if not crop(t, atlas, 0, 1, 0, 1) then return nil end
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        return t
    end
    local tl, tr = tex("UI-Frame-InnerTopLeft", 6, 6), tex("UI-Frame-InnerTopRight", 6, 6)
    local bl, br = tex("UI-Frame-InnerBotLeftCorner", 6, 6), tex("UI-Frame-InnerBotRight", 6, 6)
    local t, b = tex("_UI-Frame-InnerTopTile", nil, 3), tex("_UI-Frame-InnerBotTile", nil, 3)
    local l, r = tex("!UI-Frame-InnerLeftTile", 3), tex("!UI-Frame-InnerRightTile", 3)
    if not (tl and tr and bl and br and t and b and l and r) then
        g:Hide()
        return nil
    end
    tl:SetPoint("TOPLEFT")
    tr:SetPoint("TOPRIGHT")
    bl:SetPoint("BOTTOMLEFT")
    br:SetPoint("BOTTOMRIGHT")
    t:SetPoint("TOPLEFT", tl, "TOPRIGHT")
    t:SetPoint("TOPRIGHT", tr, "TOPLEFT")
    b:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT")
    b:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    l:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
    l:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
    r:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT")
    r:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    return g
end

-- panneau intérieur des listes du jeu : fond sombre, bord gris en creux
function Kit.Panel(frame)
    local base = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetAllPoints()
    fill(base, C.well)
    Kit.Nine(frame, { atlas = "auctionhouse-background-index", m = 0.06, my = 0.08, d = 20 }, "BACKGROUND", -7)
    if not Inset(frame, "BORDER", 2) then Kit.Border(frame, { 0.30, 0.30, 0.30 }, 1) end
    return frame
end

-- cadre de métal des fenêtres du jeu autour de f ; portrait = rond à gauche pour le logo.
-- On ne garde que la partie utile des coins du jeu (95 px).
local S, BOT = 95, 100                       -- taille d'origine des coins, en haut et en bas
local SIDE, LOW = 44, 44                     -- partie gardée : largeur à droite et en bas, hauteur en bas
function Kit.WindowFrame(parent, portrait)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    local ok = true
    local left, high = portrait and S or SIDE, portrait and S or 52      -- le rond du logo a besoin du coin entier
    local function piece(atlas, x1, x2, y1, y2)
        local t = f:CreateTexture(nil, "BORDER", nil, 1)
        ok = crop(t, atlas, x1, x2, y1, y2) and ok
        return t
    end
    local function corner(atlas, p, x, y, w, h, x1, x2, y1, y2)
        local t = piece(atlas, x1, x2, y1, y2)
        t:SetSize(w, h)
        t:SetPoint(p, f, p, x, y)
        return t
    end
    local tl = corner(portrait and "UI-Frame-PortraitMetal-CornerTopLeft" or "UI-Frame-Metal-CornerTopLeft",
        "TOPLEFT", -13, 16, left, high, 0, left / S, 0, high / S)
    local tr = corner("UI-Frame-Metal-CornerTopRight", "TOPRIGHT", 4, 16, SIDE, high, 1 - SIDE / S, 1, 0, high / S)
    local bl = corner("UI-Frame-Metal-CornerBottomLeft", "BOTTOMLEFT", -13, -3, SIDE, LOW, 0, SIDE / S, 1 - LOW / BOT, 1)
    local br = corner("UI-Frame-Metal-CornerBottomRight", "BOTTOMRIGHT", 4, -3, SIDE, LOW, 1 - SIDE / S, 1, 1 - LOW / BOT, 1)
    local l = piece("!UI-Frame-Metal-EdgeLeft", 0, SIDE / S, 0, 1)
    l:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
    l:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    local r = piece("!UI-Frame-Metal-EdgeRight", 1 - SIDE / S, 1, 0, 1)
    r:SetPoint("TOPLEFT", tr, "BOTTOMLEFT")
    r:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    local b = piece("_UI-Frame-Metal-EdgeBottom", 0, 1, 1 - LOW / BOT, 1)
    b:SetPoint("TOPLEFT", bl, "TOPRIGHT")
    b:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    -- bandeau du haut : répété, pas étiré (son bois a du grain)
    local band = {}
    local function tile()
        local w, used, i = max(0, (f:GetWidth() or 0) + 17 - left - SIDE), 0, 0
        while used < w and i < 12 do
            i = i + 1
            local t = band[i] or f:CreateTexture(nil, "BORDER")
            band[i] = t
            local part = min(128, w - used)
            ok = crop(t, "_UI-Frame-Metal-EdgeTop", 0, part / 128, 0, high / S) and ok
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", tl, "TOPRIGHT", used, 0)
            t:SetSize(part, high)
            t:Show()
            used = used + part
        end
        for k = i + 1, #band do band[k]:Hide() end
    end
    f:SetScript("OnSizeChanged", tile)
    tile()
    if not ok then Kit.Border(f, { 0.35, 0.22, 0.10 }, 3) end
    return f
end

-- fenêtre : pierre sombre + cadre du jeu + titre doré dans le bandeau ; renvoie le cadre et le titre
function Kit.Window(f, text, portrait)
    local rock = Kit.Rock(f, 0.62)
    rock:ClearAllPoints()
    rock:SetPoint("TOPLEFT", 2, 0)
    rock:SetPoint("BOTTOMRIGHT", -2, 5)           -- ne dépasse pas sous le bord du cadre
    local frame = Kit.WindowFrame(f, portrait)
    frame:SetFrameLevel(f:GetFrameLevel() + 10)
    local title = Kit.Title(frame, 12)
    if portrait then title:SetPoint("TOP", 0, -5) else title:SetPoint("TOPLEFT", 9, -5) end
    title:SetText(text)
    return frame, title
end

-- bouton de fermeture rouge du jeu
function Kit.Close(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 24, size or 24)
    local function tex(atlas, layer)
        local t = b:CreateTexture(nil, layer)
        t:SetAllPoints()
        return crop(t, atlas, 0, 1, 0, 1) and t or nil
    end
    local up = tex("128-RedButton-Exit", "ARTWORK")
    if up then
        local down, hl = tex("128-RedButton-Exit-Pressed", "ARTWORK"), tex("128-RedButton-Exit", "OVERLAY")
        hl:SetBlendMode("ADD")
        if down then
            down:Hide()
            b:SetScript("OnMouseDown", function() up:Hide(); down:Show() end)
            b:SetScript("OnMouseUp", function() down:Hide(); up:Show() end)
        end
        Kit.Glow(b, hl, 0.35)
    else
        local fs = Kit.Text(b, 14, 1, 0.82, 0)
        fs:SetPoint("CENTER")
        fs:SetText("x")
    end
    return b
end

-- filet horizontal (titres d'options, pied)
function Kit.Rule(parent, c)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetHeight(1)
    c = c or { 0.45, 0.33, 0.18 }
    t:SetTexture(Kit.WHITE)
    if t.SetGradient and CreateColor then
        t:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], 0.95), CreateColor(c[1], c[2], c[3], 0))
    else
        t:SetVertexColor(c[1], c[2], c[3], 0.6)
    end
    return t
end

local DARK = { atlas = "common-dropdown-c-button", x = { 0.17, 0.83 }, y = { 0.17, 0.83 }, m = 0.17, d = 6 }
local function redParts(w, state)
    return {
        { "128-RedButton-Left" .. state, 0, 0.96, w },
        { "_128-RedButton-Center" .. state, 0, 1 },
        { "128-RedButton-Right" .. state, 1 - 110 / 292, 1, w },
    }
end

-- bouton du jeu ; style "red" (action) ou sombre ; b:SetLabel(texte) ; largeur absente : ajustée au texte
function Kit.Button(parent, text, width, height, style)
    local b = CreateFrame("Button", nil, parent)
    height = height or 18
    b:SetSize(width or 40, height)
    local up, down, hl, off
    if style == "red" then
        local w = (height + 2) * 110 / 128
        up = Kit.Three(b, redParts(w, ""), "BACKGROUND", 0, 1)
        down = up and Kit.Three(b, redParts(w, "-Pressed"), "BACKGROUND", 0, 1)
        off = up and Kit.Three(b, redParts(w, "-Disabled"), "BACKGROUND", 0, 1)
        hl = up and Kit.Three(b, redParts(w, ""), "BORDER", 0, 1)
    elseif style ~= "bare" then
        up = Kit.Nine(b, DARK, "BACKGROUND")
        hl = up and Kit.Nine(b, DARK, "BORDER")
    end
    if not up and style ~= "bare" then
        local back = b:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        fill(back, style == "red" and { 0.30, 0.03, 0.02 } or { 0.10, 0.09, 0.08 })
        Kit.Border(b, { 0.35, 0.22, 0.10 }, 1)
    end
    if hl then
        hl:SetBlendMode("ADD")
        Kit.Glow(b, hl, style == "red" and 0.45 or 0.55)
    end
    if down then down:Hide() end
    if off then off:Hide() end
    b.back = up
    local fs = Kit.Text(b, 11)
    fs:SetPoint("LEFT", 5, 0)
    fs:SetPoint("RIGHT", -5, 0)
    fs:SetJustifyH("CENTER")
    b.label = fs
    b.ink = C.gold
    function b:SetLabel(t) fs:SetText(t or "") end
    function b:FitWidth(extra) b:SetWidth(ceil(Kit.TextWidth(fs)) + (extra or 18)) end
    b:SetLabel(text)
    if text and not width then b:FitWidth(style == "bare" and 10 or 18) end
    local function paint()
        local on = not b.IsEnabled or b:IsEnabled()
        local c = on and b.ink or C.off
        fs:SetTextColor(c[1], c[2], c[3])
        if up then
            if off then                              -- gris du jeu (« Créer une enchère » inactif)
                off:SetShown(not on)
                up:SetShown(on)
            else
                up:SetDesaturated(not on)
                local v = on and 1 or 0.62
                up:SetVertexColor(v, v, v, 1)
            end
        end
    end
    b.Paint = paint
    b:HookScript("OnEnable", paint)
    b:HookScript("OnMouseDown", function()
        if b.IsEnabled and not b:IsEnabled() then return end
        if down then down:Show(); up:Hide() end
        fs:SetPoint("LEFT", 6, -1)
        fs:SetPoint("RIGHT", -4, -1)
    end)
    local function release()
        if down then
            down:Hide()
            up:SetShown(not off or not b.IsEnabled or b:IsEnabled())
        end
        fs:SetPoint("LEFT", 5, 0)
        fs:SetPoint("RIGHT", -5, 0)
    end
    b:HookScript("OnMouseUp", release)
    b:HookScript("OnHide", release)
    b:HookScript("OnDisable", function()
        release()
        paint()
    end)
    paint()
    return b
end

-- bouton « texte seul » (périodes, tri, langue) : lueur au survol ; choisi = halo doré du jeu (Kit.SetActive)
function Kit.Link(parent, text, height)
    local b = Kit.Button(parent, text, nil, height or 18, "bare")
    b.ink = C.mut
    local hl = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    hl:SetAllPoints()
    if not crop(hl, "options_list_hover", 0, 1, 0, 1) then hl:SetColorTexture(1, 1, 1, 0.08) end
    Kit.Glow(b, hl)
    b.Paint()
    return b
end

-- bouton « choisi » : halo doré derrière, texte blanc
function Kit.SetActive(b, on)
    if not b.sel then
        b.sel = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        b.sel:SetAllPoints()
        if not crop(b.sel, "options_list_active", 0, 1, 0, 1) then b.sel:SetColorTexture(1, 0.82, 0, 0.22) end
        b.idle = b.ink
    end
    b.sel:SetShown(on and true or false)
    b.ink = on and C.ink or b.idle
    b.Paint()
end

-- case à cocher du jeu ; le libellé est cliquable
function Kit.Check(parent, label)
    local c = CreateFrame("CheckButton", nil, parent)
    c:SetSize(17, 17)
    local back = c:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    if not crop(back, "checkbox-minimal", 0, 1, 0, 1) then
        fill(back, C.well)
        Kit.Border(c, { 0.45, 0.33, 0.18 }, 1)
    end
    c:SetCheckedTexture(Kit.WHITE)
    local ck = c:GetCheckedTexture()
    if ck then
        ck:ClearAllPoints()
        if crop(ck, "checkmark-minimal", 0, 1, 0, 1) then
            ck:SetAllPoints()
        else
            ck:SetPoint("TOPLEFT", 4, -4)
            ck:SetPoint("BOTTOMRIGHT", -4, 4)
            ck:SetVertexColor(1, 0.82, 0, 1)
        end
    end
    local fs = Kit.Title(c, 10)
    fs:SetPoint("LEFT", c, "RIGHT", 6, 0)
    fs:SetText(label or "")
    c.label = fs
    local w = ceil(Kit.TextWidth(fs)) + 12
    local hl = c:CreateTexture(nil, "BORDER")
    hl:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    hl:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", w + 20, 0)
    if not crop(hl, "options_list_hover", 0, 1, 0, 1) then hl:SetColorTexture(1, 1, 1, 0.07) end
    c:SetHitRectInsets(0, -w, -2, -2)
    Kit.Glow(c, hl)
    return c
end

-- barre de défilement du jeu : rail et curseur gris, chevrons aux deux bouts (12 px au-dessus et au-dessous) ; sb:SetActive(oui)
function Kit.ScrollBar(parent)
    local sb = CreateFrame("Slider", nil, parent)
    sb:SetOrientation("VERTICAL")
    sb:EnableMouse(true)
    sb:SetWidth(8)
    local track = sb:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    if not crop(track, "!minimal-scrollbar-small-track-middle", 0, 1, 0, 1) then track:SetColorTexture(1, 1, 1, 0.08) end
    sb:SetThumbTexture(Kit.WHITE)
    local thumb = sb:GetThumbTexture()
    if thumb then
        thumb:SetSize(8, 34)
        if not crop(thumb, "minimal-scrollbar-small-thumb-middle", 0, 1, 0.1, 0.16) then
            thumb:SetVertexColor(0.4, 0.4, 0.4, 1)
        end
        if thumb.SetDesaturated then thumb:SetDesaturated(true) end
    end
    local arrows = {}
    for i = 1, 2 do
        local b = CreateFrame("Button", nil, sb)
        b:SetSize(17, 11)
        b:SetPoint(i == 1 and "BOTTOM" or "TOP", sb, i == 1 and "TOP" or "BOTTOM", 0, i == 1 and 3 or -3)
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetAllPoints()
        if crop(t, i == 1 and "minimal-scrollbar-arrow-top" or "minimal-scrollbar-arrow-bottom", 0, 1, 0, 1) then
            if t.SetDesaturated then t:SetDesaturated(true) end
        else
            t:Hide()
        end
        b:SetScript("OnClick", function() sb:SetValue((sb:GetValue() or 0) + (i == 1 and -3 or 3)) end)
        arrows[i] = t
    end
    function sb:SetActive(on)
        if thumb then thumb:SetAlpha(on and 1 or 0) end
        for i = 1, 2 do arrows[i]:SetAlpha(on and 1 or 0.6) end
        sb:EnableMouse(on and true or false)
    end
    return sb
end

-- ligne de liste de l'hôtel des ventes : bande alternée et lueur au survol ; row:Stripe(rang)
function Kit.Row(row)
    local function tex(atlas, sub, c)
        local t = row:CreateTexture(nil, "BACKGROUND", nil, sub)
        t:SetAllPoints()
        if not crop(t, atlas, 0, 1, 0, 1) then t:SetColorTexture(c[1], c[2], c[3], c[4]) end
        return t
    end
    local a, b = tex("auctionhouse-rowstripe-1", 0, { 1, 1, 1, 0.03 }), tex("auctionhouse-rowstripe-2", 0, { 0, 0, 0, 0 })
    function row:Stripe(i) a:SetShown(i % 2 == 1); b:SetShown(i % 2 == 0) end
end

-- onglet interne de l'HV (« Enchères / Offres ») : celui du bas des fenêtres, retourné ; t:SetSelected(oui)
-- choisi : 25 px visibles, doré ; sinon 20, sombre. L'image porte une ombre : 8 px en haut et à droite, 4 à gauche
local TAB_SHADOW = 8
Kit.TAB_ON, Kit.TAB_OFF = 25 + TAB_SHADOW, 20 + TAB_SHADOW
function Kit.Tab(parent, text)
    local b = CreateFrame("Button", nil, parent)
    local ON, OFF = Kit.TAB_ON, Kit.TAB_OFF
    local fs = Kit.Title(b, 10)
    fs:SetText(text)
    b.label = fs
    b:SetSize(max(78, ceil(Kit.TextWidth(fs)) + 48), ON)
    b:SetHitRectInsets(4, 8, TAB_SHADOW, 0)
    local function parts(a) return { { "uiframe-" .. a .. "-left", 0, 1, 35 }, { "_uiframe-" .. a .. "-center", 0, 1 }, { "uiframe-" .. a .. "-right", 0, 1, 37 } } end
    local base = Kit.Three(b, parts("tab"), "BACKGROUND", 0, 0, 1, 1 - OFF / 36, ON - OFF)
    local sel = base and Kit.Three(b, parts("activetab"), "BACKGROUND", 0, 0, 1, 1 - ON / 42)
    local hl = base and Kit.Three(b, parts("tab"), "BORDER", 0, 0, 1, 1 - OFF / 36, ON - OFF)
    if not base then
        base = b:CreateTexture(nil, "BACKGROUND")
        base:SetAllPoints()
        fill(base, C.well)
        sel = b:CreateTexture(nil, "BORDER")
        sel:SetPoint("BOTTOMLEFT")
        sel:SetPoint("BOTTOMRIGHT")
        sel:SetHeight(2)
        fill(sel, C.gold)
    end
    if hl then
        hl:SetBlendMode("ADD")
        Kit.Glow(b, hl, 0.8)
    end
    function b:SetSelected(on)
        on = on and true or false
        sel:SetShown(on)
        base:SetShown(not on)
        if hl then hl:SetShown(not on) end
        fs:SetPoint("CENTER", b, "BOTTOM", -2, ((on and ON or OFF) - TAB_SHADOW) / 2 - 1)
        local c = on and C.ink or C.gold
        fs:SetTextColor(c[1], c[2], c[3])
    end
    b:SetSelected(false)
    return b
end
