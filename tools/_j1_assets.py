#!/usr/bin/env python3
"""J1 最小资产生成脚本（Pillow 帧 → Aseprite .aseprite → Aseprite 导出 _sheet.png/json）。

只写 assets/j1/**（先写帧到 D:/creative/tmp/j1_assets_build，再经 Aseprite 生成与导出）。
不改既有 v1 资产/预览。重复运行幂等。
"""
import os
import random
import shutil
import subprocess
import sys
import zlib
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "j1")
TMP = r"D:\creative\tmp\j1_assets_build"
ASEPRITE = r"C:\Program Files\Aseprite\Aseprite.exe"

K = (18, 14, 22, 255)  # 深色描边

RACE = {
    "human": dict(outline=(42, 10, 7, 255), body=(214, 75, 63, 255), hi=(255, 123, 107, 255),
                  skin=(242, 201, 160, 255), boot=(90, 42, 30, 255)),
    "fairy": dict(outline=(74, 42, 122, 255), body=(142, 90, 214, 255), hi=(206, 176, 255, 255),
                  skin=(250, 226, 210, 255), boot=(96, 58, 160, 255)),
    "orc": dict(outline=(38, 85, 42, 255), body=(75, 156, 75, 255), hi=(140, 204, 120, 255),
                skin=(150, 180, 120, 255), boot=(60, 48, 30, 255)),
}


def rect(im, x0, y0, x1, y1, color):
    if x1 < x0 or y1 < y0:
        return
    im.paste(color, (x0, y0, x1 + 1, y1 + 1))


def make_race(rid):
    c = RACE[rid]
    im = Image.new("RGBA", (12, 16), (0, 0, 0, 0))
    if rid == "human":
        rect(im, 3, 2, 8, 8, c["outline"])
        rect(im, 2, 8, 9, 13, c["outline"])
        rect(im, 3, 13, 5, 15, c["outline"])
        rect(im, 7, 13, 8, 15, c["outline"])
        rect(im, 4, 3, 7, 7, c["skin"])
        rect(im, 3, 2, 8, 4, c["body"])
        rect(im, 4, 3, 6, 3, c["hi"])
        rect(im, 5, 5, 5, 5, c["outline"])
        rect(im, 7, 5, 7, 5, c["outline"])
        rect(im, 3, 9, 8, 12, c["body"])
        rect(im, 3, 9, 4, 10, c["hi"])
        rect(im, 3, 12, 8, 12, c["boot"])
        rect(im, 4, 14, 5, 15, c["boot"])
        rect(im, 7, 14, 8, 15, c["boot"])
    elif rid == "fairy":
        # 翅膀（淡紫，向两侧展开）
        rect(im, 0, 5, 2, 8, c["hi"])
        rect(im, 0, 6, 1, 8, (232, 216, 255, 220))
        rect(im, 9, 5, 11, 8, c["hi"])
        rect(im, 10, 6, 11, 8, (232, 216, 255, 220))
        rect(im, 4, 2, 8, 7, c["outline"])
        rect(im, 4, 7, 7, 13, c["outline"])
        rect(im, 4, 13, 5, 15, c["outline"])
        rect(im, 6, 13, 7, 15, c["outline"])
        rect(im, 5, 3, 7, 6, c["skin"])
        rect(im, 4, 2, 8, 3, c["body"])
        rect(im, 5, 4, 5, 4, c["outline"])
        rect(im, 7, 4, 7, 4, c["outline"])
        rect(im, 4, 8, 7, 12, c["body"])
        rect(im, 4, 8, 5, 10, c["hi"])
        rect(im, 4, 13, 5, 15, c["boot"])
        rect(im, 6, 14, 7, 15, c["boot"])
    else:  # orc：更宽壮
        rect(im, 2, 2, 9, 8, c["outline"])
        rect(im, 1, 8, 10, 13, c["outline"])
        rect(im, 1, 13, 3, 15, c["outline"])
        rect(im, 8, 13, 10, 15, c["outline"])
        rect(im, 3, 3, 8, 7, c["skin"])
        rect(im, 2, 2, 9, 3, c["body"])
        rect(im, 4, 3, 7, 3, c["hi"])
        rect(im, 4, 5, 4, 5, c["outline"])
        rect(im, 7, 5, 7, 5, c["outline"])
        rect(im, 3, 7, 3, 7, (240, 240, 230, 255))
        rect(im, 8, 7, 8, 7, (240, 240, 230, 255))
        rect(im, 2, 9, 9, 12, c["body"])
        rect(im, 2, 9, 4, 10, c["hi"])
        rect(im, 2, 12, 9, 12, c["boot"])
        rect(im, 2, 14, 3, 15, c["boot"])
        rect(im, 8, 14, 9, 15, c["boot"])
    return im


