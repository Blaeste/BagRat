"""Bag Rat : maquettes PNG « avant / après ».
La vue « après » vient de la VRAIE mise en page de l'addon (Layout.Build/Place exécutés dans le simulateur).
Les icônes d'objets sont stylisées (les icônes du jeu ne sont pas disponibles hors du client).
Usage : python tools/mockup/render.py   -> gallery/br-1-avant-apres.png, gallery/br-2-categories.png, ...
"""
import os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from lupa import luajit21

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).replace("\\", "/")
OUT = os.path.join(ROOT, "gallery")
FONTS = "C:/Windows/Fonts/"

def font(name, size):
    try:
        return ImageFont.truetype(FONTS + name, size)
    except OSError:
        return ImageFont.load_default()

F_TITLE = font("georgiab.ttf", 17)
F_HEAD = font("georgiab.ttf", 13)
F_NUM = font("ARIALNB.TTF", 13)
F_TXT = font("ARIALN.TTF", 13)
F_SMALL = font("ARIALN.TTF", 11)
F_GLYPH = font("georgiab.ttf", 17)
F_BIG = font("georgiab.ttf", 26)

GOLD = (255, 209, 0)
WHITE = (255, 255, 255)
MUTED = (168, 158, 148)
QUAL = {0: (157, 157, 157), 1: (255, 255, 255), 2: (30, 255, 0), 3: (0, 112, 221), 4: (163, 53, 238), 5: (255, 128, 0)}
CLASS_COL = {0: (150, 45, 40), 1: (120, 80, 45), 2: (95, 105, 125), 4: (120, 95, 60), 5: (90, 110, 70), 6: (110, 100, 70),
             7: (150, 120, 70), 9: (160, 140, 100), 12: (175, 150, 60), 13: (150, 130, 50), 15: (95, 85, 110)}


def dump(view="categories", search=None):
    L = luajit21.LuaRuntime(unpack_returned_tuples=True)
    L.execute("""
        ROOT = ...
        function Sim() local f = assert(loadfile(ROOT .. "/tools/sim/wowsim.lua")); return f(ROOT) end
    """, ROOT)
    L.globals().MOCK_VIEW = view
    L.globals().MOCK_SEARCH = search
    f = L.eval("function(p) return assert(loadfile(p)) end")(ROOT + "/tools/mockup/dump_layout.lua")
    return lua_to_py(f())


def lua_to_py(v):
    if hasattr(v, "items") and callable(getattr(v, "items")):
        d = {k: lua_to_py(x) for k, x in v.items()}
        if d and all(isinstance(k, int) for k in d):
            return [d[i] for i in sorted(d)]
        return d
    return v


# ---------------------------------------------------------------- surfaces façon « jeu de base »
def stone(w, h, seed=3):
    import random
    rnd = random.Random(seed)
    im = Image.new("RGB", (w, h), (34, 30, 27))
    px = im.load()
    for y in range(h):
        for x in range(w):
            n = rnd.randint(-7, 7)
            c = px[x, y]
            px[x, y] = (c[0] + n, c[1] + n, c[2] + n)
    return im.filter(ImageFilter.GaussianBlur(0.8))


def metal_frame(img, box, thick=6):
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = box
    for i in range(thick):
        t = i / thick
        col = (int(110 - 50 * t), int(100 - 45 * t), int(90 - 40 * t))
        d.rounded_rectangle((x0 + i, y0 + i, x1 - i, y1 - i), radius=8, outline=col)
    d.rounded_rectangle((x0, y0, x1, y1), radius=8, outline=(15, 12, 10))
    for (cx, cy) in ((x0 + 6, y0 + 6), (x1 - 6, y0 + 6), (x0 + 6, y1 - 6), (x1 - 6, y1 - 6)):
        d.ellipse((cx - 4, cy - 4, cx + 4, cy + 4), fill=(170, 140, 70), outline=(60, 45, 20))


def inset(d, box, fill=(14, 12, 11)):
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=fill)
    d.line((x0, y0, x1, y0), fill=(0, 0, 0))
    d.line((x0, y0, x0, y1), fill=(0, 0, 0))
    d.line((x0, y1, x1, y1), fill=(70, 62, 55))
    d.line((x1, y0, x1, y1), fill=(70, 62, 55))


