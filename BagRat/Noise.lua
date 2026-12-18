-- Bag Rat : pendant le tri, un rat qui gratte et fouille au lieu des « bling » du jeu (un par objet pris ou posé).
-- Les effets sonores du jeu sont coupés le temps du tri, puis remis. Si le jeu est quitté en plein tri, ils sont
-- remis à la connexion suivante (BagRatDB.sfxOff).
local ADDON, ns = ...
local BR = ns.BR

local Noise = {}
BR.Noise = Noise

local FILE = "Interface\\AddOns\\BagRat\\Sounds\\RatDig.ogg"
local CVAR = "Sound_EnableSFX"
local LENGTH = 1.5
local TAIL = 0.4                                  -- s : les derniers bruits du jeu arrivent un peu après le tri

local session = 0                                 -- numéro du tri en cours : un vieux minuteur ne fait rien
local handle

local function On() return not BR.db or BR.db.settings.ratSound ~= false end
local function Get() local C = C_CVar; return (C and C.GetCVar or GetCVar)(CVAR) end
local function Set(v) local C = C_CVar; return (C and C.SetCVar or SetCVar)(CVAR, v) end

function Noise:Restore()
    if BR.db and BR.db.sfxOff then
        pcall(Set, "1")
        BR.db.sfxOff = nil
    end
end

local function Play(id)
    if id ~= session or not PlaySoundFile then return end
    local _, h = PlaySoundFile(FILE, "Master")
    handle = h
    BR:After(LENGTH, function() Play(id) end)     -- tri long : le rat continue de fouiller
end

function Noise:Start()
    if not On() then return end
    session = session + 1
    local ok, v = pcall(Get)
    if not ok or (v ~= "1" and not BR.db.sfxOff) then return end   -- le joueur a coupé les effets : silence
    BR.db.sfxOff = true
    pcall(Set, "0")
    Play(session)
end

function Noise:Stop()
    session = session + 1
    local id = session
    if handle and StopSound then pcall(StopSound, handle, 350) end
    handle = nil
    if BR.db and BR.db.sfxOff then
        BR:After(TAIL, function() if id == session then Noise:Restore() end end)
    end
end

if BR.On then
    BR:On("LOGIN", function() Noise:Restore() end)
    BR:On("LOGOUT", function() Noise:Restore() end)
    BR:On("SORT_START", function() Noise:Start() end)
    BR:On("SORT_DONE", function() Noise:Stop() end)
end
