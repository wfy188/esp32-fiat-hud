# -*- coding: utf-8 -*-
"""
ESP32 HUD 圆屏外壳 v2 —— FFC 版
实测（用户照片判读）：
  · 板 Φ55，M2 铜柱在板边缘 r≈27.5（不是官方图纸的 r21），角度约 0°/120°/240°（15PIN 在 6 点钟）
  · 18PIN 白色 FFC 座在 12 点钟方向（背面照片上方，丝印 "18"）
  · 模组整厚 9.10mm
结构思路：不再依赖模组铜柱的角度（照片测量有±8°误差），改成
         前壳内壁做 3 个螺丝柱（60°/180°/300°，r29.5，落在 Φ63 内腔与 Φ55 模组之间的 4mm 环带里），
         后盖穿过它们拧 M2 自攻螺丝，靠后盖内侧的压环把模组顶在前边框上。
输出：hud_case_front.stl / hud_case_back.stl
单位 mm；z=0 为屏幕正面
"""
import math, os
import trimesh

OUT = os.path.dirname(os.path.abspath(__file__))

R_OUT      = 34.0
WALL       = 2.5
R_IN       = R_OUT - WALL          # 31.5
BEZEL_T    = 1.6
OPEN_R     = 23.4

MOD_Z0     = 1.0                   # 模组玻璃前表面
MOD_D      = 9.1
CLEAR_BACK = 0.5
BARREL_TOP = MOD_Z0 + MOD_D + CLEAR_BACK        # 10.6
COVER_T    = 2.2

BOSS_R     = 29.5                  # 螺丝柱半径（Φ63 内腔与 Φ55 模组之间的环带）
BOSS_D     = 3.6
BOSS_ANGS  = (60.0, 180.0, 300.0)  # 避开铜柱（0/120/240）
PILOT_R    = 0.8                   # M2 自攻预钻孔 Φ1.6

PRESS_R0   = 21.0                  # 后盖压环（压在模组背面，避开铜柱 r27.5）
PRESS_R1   = 24.5
PRESS_H    = 1.1

FFC_ANGLE  = 90.0                  # 12 点钟：18PIN FFC 座所在
FFC_W      = 20.0
FFC_H      = 2.4


def cyl(r, z0, z1, seg=96, cx=0.0, cy=0.0):
    m = trimesh.creation.cylinder(radius=r, height=(z1 - z0), sections=seg)
    m.apply_translation((cx, cy, (z0 + z1) / 2.0))
    return m


def polar(angle_deg, r):
    a = math.radians(angle_deg)
    return math.cos(a) * r, math.sin(a) * r


def radial_box(angle_deg, w_tangential, r0, r1, z0, z1):
    a = math.radians(angle_deg)
    m = trimesh.creation.box(extents=(r1 - r0, w_tangential, z1 - z0))
    m.apply_transform(trimesh.transformations.rotation_matrix(a, [0, 0, 1]))
    m.apply_translation((math.cos(a) * (r0 + r1) / 2.0,
                         math.sin(a) * (r0 + r1) / 2.0, (z0 + z1) / 2.0))
    return m


# ================= 前壳 =================
front = cyl(R_OUT, 0, BARREL_TOP)
front = front.difference(cyl(R_IN, MOD_Z0, BARREL_TOP + 1))          # 内腔
front = front.difference(cyl(OPEN_R, -1, BEZEL_T + 0.2))             # 正面开孔

# 3 个螺丝柱（在环带里，从边框内侧长到筒身顶）
for ang in BOSS_ANGS:
    x, y = polar(ang, BOSS_R)
    front = front.union(cyl(BOSS_D / 2, BEZEL_T, BARREL_TOP, 32, x, y))
    front = front.difference(cyl(PILOT_R, BARREL_TOP - 4.0, BARREL_TOP + 1, 24, x, y))

# 12 点钟 FFC 出线槽
front = front.difference(radial_box(FFC_ANGLE, FFC_W, R_IN - 6.0, R_OUT + 1.0,
                                    BARREL_TOP - FFC_H, BARREL_TOP + 0.1))

# ================= 后盖 =================
back = cyl(R_OUT, BARREL_TOP, BARREL_TOP + COVER_T)
back = back.union(cyl(31.3, BARREL_TOP - 1.2, BARREL_TOP))           # 定位唇
back = back.difference(cyl(R_IN - 1.0, BARREL_TOP - 1.25, BARREL_TOP - 1.0))  # 唇内空

# 内侧压环：把模组顶在前边框上
back = back.union(cyl(PRESS_R1, BARREL_TOP - PRESS_H, BARREL_TOP, 64))
back = back.difference(cyl(PRESS_R0, BARREL_TOP - PRESS_H - 0.5, BARREL_TOP + 0.5, 64))

# 3 个螺丝过孔 + 外侧沉孔
for ang in BOSS_ANGS:
    x, y = polar(ang, BOSS_R)
    back = back.difference(cyl(1.1, BARREL_TOP - 1.0, BARREL_TOP + COVER_T + 0.5, 24, x, y))
    back = back.difference(cyl(2.1, BARREL_TOP + COVER_T - 1.3, BARREL_TOP + COVER_T + 0.5, 24, x, y))

# 让出 FFC 通道
back = back.difference(radial_box(FFC_ANGLE, FFC_W, R_IN - 6.0, R_OUT + 1.0,
                                  BARREL_TOP - 0.1, BARREL_TOP + COVER_T + 0.1))

front.export(os.path.join(OUT, "hud_case_front.stl"))
back.export(os.path.join(OUT, "hud_case_back.stl"))

for name, m in (("前壳", front), ("后盖", back)):
    b = m.bounds
    print(f"{name}: 体积 {m.volume/1000:.1f} cm3  "
          f"{b[1][0]-b[0][0]:.1f} × {b[1][1]-b[0][1]:.1f} × {b[1][2]-b[0][2]:.1f} mm  "
          f"水密={m.is_watertight}")
print(f"总厚 {BARREL_TOP + COVER_T:.2f} mm")