def text(d, xy, s, f, fill=WHITE, outline=True, anchor="la"):
    if outline:
        x, y = xy
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1), (1, 1)):
            d.text((x + dx, y + dy), s, font=f, fill=(0, 0, 0), anchor=anchor)
    d.text(xy, s, font=f, fill=fill, anchor=anchor)


def padlock(d, x, y, s=12):
    d.rounded_rectangle((x, y + s * 0.45, x + s, y + s), radius=2, fill=(230, 190, 60), outline=(60, 40, 0))
    d.arc((x + s * 0.18, y, x + s * 0.82, y + s * 0.9), 180, 360, fill=(230, 190, 60), width=2)
    d.ellipse((x + s * 0.42, y + s * 0.62, x + s * 0.58, y + s * 0.78), fill=(60, 40, 0))


def coin(d, x, y, col):
    d.ellipse((x, y, x + 10, y + 10), fill=col, outline=(40, 30, 10))


def item_tile(img, x, y, it, size=37, dimmed=False):
    d = ImageDraw.Draw(img)
    if it is None or it is False:
        inset(d, (x, y, x + size - 1, y + size - 1), fill=(22, 20, 19))
        d.rectangle((x + 3, y + 3, x + size - 4, y + size - 4), outline=(40, 36, 33))
        return
    base = CLASS_COL.get(it.get("classID"), (100, 90, 80))
    tile = Image.new("RGB", (size, size), base)
    td = ImageDraw.Draw(tile)
    for i in range(size):
        k = 1.25 - i / size * 0.7
        td.line((0, i, size, i), fill=tuple(min(255, int(c * k)) for c in base))
    name = it.get("name") or "?"
    glyph = name[0].upper()
    td.text((size / 2 + 1, size / 2 + 1), glyph, font=F_GLYPH, fill=(0, 0, 0), anchor="mm")
    td.text((size / 2, size / 2), glyph, font=F_GLYPH, fill=(245, 235, 210), anchor="mm")
    if it.get("junk"):
        tile = tile.convert("L").convert("RGB")
    img.paste(tile, (x, y))
    q = it.get("quality", 1)
    if q is not None and q >= 2:
        col = QUAL.get(q, WHITE)
        d.rectangle((x, y, x + size - 1, y + size - 1), outline=col, width=2)
    else:
        d.rectangle((x, y, x + size - 1, y + size - 1), outline=(10, 8, 6))
    if it.get("quest"):
        d.rectangle((x + 1, y + 1, x + size - 2, y + size - 2), outline=(255, 210, 0), width=2)
        text(d, (x + 4, y + 1), "!", F_HEAD, fill=(255, 210, 0))
    if it.get("junk"):
        coin(d, x + 2, y + 2, (220, 180, 50))
    if it.get("new"):
        glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        gd.rectangle((x - 2, y - 2, x + size + 1, y + size + 1), outline=(255, 230, 120, 230), width=3)
        img.paste(Image.alpha_composite(img.convert("RGBA"), glow.filter(ImageFilter.GaussianBlur(1.5))).convert("RGB"))
        d = ImageDraw.Draw(img)
    c = it.get("count") or 1
    if c > 1:
        text(d, (x + size - 3, y + size - 2), str(c), F_NUM, anchor="rd")
    if it.get("locked"):
        padlock(d, x + size - 14, y + 2)
    if dimmed:
        ov = Image.new("RGBA", (size, size), (0, 0, 0, 175))
        img.paste(Image.alpha_composite(img.crop((x, y, x + size, y + size)).convert("RGBA"), ov).convert("RGB"), (x, y))


LOGO = Image.open(os.path.join(ROOT, "logo-512.png")).convert("RGBA")


def round_logo(size):
    im = LOGO.resize((size, size), Image.LANCZOS)
    m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).ellipse((0, 0, size * 4 - 1, size * 4 - 1), fill=255)
    m = m.resize((size, size), Image.LANCZOS)
    a = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    a.paste(im, (0, 0), m)
    return a


