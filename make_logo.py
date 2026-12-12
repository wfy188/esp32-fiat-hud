"""从 fiat_raw.png 生成定尺寸的 LVGL ALPHA_8BIT 图片 C 数组。
用法: python make_logo.py <目标宽度px>
"""
import sys
from PIL import Image

SRC = r"C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\assets\fiat_raw.png"
OUT = r"C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\esp32_hud_v3\fiat_logo.cpp"

target_w = int(sys.argv[1]) if len(sys.argv) > 1 else 170

im = Image.open(SRC).convert("L")          # 灰度
# 源图是"白底深色字"，转成 alpha：字 = 不透明，白底 = 全透明
im = im.point(lambda p: 255 - p)
# 裁掉四周透明边
bbox = im.point(lambda p: 255 if p > 24 else 0).getbbox()
print("bbox:", bbox)
im = im.crop(bbox)

w, h = im.size
target_h = max(1, round(h * target_w / w))
im = im.resize((target_w, target_h), Image.LANCZOS)
print(f"输出尺寸: {target_w}x{target_h}")

data = list(im.tobytes())

lines = []
lines.append('/* 自动生成：fiat_logo.cpp  %dx%d  ALPHA_8BIT */' % (target_w, target_h))
lines.append('#include "lvgl.h"')
lines.append('')
lines.append('static const uint8_t fiat_logo_map[] = {')
for i in range(0, len(data), 32):
    chunk = data[i:i + 32]
    lines.append('  ' + ','.join('0x%02x' % b for b in chunk) + ',')
lines.append('};')
lines.append('')
lines.append('extern const lv_img_dsc_t fiat_logo;')
lines.append('const lv_img_dsc_t fiat_logo = {')
lines.append('  { LV_IMG_CF_ALPHA_8BIT, 0, 0, %d, %d },' % (target_w, target_h))
lines.append('  %d,' % (target_w * target_h))
lines.append('  fiat_logo_map,')
lines.append('};')

with open(OUT, "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lines) + "\n")
print("已写入:", OUT, len(data), "字节")