def make_biome(bid):
    rnd = random.Random(zlib.crc32(bid.encode("utf-8")) & 0xFFFF)
    im = Image.new("RGBA", (20, 20), (0, 0, 0, 0))
    if bid == "lake":
        for _ in range(5):
            x = rnd.randint(2, 14)
            y = rnd.randint(3, 16)
            rect(im, x, y, x + rnd.randint(2, 4), y, (210, 236, 255, 170))
            if rnd.random() < 0.4:
                rect(im, x + 1, y - 2, x + 1, y - 1, (210, 236, 255, 140))
    elif bid == "alpine":
        for _ in range(6):
            x = rnd.randint(2, 16)
            y = rnd.randint(2, 16)
            rect(im, x, y, x + rnd.randint(0, 1), y, (245, 248, 255, 215))
        for _ in range(3):
            x = rnd.randint(2, 16)
            y = rnd.randint(2, 16)
            rect(im, x, y, x + 1, y + 1, (150, 160, 176, 180))
    elif bid == "wetland":
        for _ in range(4):
            x = rnd.randint(3, 16)
            y = rnd.randint(10, 16)
            rect(im, x, y - 5, x, y, (28, 92, 62, 225))
            rect(im, x, y - 8, x, y - 6, (120, 86, 44, 230))
            rect(im, x + 2, y - 4, x + 2, y, (40, 120, 80, 220))
        for _ in range(2):
            x = rnd.randint(2, 14)
            y = rnd.randint(4, 9)
            rect(im, x, y, x + 3, y, (70, 150, 200, 160))
    elif bid == "hills":
        for _ in range(3):
            x = rnd.randint(2, 15)
            y = rnd.randint(3, 15)
            rect(im, x, y, x + 2, y + 1, (150, 152, 146, 210))
            rect(im, x, y, x + 1, y, (190, 192, 184, 210))
        for _ in range(4):
            x = rnd.randint(2, 16)
            y = rnd.randint(3, 16)
            rect(im, x, y, x, y - 2, (90, 130, 60, 200))
            rect(im, x + 2, y, x + 2, y - 1, (110, 150, 70, 200))
    elif bid == "forest":
        for _ in range(3):
            x = rnd.randint(2, 15)
            y = rnd.randint(6, 15)
            rect(im, x, y, x + 2, y, (190, 60, 50, 220))
            rect(im, x + 1, y - 1, x + 1, y - 1, (230, 100, 80, 220))
            rect(im, x + 1, y + 1, x + 1, y + 2, (230, 220, 190, 225))
        for _ in range(2):
            x = rnd.randint(2, 15)
            y = rnd.randint(3, 14)
            rect(im, x, y, x + 2, y, (70, 130, 70, 190))
            rect(im, x + 3, y + 1, x + 4, y + 1, (90, 150, 80, 180))
    elif bid == "grassland":
        for _ in range(5):
            x = rnd.randint(2, 16)
            y = rnd.randint(3, 16)
            rect(im, x, y, x + 1, y + 1, (255, 224, 110, 215) if rnd.random() < 0.6 else (240, 240, 230, 200))
            rect(im, x, y, x, y, (255, 245, 180, 230))
        for _ in range(4):
            x = rnd.randint(2, 16)
            y = rnd.randint(4, 17)
            rect(im, x, y, x, y - 1, (80, 125, 60, 190))
    return im


def make_fish():
    im = Image.new("RGBA", (12, 8), (0, 0, 0, 0))
    outline = (24, 52, 86, 255)
    body = (79, 163, 217, 255)
    hi = (191, 232, 255, 255)
    rect(im, 2, 2, 7, 6, outline)
    rect(im, 1, 3, 8, 5, outline)
    rect(im, 3, 3, 7, 5, body)
    rect(im, 3, 3, 5, 3, hi)
    rect(im, 8, 3, 10, 3, body)   # 尾
    rect(im, 8, 4, 10, 4, body)
    rect(im, 9, 2, 10, 2, outline)
    rect(im, 9, 5, 10, 5, outline)
    rect(im, 2, 4, 3, 4, (40, 120, 170, 255))
    rect(im, 6, 3, 6, 3, outline)  # 眼
    return im


