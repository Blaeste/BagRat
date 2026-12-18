"""Bag Rat : lance tous les tests Lua hors du jeu (Lua 5.1 via lupa/LuaJIT).
Usage : python tools/run_tests.py [motif]
Chaque tests/test_*.lua est exécuté dans un état Lua neuf. Échec = error() Lua.
Fonctions disponibles dans les tests :
  ROOT                       -- chemin du dépôt (avec / )
  LoadAddonFile(rel, ns)     -- charge BagRat/<rel> comme le jeu : ... = "BagRat", ns
  Sim()                      -- charge tools/sim/wowsim.lua (fausse API WoW) et renvoie le module, s'il existe
"""
import sys, os, glob, traceback
from lupa import luajit21

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/")

PRELUDE = r'''
ROOT = ...
function LoadAddonFile(rel, ns)
    local f, err = loadfile(ROOT .. "/BagRat/" .. rel)
    if not f then error(err, 2) end
    return f("BagRat", ns)
end
function Sim()
    local f, err = loadfile(ROOT .. "/tools/sim/wowsim.lua")
    if not f then error(err, 2) end
    return f(ROOT)
end
'''

def run(path):
    L = luajit21.LuaRuntime(unpack_returned_tuples=True)
    L.execute(PRELUDE, ROOT)
    code = open(path, encoding="utf-8").read()
    fn = L.eval("function(code, name) local f, e = loadstring(code, '@' .. name) if not f then error(e) end return f end")
    chunk = fn(code, os.path.relpath(path, ROOT))
    chunk()

def main():
    pat = sys.argv[1] if len(sys.argv) > 1 else ""
    files = sorted(glob.glob(os.path.join(ROOT, "tests", "test_*.lua")))
    files = [f for f in files if pat in os.path.basename(f)]
    ok = fail = 0
    for f in files:
        name = os.path.basename(f)
        try:
            run(f)
            print(f"OK    {name}")
            ok += 1
        except Exception as e:
            print(f"ÉCHEC {name}\n      {e}")
            fail += 1
    print(f"\n{ok} OK, {fail} échec(s), {len(files)} fichier(s)")
    sys.exit(1 if fail else 0)

if __name__ == "__main__":
    main()
