# -*- coding: utf-8 -*-
"""外壳尺寸示意图（v2 FFC 版：前视图 + 后视图 + 剖视），输出 hud_case_dims.png"""
import math, os
from PIL import Image, ImageDraw, ImageFont

OUT = os.path.dirname(os.path.abspath(__file__))
W, H = 1320, 1060
img = Image.new("RGB", (W, H), "white")
d = ImageDraw.Draw(img)
F = "C:/Windows/Fonts/msyh.ttc"
f  = ImageFont.truetype(F, 18)
fs = ImageFont.truetype(F, 17)
fb = ImageFont.truetype(F, 26)
BLUE  = (30, 110, 220)
GREY  = (120, 120, 120)
BLACK = (25, 25, 25)
RED   = (200, 30, 46)
GREEN = (20, 150, 80)


def box(xy, **kw):
    x0, y0, x1, y1 = xy
    d.rectangle([min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)], **kw)


def dim_h(x1, x2, y, text):
    d.line([(x1, y), (x2, y)], fill=BLUE, width=1)
    for x in (x1, x2):
        d.line([(x, y - 6), (x, y + 6)], fill=BLUE, width=2)
    tw = d.textlength(text, font=fs)
    mx = (x1 + x2) / 2
    box([mx - tw / 2 - 4, y - 24, mx + tw / 2 + 4, y - 4], fill="white")
    d.text((mx - tw / 2, y - 26), text, font=fs, fill=BLUE)


def dim_v(y1, y2, x, text):
    y0, y3 = min(y1, y2), max(y1, y2)
    d.line([(x, y0), (x, y3)], fill=BLUE, width=1)
    for y in (y0, y3):
        d.line([(x - 6, y), (x + 6, y)], fill=BLUE, width=2)
    d.text((x + 8, (y0 + y3) / 2 - 10), text, font=fs, fill=BLUE)


d.text((40, 24), "ESP32 HUD 圆屏外壳 v2 · FFC 版（壳内只装屏，ESP32 板外置）", font=fb, fill=BLACK)

# ================= 前视图 =================
cx, cy, s = 225, 260, 3.4
rad, r2 = 34 * s, 23.4 * s
d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], outline=BLACK, width=3)
d.ellipse([cx - r2, cy - r2, cx + r2, cy + r2], outline=GREY, width=2)
d.text((cx - 56, cy - 10), "Φ46.8 开孔", font=fs, fill=GREY)
dim_h(cx - rad, cx + rad, cy + rad + 36, "Φ68")
d.text((cx - 36, cy + rad + 58), "前视图", font=fb, fill=BLACK)

# ================= 后视图 =================
bx, by = 700, 260
d.ellipse([bx - rad, by - rad, bx + rad, by + rad], outline=BLACK, width=3)
d.ellipse([bx - r2, by - r2, bx + r2, by + r2], outline=GREY, width=1)
d.text((bx - 26, by - 10), "Φ55 模组", font=fs, fill=GREY)

# 模组自带铜柱 r27.5，角度 0/120/240
for ang in (0, 120, 240):
    px = bx + math.cos(math.radians(ang)) * 27.5 * s
    py = by - math.sin(math.radians(ang)) * 27.5 * s
    d.ellipse([px - 7, py - 7, px + 7, py + 7], outline=RED, width=2)
# 打印螺丝柱 r29.5，角度 60/180/300
for ang in (60, 180, 300):
    px = bx + math.cos(math.radians(ang)) * 29.5 * s
    py = by - math.sin(math.radians(ang)) * 29.5 * s
    d.ellipse([px - 8, py - 8, px + 8, py + 8], outline=BLUE, width=2)
d.text((bx - 34, by + rad + 110), "红 = 模组铜柱 r27.5（不用）", font=fs, fill=RED)
d.text((bx + 210, by + rad + 110), "蓝 = 打印螺丝柱 r29.5×3", font=fs, fill=BLUE)

