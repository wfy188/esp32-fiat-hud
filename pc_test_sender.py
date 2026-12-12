"""PC 端联调脚本：模拟手机发导航指令给 ESP32 副屏

用法：
  1. 电脑连上 ESP32 的热点 HUD（密码 12345678）
  2. 浏览器先打开 http://192.168.4.1/ 确认能通
  3. python pc_test_sender.py
"""

import itertools
import time
import urllib.parse
import urllib.request

BASE = "http://192.168.4.1/hud"

# t 转向 0直行 1左转 2右转 3掉头 4左前 5右前
# d 距离(米)  l 限速  r 路名
CASES = [
    (2, 300, 60, "ZhongShan Rd"),
    (2, 80, 60, "ZhongShan Rd"),
    (1, 1500, 40, "Jiefang Ave"),
    (0, 200, 80, "G316"),
    (3, 50, 0, "U-turn"),
]


def send(turn: int, dist: int, limit: int, road: str) -> str:
    qs = urllib.parse.urlencode(
        {"t": turn, "d": dist, "l": limit, "r": road}, encoding="utf-8"
    )
    url = f"{BASE}?{qs}"
    try:
        with urllib.request.urlopen(url, timeout=1) as resp:
            return resp.read().decode("utf-8", "ignore").strip()
    except Exception as e:  # noqa: BLE001
        return f"ERR {e}"


if __name__ == "__main__":
    for turn, dist, limit, road in itertools.cycle(CASES):
        print(f"-> t={turn} d={dist} l={limit} r={road}  {send(turn, dist, limit, road)}")
        time.sleep(3)