def header_button(img, x, y, kind, active=False):
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x, y, x + 24, y + 24), radius=4, fill=(48, 40, 34), outline=(200, 160, 60) if active else (95, 85, 75))
    if kind == "view":
        for i in range(3):
            d.rectangle((x + 5, y + 5 + i * 5, x + 19, y + 7 + i * 5), fill=(220, 200, 160))
    elif kind == "lock":
        padlock(d, x + 6, y + 5, 12)
    elif kind == "sort":
        for i, w in enumerate((14, 10, 6)):
            d.rectangle((x + 5, y + 5 + i * 5, x + 5 + w, y + 7 + i * 5), fill=(220, 200, 160))
        d.polygon(((x + 19, y + 5), (x + 19, y + 19), (x + 22, y + 15)), fill=(220, 200, 160))
    elif kind == "bags":
        d.rounded_rectangle((x + 6, y + 8, x + 18, y + 19), radius=3, fill=(150, 100, 55), outline=(40, 25, 10))
        d.arc((x + 9, y + 4, x + 15, y + 11), 180, 360, fill=(150, 100, 55), width=2)
    elif kind == "sell":
        coin(d, x + 7, y + 7, (220, 180, 50))


def money(d, x, y, c):
    g, s, cu = c // 10000, (c // 100) % 100, c % 100
    for val, col in ((g, (230, 190, 40)), (s, (200, 200, 210)), (cu, (190, 110, 60))):
        t = str(val)
        text(d, (x, y), t, F_NUM)
        x += int(d.textlength(t, font=F_NUM)) + 2
        coin(d, x, y + 3, col)
        x += 16


def render_after(data, title_extra=None, search=None, lock_mode=False):
    W = int(data["width"]) + 2 * 16
    H = int(data["height"]) + 74 + 58
    img = stone(W, H)
    d = ImageDraw.Draw(img)
    metal_frame(img, (0, 0, W - 1, H - 1))
    lg = round_logo(46)
    img.paste(lg, (8, 6), lg)
    text(d, (60, 12), "Bag Rat", F_TITLE, fill=GOLD)
    if title_extra:
        text(d, (60 + int(d.textlength("Bag Rat", font=F_TITLE)) + 8, 15), title_extra, F_TXT, fill=MUTED)
    # recherche
    sx0, sx1 = 60, W - 16 - 4 * 28
    inset(d, (sx0, 36, sx1, 58))
    if search:
        text(d, (sx0 + 6, 40), search, F_TXT, outline=False)
    else:
        text(d, (sx0 + 6, 40), "Rechercher (nom, q:épique, ilvl>=60, s:tête…)", F_TXT, fill=(110, 100, 92), outline=False)
    bx = sx1 + 6
    for k in ("view", "lock", "sort", "bags"):
        header_button(img, bx, 35, k, active=(k == "lock" and lock_mode))
        bx += 28
    d = ImageDraw.Draw(img)
    ox, oy = 16, 70
    for sec in data["sections"]:
        if sec.get("header"):
            label = f"{sec['label']}  ({int(sec['count'])})"
            text(d, (ox, oy + sec["y"] + 2), label, F_HEAD, fill=GOLD)
            lw = int(d.textlength(label, font=F_HEAD)) + 8
            d.line((ox + lw, oy + sec["y"] + 10, ox + data["width"], oy + sec["y"] + 10), fill=(90, 75, 50))
        for b in sec.get("buttons", []):
            x, y = int(ox + b["x"]), int(oy + b["y"])
            if b.get("name"):
                item_tile(img, x, y, b, dimmed=(b.get("match") is False))
            else:
                item_tile(img, x, y, None)
                d = ImageDraw.Draw(img)
                if b.get("free"):
                    text(d, (x + 35, y + 35), "×%d" % int(b["free"]), F_NUM, anchor="rd")
                    k = b.get("kind")
                    if k and k != "normal":
                        text(d, (x + 3, y + 2), {"quiver": "Carq.", "reagent": "Comp.", "mining": "Min."}.get(k, k[:4]), F_SMALL, fill=MUTED)
            d = ImageDraw.Draw(img)
    # pied : jauge + rat + argent
    fy = H - 46
    inset(d, (16, fy, 16 + 190, fy + 18))
    used = 1 - data["free"] / max(1, data["total"])
    d.rectangle((17, fy + 1, 17 + int(188 * used), fy + 17), fill=(150, 115, 40))
    rat = LOGO.resize((26, 26), Image.LANCZOS)
    rx = 17 + int(188 * used) - 13
    img.paste(rat, (max(10, rx), fy - 5), rat)
    d = ImageDraw.Draw(img)
    text(d, (16 + 200, fy + 1), "%d / %d libres" % (data["free"], data["total"]), F_TXT)
    money(d, W - 150, fy + 1, int(data["money"]))
    return img