def make_sheep():
    im = Image.new("RGBA", (14, 12), (0, 0, 0, 0))
    outline = (60, 60, 66, 255)
    wool = (242, 240, 232, 255)
    wool_sh = (206, 204, 196, 255)
    face = (58, 52, 56, 255)
    rect(im, 1, 2, 10, 9, outline)
    rect(im, 2, 3, 9, 8, wool)
    rect(im, 2, 7, 9, 8, wool_sh)
    rect(im, 3, 2, 5, 2, wool)
    rect(im, 7, 2, 9, 2, wool)
    # 头（右侧）
    rect(im, 9, 3, 12, 7, outline)
    rect(im, 10, 4, 11, 6, face)
    rect(im, 11, 4, 11, 4, (230, 230, 230, 255))  # 眼
    rect(im, 9, 3, 9, 3, wool)
    # 腿
    rect(im, 2, 9, 3, 11, outline)
    rect(im, 5, 9, 5, 11, outline)
    rect(im, 7, 9, 8, 10, outline)
    return im


def badge(base, accent):
    im = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    rect(im, 1, 1, 10, 10, (16, 27, 44, 245))
    rect(im, 0, 2, 0, 9, (40, 62, 90, 255))
    rect(im, 11, 2, 11, 9, (40, 62, 90, 255))
    rect(im, 2, 0, 9, 0, (40, 62, 90, 255))
    rect(im, 2, 11, 9, 11, (40, 62, 90, 255))
    rect(im, 2, 2, 2, 2, accent)
    rect(im, 9, 9, 9, 9, accent)
    return im


def make_job(jid):
    col = {
        "woodcutter": (242, 190, 120, 255), "carpenter": (240, 210, 130, 255),
        "toolmaker": (190, 205, 220, 255), "fisher": (130, 200, 240, 255),
        "hunter": (220, 140, 110, 255), "herder": (210, 225, 180, 255),
        "cook": (255, 190, 110, 255), "scholar": (200, 176, 255, 255),
        "forager": (160, 225, 130, 255),
    }[jid]
    im = badge(None, col)
    # 高光描边
    rect(im, 1, 1, 10, 1, (40, 62, 90, 255))
    if jid == "woodcutter":  # 斧
        rect(im, 3, 8, 4, 9, (150, 100, 60, 255))
        for i in range(4):
            rect(im, 4 + i, 7 - i, 4 + i, 7 - i, (170, 115, 70, 255))
        rect(im, 6, 2, 9, 4, col)
        rect(im, 6, 2, 7, 2, (255, 235, 190, 255))
    elif jid == "carpenter":  # 锯
        rect(im, 2, 4, 9, 6, col)
        rect(im, 2, 4, 9, 4, (255, 240, 190, 255))
        for x in range(2, 10, 2):
            rect(im, x, 7, x, 7, col)
        rect(im, 2, 3, 3, 3, (150, 100, 60, 255))
        rect(im, 8, 3, 9, 3, (150, 100, 60, 255))
    elif jid == "toolmaker":  # 锤+砧
        rect(im, 2, 8, 9, 8, col)
        rect(im, 4, 7, 7, 7, col)
        rect(im, 5, 6, 6, 6, (150, 100, 60, 255))
        rect(im, 6, 3, 8, 5, (255, 235, 190, 255))
        rect(im, 5, 3, 5, 4, (255, 235, 190, 255))
    elif jid == "fisher":  # 鱼
        rect(im, 2, 5, 7, 7, col)
        rect(im, 8, 4, 9, 4, col)
        rect(im, 8, 8, 9, 8, col)
        rect(im, 3, 4, 6, 4, col)
        rect(im, 3, 8, 6, 8, (90, 150, 190, 255))
        rect(im, 3, 6, 3, 6, (16, 27, 44, 255))
    elif jid == "hunter":  # 弓+箭
        for i in range(4):
            rect(im, 3 + i, 2 + i, 3 + i, 2 + i, col)
        rect(im, 3, 2, 3, 5, col)
        rect(im, 5, 4, 5, 8, col)
        rect(im, 2, 9, 9, 9, (255, 240, 190, 255))
        rect(im, 8, 5, 9, 6, (255, 240, 190, 255))
        rect(im, 9, 4, 9, 5, col)
    elif jid == "herder":  # 羊
        rect(im, 2, 4, 7, 7, col)
        rect(im, 8, 3, 9, 3, col)
        rect(im, 8, 4, 9, 5, (60, 60, 70, 255))
        rect(im, 3, 8, 3, 9, col)
        rect(im, 6, 8, 6, 9, col)
        rect(im, 2, 5, 2, 6, (255, 255, 255, 255))
    elif jid == "cook":  # 锅
        rect(im, 3, 5, 8, 8, col)
        rect(im, 2, 5, 2, 5, (90, 90, 100, 255))
        rect(im, 9, 5, 9, 5, (90, 90, 100, 255))
        rect(im, 4, 3, 4, 4, (230, 230, 230, 180))
        rect(im, 7, 2, 7, 4, (230, 230, 230, 180))
        rect(im, 4, 9, 7, 9, (255, 150, 80, 255))
    elif jid == "scholar":  # 书
        rect(im, 2, 3, 9, 8, col)
        rect(im, 3, 4, 4, 7, (16, 27, 44, 255))
        rect(im, 3, 5, 8, 5, (255, 255, 255, 255))
        rect(im, 3, 7, 7, 7, (255, 255, 255, 200))
    else:  # forager：浆果+叶
        rect(im, 5, 3, 6, 4, col)
        rect(im, 4, 4, 5, 5, col)
        rect(im, 6, 5, 7, 6, (220, 90, 90, 255))
        rect(im, 3, 6, 4, 7, (220, 90, 90, 255))
        rect(im, 6, 7, 7, 8, (220, 90, 90, 255))
        rect(im, 2, 8, 3, 9, (120, 190, 90, 255))
    return im