# 12 点钟 FFC 槽
hw, hh = 20 / 2 * s, 2.4 * s
box([bx - hw, by - rad, bx + hw, by - rad + hh], fill=GREEN)
d.text((bx - hw, by - rad - 30), "20 × 2.4 出线槽（12 点钟）", font=fs, fill=GREEN)
dim_h(bx - rad, bx + rad, by + rad + 60, "Φ68")
d.text((bx - 130, by + rad + 78), "后视图", font=fb, fill=BLACK)

# ================= 剖视图 =================
sx, sy, ss = 470, 555, 8.0
X = lambda mm: sx + mm * ss
Y = lambda mm: sy + mm * ss

box([X(-34), Y(0), X(-31.5), Y(10.6)], outline=BLACK, width=3)
box([X(31.5), Y(0), X(34), Y(10.6)], outline=BLACK, width=3)
box([X(-34), Y(10.6), X(34), Y(12.8)], outline=BLACK, width=3)
box([X(-34), Y(0), X(-23.4), Y(1.6)], outline=BLACK, width=3)
box([X(23.4), Y(0), X(34), Y(1.6)], outline=BLACK, width=3)
box([X(-27.5), Y(1.0), X(27.5), Y(10.1)], fill=(232, 238, 250), outline=GREY)
box([X(-22.84), Y(0.4), X(22.84), Y(1.0)], fill=(220, 228, 245), outline=GREY)
box([X(-30), Y(10.1), X(-9), Y(10.6)], fill=(250, 222, 150), outline=GREY)
# 螺丝柱
box([X(27.7), Y(1.6), X(31.3), Y(10.6)], fill=(210, 210, 210), outline=BLUE)
# 压环
box([X(21), Y(9.5), X(24.5), Y(10.6)], fill=(255, 236, 200), outline=GREEN)

d.line([(X(-20), Y(6.0)), (X(-36), Y(14.6))], fill=GREY, width=1)
d.text((X(-36), Y(14.6) + 6), "① 模组 Φ55 / 厚 9.1", font=fs, fill=GREY)
d.line([(X(29), Y(10.0)), (X(40), Y(18.4))], fill=BLUE, width=1)
d.text((X(40), Y(18.4) + 6), "② 螺丝柱 M2×3", font=fs, fill=BLUE)
d.line([(X(22), Y(9.6)), (X(8), Y(19.6))], fill=GREEN, width=1)
d.text((X(4), Y(19.9)), "③ 后盖压环", font=fs, fill=GREEN)

dim_h(X(-34), X(34), Y(22.6), "Φ68")
dim_v(Y(0), Y(12.8), X(46), "总厚 12.8")
d.text((X(-34), Y(25.2)), "剖视图", font=fb, fill=BLACK)

# ================= 说明 =================
notes = [
    "前壳：外径 Φ68、内腔 Φ63、壁厚 2.5、正面开孔 Φ46.8、边框 1.6，筒身到 z10.6（容 9.1mm 模组 + 0.5 余量）。",
    "螺丝：前壳内壁 3 个 Φ3.6 螺丝柱（r29.5 / 60°、180°、300°，落在模组外的 4mm 环带里），与模组自带铜柱错开 60°。",
    "后盖：Φ68×2.2、定位唇 1.2；Φ2.2 过孔 + Φ4.2 沉孔，M2×12 自攻进螺丝柱；内侧 Φ49~Φ42 压环把模组顶在边框上。",
    "出线：12 点钟开 20×2.4 槽，18PIN 0.5mm FFC 平铺穿出（照片里该白座丝印 “18”，位于背面正上方）。",
    "总厚 12.8mm。模组自带铜柱在板边 r27.5、0/120/240°，本次不用它，避开角度测量误差。",
    "打印：前壳正面朝下、后盖外侧朝下，层高 0.2、3 圈壁、20% 填充；车内高温务必 PETG / ABS，不要 PLA。",
]
y = 855
for t in notes:
    d.text((40, y), t, font=f, fill=BLACK)
    y += 28

img.save(os.path.join(OUT, "hud_case_dims.png"))
print("ok")