def render_before(data):
    # sacs Blizzard : une fenêtre par sac, empilées en colonne, 4 colonnes d'emplacements
    frames = []
    for bag in data["bags"]:
        size = int(bag["size"])
        rows = (size + 3) // 4
        w, h = 4 * 41 + 20, rows * 41 + 44
        im = stone(w, h, seed=bag["bag"] + 7)
        d = ImageDraw.Draw(im)
        metal_frame(im, (0, 0, w - 1, h - 1), thick=4)
        d.ellipse((4, 2, 34, 32), fill=(60, 45, 30), outline=(150, 120, 60))
        names = {0: "Sac à dos", 3: "Sac", 5: "Sac de composants"}
        text(d, (40, 10), names.get(bag["bag"], "Sac de voyageur"), F_HEAD, fill=GOLD)
        slots = bag["slots"]
        for i in range(size):
            s = slots[i] if i < len(slots) else False
            # Blizzard remplit de bas en haut, de droite à gauche
            r, c = divmod(i, 4)
            x = 10 + (3 - c) * 41
            y = h - 10 - 37 - r * 41
            item_tile(im, x, y, s or None)
        frames.append(im)
    colw = max(f.width for f in frames)
    # deux colonnes de fenêtres, comme quand l'écran est trop petit
    col1, col2, h1, h2 = [], [], 0, 0
    for f in frames:
        if h1 <= h2:
            col1.append(f); h1 += f.height + 6
        else:
            col2.append(f); h2 += f.height + 6
    H = max(h1, h2)
    img = Image.new("RGB", (2 * colw + 6, H), (24, 18, 40))
    y = 0
    for f in col1:
        img.paste(f, (0, y)); y += f.height + 6
    y = 0
    for f in col2:
        img.paste(f, (colw + 6, y)); y += f.height + 6
    return img


def scene(bg_h, panels, title):
    pad = 24
    W = sum(p.width for p, _ in panels) + pad * (len(panels) + 1)
    H = max(p.height for p, _ in panels) + 92 + pad
    out = Image.new("RGB", (W, H), (24, 18, 40))
    d = ImageDraw.Draw(out)
    text(d, (pad, 16), title, F_BIG, fill=GOLD)
    x = pad
    for p, cap in panels:
        # légende coupée à la largeur du panneau (deux lignes au plus)
        words, lines, cur = cap.split(), [], ""
        for w in words:
            t = (cur + " " + w).strip()
            if d.textlength(t, font=F_HEAD) > p.width and cur:
                lines.append(cur); cur = w
            else:
                cur = t
        lines.append(cur)
        for i, ln in enumerate(lines[:2]):
            text(d, (x, 52 + i * 17), ln, F_HEAD, fill=WHITE if i == 0 else MUTED)
        out.paste(p, (x, 92))
        x += p.width + pad
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    cat = dump("categories")
    single = dump("single")
    srch = dump("categories", "q:épique")
    before = render_before(cat)
    after = render_after(cat)
    scene(0, [(before, "Avant : les sacs du jeu. 6 fenêtres, gris mélangés, aucune recherche."),
              (after, "Après : Bag Rat. Une fenêtre, catégories, recherche, emplacements verrouillés, place libre.")],
          "Bag Rat — maquette V1").save(os.path.join(OUT, "br-1-avant-apres.png"))
    after.save(os.path.join(OUT, "br-2-categories.png"))
    render_after(single, "sac unique").save(os.path.join(OUT, "br-3-sac-unique.png"))
    render_after(srch, search="q:épique").save(os.path.join(OUT, "br-4-recherche.png"))
    print("ok", [f for f in os.listdir(OUT)])


if __name__ == "__main__":
    main()
