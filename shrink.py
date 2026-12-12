# -*- coding: utf-8 -*-
import os
from PIL import Image

base = r"D:\Backup\xwechat_files\wxid_v0sb3t6q3nut22_c2be\temp\RWTemp\2026-12\9e20f478899dc29eb19741386f9343c8"
trans = r"D:\Backup\xwechat_files\xwechat_files\wxid_v0sb3t6q3nut22_c2be\temp\RWTemp\2026-12\9e20f478899dc29eb19741386f9343c8"
out = r"C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview"
os.makedirs(out, exist_ok=True)

items = [
    ("w1.jpg", os.path.join(base, "f20f387328d3537beef922700d3cfca6.jpg")),
    ("w2.jpg", os.path.join(base, "1c9bfba97ee192feb1b30fa6c9737e26.jpg")),
    ("w3.jpg", os.path.join(base, "7b6c2dcff36d57fe1dbf03f99304dfd7.jpg")),
    ("w4.jpg", os.path.join(trans, "7da1ac5e73076f504c4060bad3da1515.jpg")),
    ("w5.jpg", os.path.join(base, "722e66ac33e7370c8c59377f4fa13ee6.jpg")),
]
for name, path in items:
    if not os.path.exists(path):
        print("缺", name, path)
        continue
    im = Image.open(path).convert("RGB")
    w, h = im.size
    if w > 1200:
        im = im.resize((1200, int(h * 1200 / w)), Image.LANCZOS)
    p = os.path.join(out, name)
    im.save(p, quality=82, optimize=True)
    print(name, im.size, os.path.getsize(p) // 1024, "KB")
