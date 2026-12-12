# -*- coding: utf-8 -*-
import os
from PIL import Image

out = r"C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview"
src = os.path.join(out, "w3.jpg")
im = Image.open(src).convert("RGB")
w, h = im.size
# 顶部丝印带
top = im.crop((0, int(h * 0.05), w, int(h * 0.45))).resize((1600, int(h * 0.40 * 1600 / w)), Image.LANCZOS)
top.save(os.path.join(out, "w3_top.jpg"), quality=88)
# 左半 与 右半 分别放大
left = im.crop((0, int(h * 0.05), int(w * 0.52), int(h * 0.45))).resize((1500, int(h * 0.40 * 1500 / (w * 0.52))), Image.LANCZOS)
left.save(os.path.join(out, "w3_left.jpg"), quality=88)
right = im.crop((int(w * 0.45), int(h * 0.05), w, int(h * 0.45))).resize((1500, int(h * 0.40 * 1500 / (w * 0.55))), Image.LANCZOS)
right.save(os.path.join(out, "w3_right.jpg"), quality=88)
print(top.size, left.size, right.size)
