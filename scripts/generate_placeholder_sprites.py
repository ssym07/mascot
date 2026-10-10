#!/usr/bin/env python3
"""同梱する仮キャラ（ねこ・いぬ）のドット絵スプライトと character.json を生成する。

本番のキャラ素材ができるまでの動作確認用。標準ライブラリだけで動く。

    python3 scripts/generate_placeholder_sprites.py

出力先: DeskPal/Resources/Characters/{neko,inu}.deskpal/
"""

import json
import math
import shutil
import struct
import zlib
from pathlib import Path

SIZE = 64          # 1フレームのピクセルサイズ
ANCHOR = (32, 0)   # 足元（左下が原点）
OUT = Path(__file__).resolve().parent.parent / "DeskPal" / "Resources" / "Characters"

PALETTES = {
    "neko": {
        "body": (242, 166, 90), "shade": (214, 132, 64), "belly": (252, 232, 200),
        "ear": (232, 122, 139), "outline": (74, 44, 29), "eye": (43, 27, 18),
        "nose": (232, 122, 139), "cheek": (246, 170, 170),
    },
    "inu": {
        "body": (214, 160, 104), "shade": (178, 124, 74), "belly": (255, 246, 232),
        "ear": (138, 85, 48), "outline": (64, 40, 24), "eye": (36, 24, 16),
        "nose": (36, 24, 16), "cheek": (246, 170, 170),
    },
}


# ---------------------------------------------------------------- canvas

class Canvas:
    """y軸は上向き（y=0 が一番下の行）"""

    def __init__(self):
        self.px = [[None] * SIZE for _ in range(SIZE)]

    def set(self, x, y, c):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.px[y][x] = c

    def rect(self, x0, y0, x1, y1, c):
        for y in range(min(y0, y1), max(y0, y1) + 1):
            for x in range(min(x0, x1), max(x0, x1) + 1):
                self.set(x, y, c)

    def ellipse(self, cx, cy, rx, ry, c):
        for y in range(math.floor(cy - ry) - 1, math.ceil(cy + ry) + 2):
            for x in range(math.floor(cx - rx) - 1, math.ceil(cx + rx) + 2):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1:
                    self.set(x, y, c)

    def polygon(self, pts, c):
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        for y in range(math.floor(min(ys)), math.ceil(max(ys)) + 1):
            for x in range(math.floor(min(xs)), math.ceil(max(xs)) + 1):
                if _inside(x + 0.5, y + 0.5, pts):
                    self.set(x, y, c)

    def curve(self, p0, p1, p2, r, c):
        """2次ベジェ曲線に沿って太さ r の線を引く"""
        for i in range(25):
            t = i / 24
            x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t ** 2 * p2[0]
            y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t ** 2 * p2[1]
            self.ellipse(x, y, r, r, c)

    def outline(self, c):
        """不透明なピクセルに隣接する透明なピクセルを輪郭線にする"""
        src = [row[:] for row in self.px]
        for y in range(SIZE):
            for x in range(SIZE):
                if src[y][x] is not None:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < SIZE and 0 <= ny < SIZE and src[ny][nx] is not None:
                        self.px[y][x] = c
                        break

    def save(self, path):
        raw = bytearray()
        for y in range(SIZE - 1, -1, -1):   # PNGは上の行から
            raw.append(0)
            for x in range(SIZE):
                c = self.px[y][x]
                raw.extend((*c, 255) if c else (0, 0, 0, 0))

        def chunk(kind, data):
            body = kind + data
            return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

        png = (b"\x89PNG\r\n\x1a\n"
               + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0))
               + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
               + chunk(b"IEND", b""))
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(png)


def _inside(x, y, pts):
    inside = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def _shrink(pts, k):
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    return [(cx + (x - cx) * k, cy + (y - cy) * k) for x, y in pts]


# ---------------------------------------------------------------- character