ITEMS = []
for rid in ["human", "fairy", "orc"]:
    ITEMS.append(("races", rid, make_race(rid)))
for bid in ["lake", "alpine", "wetland", "hills", "forest", "grassland"]:
    ITEMS.append(("biomes", bid, make_biome(bid)))
ITEMS.append(("animals", "fish", make_fish()))
ITEMS.append(("animals", "sheep", make_sheep()))
for jid in ["woodcutter", "carpenter", "toolmaker", "fisher", "hunter", "herder", "cook", "scholar", "forager"]:
    ITEMS.append(("jobs", jid, make_job(jid)))


def run(cmd):
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode != 0:
        raise RuntimeError("command failed: %s\n%s\n%s" % (" ".join(cmd), p.stdout, p.stderr))


def main():
    if not os.path.isfile(ASEPRITE):
        raise SystemExit("Aseprite not found: %s" % ASEPRITE)
    if os.path.isdir(TMP):
        shutil.rmtree(TMP)
    os.makedirs(TMP, exist_ok=True)
    for sub, name, im in ITEMS:
        d = os.path.join(OUT, sub)
        os.makedirs(d, exist_ok=True)
        frame = os.path.join(TMP, "%s_%s.png" % (sub, name))
        im.save(frame)
        ase = os.path.join(d, name + ".aseprite")
        sheet = os.path.join(d, name + "_sheet.png")
        meta = os.path.join(d, name + "_sheet.json")
        run([ASEPRITE, "-b", frame, "--save-as", ase])
        run([ASEPRITE, "-b", ase, "--sheet", sheet, "--data", meta, "--format", "json-array", "--sheet-type", "horizontal"])
        # Aseprite 在 Windows 上导出的 JSON 使用 CRLF；统一为 LF，保证 git diff --check 干净。
        with open(meta, "rb") as mf:
            raw = mf.read()
        if b"\r\n" in raw:
            with open(meta, "wb") as mf:
                mf.write(raw.replace(b"\r\n", b"\n"))
        chk = Image.open(sheet)
        assert chk.size == im.size, "%s sheet size %s != %s" % (name, chk.size, im.size)
        assert chk.mode == "RGBA", "%s mode %s" % (name, chk.mode)
        print("OK", sub, name, im.size)
    shutil.rmtree(TMP, ignore_errors=True)


if __name__ == "__main__":
    main()
