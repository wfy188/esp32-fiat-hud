# FIAT HUD — ESP32-S3 圆形副驾屏

给 2015 款菲亚特致悦（Ottimo）原车 WinCE + 凯立德车机加装的**圆形导航副屏**。原车系统完整保留，副屏独立工作：通过手机端 AutoJs6 脚本抓取百度地图导航状态，经 WiFi 推送到 ESP32-S3，在 1.85 寸圆屏上显示方向箭头、剩余距离、路名、车速、时钟和歌名。

## 硬件

| 部件 | 型号 |
|---|---|
| 显示屏 | 微雪 1.85inch Touch LCD Module（360×360 QSPI，ST77916 + CST816S 触摸） |
| 主控 | ESP32-S3 开发板（16MB Flash / 8MB PSRAM，自绘板 `ESP32-S3 2025-V1.4`） |
| 外壳 | 3D 打印 Φ68 圆壳（`case/`） |

### 引脚分配（实测可用）

| 信号 | ESP32 GPIO |
|---|---|
| LCD SCLK（QSPI CLK） | 12 |
| LCD CS | 10 |
| LCD IO0 / IO1 / IO2 / IO3 | 11 / 13 / 14 / 15 |
| LCD RST | 9 |
| LCD 背光 BL | 7 |
| TP SDA | 4 |
| TP SCL | 5 |
| TP RST | 17（**仅作上拉输入，不驱动**） |
| TP INT | 6（固件已改为 I2C 轮询，可不接） |

### 接线踩过的坑

1. **GPIO8 不可用**：这块自制板上 GPIO8 一旦被驱动，屏幕立刻黑屏只剩背光。触摸 RST 因此从 8 改到 17。
2. **触摸 RST 不能驱动**：该脚与屏复位通路相连，屏初始化完成后再拉低等于给屏补一次复位，画面消失。固件改为 `INPUT_PULLUP`，靠 CST816S 自身上电复位。
3. **CST816S 必须关自动休眠**：静止一段时间后芯片进入休眠，I2C 直接不应答（表现为"能识别触摸芯片但怎么点都没反应"）。初始化写 `0xFA=0x01` 关闭自动休眠，并保留连续 NACK 时自动唤醒的兜底。
4. **QSPI 时钟**：20MHz 初始化失败，4MHz 可用，主固件跑 10MHz。
5. **ST77916 初始化表缺两条命令会出问题**：缺 `0x3A`（COLMOD=0x55）会斜条纹 + 镜像；缺 `0x36`（MADCTL）会旋转 90°，最终 `rotation = 1`。

## 软件

### 固件（`esp32_hud_v3/`）

Arduino 框架 + LVGL。功能：

- 双页面：**导航页**（方向箭头、剩余距离、路名、蓝环、红绿灯倒计时、歌名）与**码表页**（大号车速、时钟、统计行）
- 触摸：单击切页、长按 1.2s 循环四档亮度（自动 / 100% / 55% / 28%）
- 开机：0.68s 出 LOGO，2.2s HTTP 就绪（AP 延后 8s 启动以免阻塞开机）
- 超速数字 400ms 红闪；无数据 30s 变暗、60s 自动回码表页

编译（arduino-cli）：

```
arduino-cli compile --fqbn "esp32:esp32:esp32s3:FlashSize=16M,PartitionScheme=app3M_fat9M_16MB,PSRAM=opi" ^
  --build-path build_v3 --libraries <你的库目录> esp32_hud_v3

arduino-cli upload -p COM7 --fqbn "esp32:esp32:esp32s3:FlashSize=16M,PartitionScheme=app3M_fat9M_16MB,PSRAM=opi" ^
  --input-dir build_v3 esp32_hud_v3
```

预编译固件见 `firmware/esp32_hud_v3.ino.bin`（烧到 `0x10000`）。

### HTTP / UDP 接口

| 接口 | 说明 |
|---|---|
| `GET /hud?t=&d=&tl=&tc=&th=&tm=&r=&s=&l=&mus=` | 推送导航状态（t=0 直行/1 左转/2 右转，d=剩余米数，s=车速，l=限速，mus=歌名） |
| `GET /mode?m=0\|1\|t` | 切页（0 导航 / 1 码表 / t 自动） |
| `GET/POST /wifi` | 配置 STA 连接 |
| `GET /set?l=80` | 设置限速 |
| `GET /` | 自检页 |
| UDP 8266 广播 | 每 3s 广播 `HUD <本机IP>`，供手机端自动发现 |

### 手机端（`hud_full.js`）

AutoJs6 脚本，运行在 OPPO Find X6 Pro：读取百度地图导航通知与无障碍节点，解析方向/距离/路名/限速/歌名，通过 UDP 广播发现板子 IP 后 POST 到 `/hud`。脚本含无障碍与通知监听权限的自动授权、运行降频。

### 外壳（`case/`）

`make_case.py` 参数化建模（trimesh + manifold3d），输出 `hud_case_front.stl` / `hud_case_back.stl`，`make_dims.py` 生成尺寸示意图。

- 外径 Φ68、内腔 Φ63、壁厚 2.5、正面开孔 Φ46.8、边框 1.6
- 筒身 z10.6，容纳 9.1mm 厚模组
- 3 个 Φ3.6 螺丝柱（r29.5 / 60°、180°、300°），与模组自带铜柱错开 60°
- 后盖 Φ68×2.2，M2 自攻，内侧压环把模组顶在边框上
- 12 点钟 20×2.4 出线槽（18PIN 0.5mm FFC）

## 目录

```
esp32_hud_v3/     固件源码（.ino + 字库 + LOGO + 屏初始化表）
firmware/         预编译 bin
case/             外壳 STL 与建模脚本
hud_full.js       手机端 AutoJs6 脚本
采购与准备清单.md   物料清单
接线图_QSPI.png    接线示意
```

## 状态

屏显、触摸（单击切页 / 长按亮度）、WiFi 热点、开机 2.2s 均已验证。装车实测（真车 GPS 车速、隧道变暗、与原车凯立德共用时的供电稳定性）尚未完成。