def draw(kind, *, bob=0, legs=(0, 0, 0, 0), lift=(0, 0, 0, 0), tail=0.0, blink=False,
         mouth=False, squash=0, paw=None, sit=False, dangle=False, tongue=False):
    """右向きのキャラを1フレーム描く。

    legs/lift: 奥の後ろ足・手前の後ろ足・奥の前足・手前の前足 の x方向のずれ / 持ち上げ量
    paw: 手前の前足を上げる高さ（手を振るポーズ）
    """
    p = PALETTES[kind]
    cv = Canvas()

    if sit:
        hx, hy = 37, 33 + bob
        # しっぽ（床に沿って巻く）
        if kind == "neko":
            cv.curve((20, 4), (6, 2), (8, 12 + tail * 3), 1.6, p["body"])
        else:
            cv.curve((20, 8), (14, 10), (12 + tail * 3, 16), 1.8, p["body"])
        cv.ellipse(30, 15 + bob, 11, 12, p["body"])            # 胴体
        cv.ellipse(23, 7, 8, 6, p["shade"])                    # 後ろ足（もも）
        cv.ellipse(33, 13 + bob, 6, 8, p["belly"])             # おなか
        for x in (34, 39):                                     # 前足
            cv.rect(x, 0, x + 2, 12 + bob, p["body"])
    else:
        body_y = 15 + bob - squash // 2 + (5 if dangle else 0)
        hx, hy = 44, 27 + bob - squash + (5 if dangle else 0)
        leg_top = body_y - 4
        leg_bottom = 3 if dangle else 0

        # しっぽ
        sway = tail * 4
        if kind == "neko":
            cv.curve((17, body_y + 2), (8, body_y + 5), (7 + sway, body_y + 16), 1.6, p["body"])
        else:
            cv.curve((17, body_y + 3), (13, body_y + 6), (11 + sway, body_y + 12), 1.8, p["body"])

        # 奥の足（暗い色）
        for i, base in ((0, 19), (2, 36)):
            x = base + legs[i]
            cv.rect(x, leg_bottom + lift[i], x + 2, leg_top, p["shade"])

        cv.ellipse(30, body_y, 14 + squash, 8 - squash, p["body"])            # 胴体
        cv.ellipse(31, body_y - 3, 9, 3, p["belly"])                          # おなか

        # 手前の足
        for i, base in ((1, 23), (3, 40)):
            x = base + legs[i]
            if i == 3 and paw is not None:
                cv.rect(x + 2, body_y, x + 4, body_y + 6 + paw, p["body"])     # 手を上げる
                continue
            cv.rect(x, leg_bottom + lift[i], x + 2, leg_top, p["body"])

    # 頭
    cv.ellipse(hx, hy, 10, 8, p["body"])
    if kind == "neko":
        for tri in ([(hx - 9, hy + 4), (hx - 6, hy + 13), (hx - 1, hy + 7)],
                    [(hx + 1, hy + 7), (hx + 6, hy + 14), (hx + 9, hy + 3)]):
            cv.polygon(tri, p["body"])
            cv.polygon(_shrink(tri, 0.45), p["ear"])
        cv.set(hx - 6, hy - 3, p["cheek"])
        cv.set(hx + 6, hy - 3, p["cheek"])
        cv.rect(hx + 1, hy - 2, hx + 2, hy - 2, p["nose"])
    else:
        cv.ellipse(hx + 8, hy - 3, 5, 4, p["belly"])                          # 鼻先
        cv.ellipse(hx - 6, hy + 1, 3, 6, p["ear"])                            # たれ耳
        cv.ellipse(hx + 3, hy + 7, 3, 3, p["ear"])
        cv.rect(hx + 11, hy - 2, hx + 12, hy - 1, p["nose"])
        if tongue:
            cv.rect(hx + 8, hy - 8, hx + 9, hy - 6, p["cheek"])

    # 目
    for ex in (hx - 4, hx + 3):
        if blink:
            cv.rect(ex, hy + 1, ex + 1, hy + 1, p["eye"])
        else:
            cv.rect(ex, hy, ex + 1, hy + 2, p["eye"])
    if mouth:
        mx = hx + 1 if kind == "neko" else hx + 9
        cv.rect(mx, hy - 5, mx + 1, hy - 4, p["eye"])

    cv.outline(p["outline"])
    return cv


# ---------------------------------------------------------------- frames

def common_frames(kind):
    walk_legs = [(2, -2, -2, 2), (0, 0, 0, 0), (-2, 2, 2, -2), (0, 0, 0, 0)]
    walk_lift = [(0, 0, 0, 0), (0, 1, 0, 1), (0, 0, 0, 0), (1, 0, 1, 0)]
    return {
        "idle": [draw(kind, bob=b, tail=t, blink=(i == 3))
                 for i, (b, t) in enumerate([(0, 0), (1, 0.3), (1, 0.6), (0, 0.3)])],
        "walk": [draw(kind, bob=i % 2, legs=walk_legs[i], lift=walk_lift[i], tail=0.3 * (i % 2))
                 for i in range(4)],
        "drag": [draw(kind, dangle=True, mouth=True, legs=(s, s, s, s), tail=-0.5)
                 for s in (-1, 1)],
        "fall": [draw(kind, dangle=True, mouth=True, legs=(-2, -2, 2, 2), lift=(2, 2, 2, 2), tail=t)
                 for t in (0.8, 1.0)],
        "land": [draw(kind, squash=s, blink=(s > 1)) for s in (3, 2, 1)],
    }


CHARACTERS = {
    "neko": {
        "name": "ねこ（仮）",
        "walkSpeed": 50,
        "poses": {
            "wave": ({"fps": 8, "loop": False, "weight": 3},
                     [draw("neko", paw=h) for h in (2, 5, 3, 5, 3, 0)]),
            "sit": ({"fps": 2, "loop": True, "duration": [3, 8], "weight": 1},
                    [draw("neko", sit=True, blink=(i == 3), tail=i % 2) for i in range(4)]),
        },
    },
    "inu": {
        "name": "いぬ（仮）",
        "walkSpeed": 70,
        "poses": {
            "wag": ({"fps": 10, "loop": True, "duration": [2, 4], "weight": 2},
                    [draw("inu", tail=t, tongue=True) for t in (-1, 0, 1, 0)]),
            "sit": ({"fps": 2, "loop": True, "duration": [3, 8], "weight": 1},
                    [draw("inu", sit=True, blink=(i == 3), tail=i % 2, tongue=(i < 2)) for i in range(4)]),
        },
    },
}

ANIMATION_SPECS = {
    "idle": {"fps": 4, "loop": True},
    "walk": {"fps": 8, "loop": True},
    "drag": {"fps": 4, "loop": True},
    "fall": {"fps": 8, "loop": True},
    "land": {"fps": 12, "loop": False},
}


def main():
    for kind, info in CHARACTERS.items():
        package = OUT / f"{kind}.deskpal"
        if package.exists():
            shutil.rmtree(package)

        animations = {}
        for key, frames in common_frames(kind).items():
            for i, frame in enumerate(frames):
                frame.save(package / "sprites" / key / f"{key}_{i:02d}.png")
            animations[key] = {"path": f"sprites/{key}", **ANIMATION_SPECS[key]}

        poses = []
        for name, (spec, frames) in info["poses"].items():
            for i, frame in enumerate(frames):
                frame.save(package / "sprites" / "pose" / name / f"{name}_{i:02d}.png")
            poses.append({"name": name, "path": f"sprites/pose/{name}", **spec})

        common_frames(kind)["idle"][0].save(package / "thumbnail.png")

        manifest = {
            "formatVersion": 1,
            "id": f"jp.sasayama.{kind}",
            "name": info["name"],
            "version": "0.1.0",
            "author": "ささやま",
            "spriteSize": {"width": SIZE, "height": SIZE},
            "displayScale": 2.0,
            "anchor": {"x": ANCHOR[0], "y": ANCHOR[1]},
            "facing": "right",
            "pixelArt": True,
            "hitInset": {"top": 18, "left": 4, "bottom": 0, "right": 4},
            "animations": animations,
            "poses": poses,
            "behavior": {"walkSpeed": info["walkSpeed"]},
        }
        (package / "character.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
        print(f"wrote {package.relative_to(OUT.parent.parent.parent)}")


if __name__ == "__main__":
    main()
