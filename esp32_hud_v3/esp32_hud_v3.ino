/*
  ============================================================
  ESP32-S3 导航副屏  v3 —— ST77916 360×360 圆屏 + LVGL 8.3.10
  ============================================================
  硬件：ESP32-S3-N16R8 + 微雪 1.85 寸圆屏（ST77916 + CST816S）
  显示：4 线 SPI（模块 15PIN 是 SCL/SDA/RS/CS，不是 QSPI 四数据线）
  触摸：本版未接

  ★ 联网方式（v3 改动）
     默认 STA：ESP32 连【手机热点】，手机保持 4G/5G 上网，蓝牙照旧连车机。
     热点名/密码存在 NVS 里，掉电不丢。
     首次使用：ESP32 连不上会退成热点 HUD / 12345678，
               手机连它，浏览器打开 http://192.168.4.1/wifi 填热点名和密码。
     连上后串口打印真实 IP，导航页左上也会显示 IP，手机端按那个 IP 发数据。

  接口
     GET /hud?t=2&d=300&tl=12&tc=1&th=8&tm=35&r=中岳路&s=42
       t  转向 0直行 1左转 2右转 3掉头 4左前 5右前
       d  剩余距离(米) -1 未知
       tl 红绿灯剩余秒 0 不显示（固件侧自动隐藏）
       tc 1 红灯 2 绿灯
       th/tm 手机当前时:分（可选，优先于 NTP）
       r  路名 UTF-8
       s  车速(km/h) 0 不显示

     GET /mode?m=0        切到导航页（并关掉自动切页）
     GET /mode?m=1        切到码表页（并关掉自动切页）
     GET /mode?m=1&rst=1  切到码表页并清零行程
     GET /mode?m=t        导航/码表来回切
     GET /mode?auto=1    重新开启自动切页（20 秒无导航数据自动回码表）

  依赖库：GFX_Library_for_Arduino 1.7.0、lvgl 8.3.10
  lv_conf.h 放 D:\Backup\Documents\Arduino\libraries\lv_conf.h

  ★★ Arduino IDE 必选设置
     开发板 ESP32S3 Dev Module / Flash 16MB / 分区 16M Flash(3MB APP/9.9MB FATFS)
     PSRAM OPI PSRAM / USB CDC On Boot Enabled / 上传 921600
  ============================================================
*/

#include <WiFi.h>
#include <WiFiUdp.h>
#include <Wire.h>
WiFiUDP g_udp;
#include <WebServer.h>
#include <Preferences.h>
#include <time.h>
#include <Arduino_GFX_Library.h>
#include <lvgl.h>

/* ST77916 1.85 寸专用初始化序列（转自微雪官方 ESP-IDF 例程） */
#include "st77916_185_init.h"

/* 自己生成的 Furore 数字字体（用户指定，块状几何风格） */
extern const lv_font_t font_furore_155;
extern const lv_font_t font_furore_62;
extern const lv_font_t font_furore_34;
extern const lv_font_t font_furore_28;
extern const lv_font_t font_furore_24;   /* 导航页时钟，避开左侧圆环 */
extern const lv_font_t font_stat_18;   /* 黑体 18px，只含"最高均·数字.km " */

/* ---------------- 引脚（1.85" QSPI 屏，15PIN 丝印核对） ---------------- */
#define PIN_CS    10
#define PIN_SCK   12
#define PIN_D0    11   /* LCD_IO0 */
#define PIN_D1    13   /* LCD_IO1 */
#define PIN_D2    14   /* LCD_IO2 */
#define PIN_D3    15   /* LCD_IO3 */
#define PIN_RST    9
#define PIN_BL     7   /* LEDA 背光 */

#define SCREEN_W 360
#define SCREEN_H 360

#define AP_SSID "HUD"
#define AP_PASS "12345678"

/* ---------------- 显示 ---------------- */
Arduino_DataBus *bus = new Arduino_ESP32QSPI(PIN_CS, PIN_SCK, PIN_D0, PIN_D1, PIN_D2, PIN_D3);
Arduino_GFX *gfx = new Arduino_ST77916(bus, PIN_RST, 1, true, SCREEN_W, SCREEN_H,
                                       0, 0, 0, 0,
                                       st77916_185_init_operations,
                                       sizeof(st77916_185_init_operations));

static lv_disp_draw_buf_t draw_buf;
static lv_color_t buf1[SCREEN_W * 40];

static void disp_flush(lv_disp_drv_t *drv, const lv_area_t *area, lv_color_t *color_p)
{
  gfx->draw16bitRGBBitmap(area->x1, area->y1, (uint16_t *)color_p,
                          area->x2 - area->x1 + 1, area->y2 - area->y1 + 1);
  lv_disp_flush_ready(drv);
}

/* ---------------- 全局数据 ---------------- */
volatile int   g_turn  = 0;
volatile int   g_dist  = -1;
volatile int   g_tl    = 0;   /* 红绿灯剩余秒，0=无 */
volatile unsigned long g_tlMs = 0;   /* 收到 tl 的时刻，本地递减用 */
volatile int   g_tc    = 0;   /* 1=红灯 2=绿灯 0=无 */
volatile int   g_limit = 0;   /* 超速阈值 km/h，0=不判断 */
volatile float g_speed = 0;
String         g_road  = "";
String         g_music = "";
String         g_musicShown = "";
volatile bool  g_dirty = true;
volatile int   g_mode  = 0;          // 0 导航 / 1 码表
volatile bool  g_modeDirty = false;
volatile bool  g_auto  = true;       // 自动切页：20 秒有导航数据走导航页，否则码表
unsigned long  g_lastHudMs = 0;

/* 时钟：手机端传的优先（th/tm），否则用 NTP */
volatile int   g_hour = -1, g_min = -1;

String g_ipStr = "";
String g_ssid = "";      /* 当前配好的热点名/密码（后台重连用） */
String g_pass = "";
bool   g_apPending = false;   /* 自己的 AP 待延后启动 */

/* 触摸（CST816S，I2C）：单击切页，长按调亮度 */
bool           g_touchOk = false;
volatile int   g_blLevel = 0;        /* 0=自动 1=100% 2=55% 3=28% */
volatile bool  g_autoHold = false;   /* 手动切页后暂停自动切页 */
unsigned long  g_autoHoldMs = 0;

/* 码表统计 */
float g_odo_km = 0;
float g_vmax   = 0;
double g_vsum  = 0;      // 速度*时间 累加（km/h × s）
float g_runT   = 0;      // 行驶总时长（秒）
unsigned long g_lastTick = 0;

Preferences prefs;
WebServer server(80);

/* ---------------- 界面对象 ---------------- */
lv_obj_t *scr_nav = NULL;
lv_obj_t *scr_dash = NULL;

/* 导航页 */
lv_obj_t *lab_road, *lab_num, *lab_unit, *lab_tl, *dot_tl, *cont_arrow, *lab_nav_spd, *lab_nav_clock, *lab_nav_music, *lab_nav_lim;
static lv_obj_t *lines[6];
static lv_point_t pts[6][2];

/* 码表页 */
lv_obj_t *dash_arc, *dash_v, *dash_unit, *dash_stat, *dash_ip, *lab_clock, *lab_music;

/* ================= 箭头 ================= */
static void build_arrow(int kind)
{
  int n = 0;
  switch (kind) {
    case 0:
      pts[0][0] = {90, 156}; pts[0][1] = {90, 22};
      pts[1][0] = {90, 22};  pts[1][1] = {53, 67};
      pts[2][0] = {90, 22};  pts[2][1] = {127, 67};
      n = 3; break;
    case 1:
      pts[0][0] = {90, 156}; pts[0][1] = {90, 77};
      pts[1][0] = {90, 77};  pts[1][1] = {36, 77};
      pts[2][0] = {36, 77};  pts[2][1] = {70, 41};
      pts[3][0] = {36, 77};  pts[3][1] = {70, 113};
      n = 4; break;
    case 2:
      pts[0][0] = {90, 156}; pts[0][1] = {90, 77};
      pts[1][0] = {90, 77};  pts[1][1] = {144, 77};
      pts[2][0] = {144, 77}; pts[2][1] = {110, 41};
      pts[3][0] = {144, 77}; pts[3][1] = {110, 113};
      n = 4; break;
    case 3:
      pts[0][0] = {120, 156}; pts[0][1] = {120, 62};
      pts[1][0] = {120, 62};  pts[1][1] = {54, 62};
      pts[2][0] = {54, 62};   pts[2][1] = {54, 125};
      pts[3][0] = {54, 125};  pts[3][1] = {30, 91};
      pts[4][0] = {54, 125};  pts[4][1] = {78, 91};
      n = 5; break;
    case 4:   // 左前方
      pts[0][0] = {90, 156}; pts[0][1] = {60, 84};
      pts[1][0] = {60, 84};  pts[1][1] = {29, 84};
      pts[2][0] = {60, 84};  pts[2][1] = {60, 55};
      n = 3; break;
    case 5:   // 右前方
      pts[0][0] = {90, 156}; pts[0][1] = {120, 84};
      pts[1][0] = {120, 84}; pts[1][1] = {151, 84};
      pts[2][0] = {120, 84}; pts[2][1] = {120, 55};
      n = 3; break;
    default:
      pts[0][0] = {90, 156}; pts[0][1] = {90, 60};
      pts[1][0] = {90, 60};  pts[1][1] = {120, 36};
      n = 2; break;
  }
  for (int i = 0; i < 6; i++) {
    if (i < n) {
      lv_line_set_points(lines[i], pts[i], 2);
      lv_obj_clear_flag(lines[i], LV_OBJ_FLAG_HIDDEN);
    } else {
      lv_obj_add_flag(lines[i], LV_OBJ_FLAG_HIDDEN);
    }
  }
}

/* ================= 导航页刷新 ================= */
static void refresh_clock();          /* 码表页和导航页共用 */

static void update_nav()
{
  refresh_clock();
  /* 路名；没有导航数据时显示 IP，方便手机填地址 */
  if (g_road.length() > 0) {
    lv_label_set_text(lab_road, g_road.c_str());
  } else if (g_ipStr.length() > 0) {
    lv_label_set_text(lab_road, ("IP " + g_ipStr).c_str());
  } else {
    lv_label_set_text(lab_road, "");
  }

  if (g_dist < 0) {
    lv_label_set_text(lab_num, "");
    lv_label_set_text(lab_unit, "");
  } else if (g_dist >= 1000) {
    char b[16];
    snprintf(b, sizeof(b), "%.1f", g_dist / 1000.0f);
    lv_label_set_text(lab_num, b);
    lv_label_set_text(lab_unit, "KM");
  } else {
    char b[16];
    snprintf(b, sizeof(b), "%d", g_dist);
    lv_label_set_text(lab_num, b);
    lv_label_set_text(lab_unit, "M");
  }
  lv_obj_align(lab_unit, LV_ALIGN_TOP_MID, 0, 276);

  /* 歌曲一行（导航页底部） */
  if (g_music.length() > 0 && g_music != g_musicShown) {
    g_musicShown = g_music;
    lv_label_set_text(lab_nav_music, g_music.c_str());
  }
  if (g_music.length() > 0) lv_obj_clear_flag(lab_nav_music, LV_OBJ_FLAG_HIDDEN);
  else                      lv_obj_add_flag(lab_nav_music, LV_OBJ_FLAG_HIDDEN);

  /* 红绿灯倒计时：右上固定大小圆点（颜色表红/绿）+ 秒数，最后 3 秒数字闪 */
  if (g_tl > 0 && g_tc != 0) {
    int eff = g_tl - (int)((millis() - g_tlMs) / 1000UL);   /* 本地递减，秒数平滑 */
    if (eff < 0) eff = 0;

    char b[8];
    snprintf(b, sizeof(b), "%d", eff);
    lv_label_set_text(lab_tl, b);
    lv_obj_set_style_bg_color(dot_tl,
        lv_color_hex(g_tc == 1 ? 0xE8252C : 0x2ECC71), 0);

    /* 最后 3 秒：只有圆点闪，节奏跟秒数走的频率一致（1Hz，亮 0.5s 灭 0.5s）；
       数字始终正常显示，不参与闪烁 */
    bool blink = (eff <= 3 && eff > 0);
    bool dotOn = true;
    if (blink) {
      unsigned long ph = (millis() - g_tlMs) % 1000UL;   /* 与秒数跳变同步 */
      dotOn = (ph < 500UL);
    }
    lv_obj_set_style_opa(dot_tl, dotOn ? LV_OPA_COVER : LV_OPA_TRANSP, 0);
    lv_obj_set_style_opa(lab_tl, LV_OPA_COVER, 0);

    lv_obj_clear_flag(dot_tl, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clear_flag(lab_tl, LV_OBJ_FLAG_HIDDEN);
    lv_obj_align(lab_tl, LV_ALIGN_TOP_MID, 98, 117);
  } else {
    lv_obj_add_flag(dot_tl, LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_flag(lab_tl, LV_OBJ_FLAG_HIDDEN);
  }

  /* 车速：箭头左侧，与右侧倒计时对称；超速变红 */
  {
    int spd = (int)(g_speed + 0.5f);
    if (spd < 0) spd = 0;
    char b[8];
    snprintf(b, sizeof(b), "%d", spd);
    lv_label_set_text(lab_nav_spd, b);
    bool over = (g_limit > 0 && spd > g_limit);
    bool blinkOn = over && (((millis() / 400) % 2) == 0);   /* 超速：红色 400ms 闪 */
    lv_obj_set_style_text_color(lab_nav_spd,
        lv_color_hex(over ? (blinkOn ? 0xE8252C : 0x601015) : 0xFFFFFF), 0);
  }

  /* 限速显示：暂时关闭（字号太小看不清，后续再设计） */

  build_arrow(g_turn);

  /* 数据超过 30 秒没更新：整体压暗，提示"这是旧信息"（回后台/接电话时） */
  {
    bool stale = (millis() - g_lastHudMs > 30000UL) && (g_dist >= 0);
    lv_obj_set_style_text_color(lab_num,  lv_color_hex(stale ? 0x444444 : 0xFFFFFF), 0);
    lv_obj_set_style_text_color(lab_unit, lv_color_hex(stale ? 0x333333 : 0x9A9A9A), 0);
    lv_obj_set_style_text_color(lab_road, lv_color_hex(stale ? 0x333333 : 0x8A8A8A), 0);
    for (int i = 0; i < 6; i++)
      lv_obj_set_style_line_color(lines[i], lv_color_hex(stale ? 0x333333 : 0xFFFFFF), 0);
  }
}

/* ================= 转弯箭头：常亮，不做呼吸脉冲 ================= */

/* ================= 背光自动调节 ================= */
/* 白天全亮，晚间 19-23 点降到 55%，深夜降到 28%；时间未知时按白天处理 */
static void refresh_backlight()
{
  if (PIN_BL < 0) return;
  int h = g_hour;
  if (h < 0 || h > 23) {
    time_t now = time(nullptr);
    if (now > 1600000000UL) {
      struct tm ti;
      localtime_r(&now, &ti);
      h = ti.tm_hour;
    } else {
      h = 12;
    }
  }
  int pct = (h >= 7 && h < 19) ? 100 : ((h >= 19 && h < 23) ? 55 : 28);
  if (g_blLevel == 1) pct = 100;        /* 长按触摸可强制档位 */
  else if (g_blLevel == 2) pct = 55;
  else if (g_blLevel == 3) pct = 28;
  ledcWrite(PIN_BL, (int)(255 * pct / 100));
}

/* ================= 触摸 CST816S（I2C 0x15） ================= */
#define TP_SDA 4
#define TP_SCL 5
#define TP_RST 17
#define TP_INT 6

static bool tpRead(uint8_t *buf, uint8_t n)
{
  Wire.beginTransmission(0x15);
  Wire.write(0x02);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(0x15, (int)n) != n) return false;
  for (uint8_t i = 0; i < n; i++) buf[i] = Wire.read();
  return true;
}

static bool tpWrite(uint8_t reg, uint8_t val)
{
  Wire.beginTransmission(0x15);
  Wire.write(reg);
  Wire.write(val);
  return Wire.endTransmission(true) == 0;
}

static void touchInit()
{
  pinMode(TP_INT, INPUT_PULLUP);
  /* 复位脚只做上拉输入，不主动驱动：这块板上该脚一旦被拉低驱动，屏会黑 */
  pinMode(TP_RST, INPUT_PULLUP);
  Wire.begin(TP_SDA, TP_SCL, 400000);
  delay(80);
  uint8_t b[6];
  g_touchOk = tpRead(b, 6);
  if (g_touchOk) {
    tpWrite(0xFE, 0x01);            /* 复位内部分配 */
    delay(5);
    tpWrite(0xFA, 0x01);            /* 关闭自动休眠，否则静止几十秒后芯片不再应答 */
    tpWrite(0xFB, 0xFF);            /* 唤醒 */
    delay(20);
    g_touchOk = tpRead(b, 6);
  }
  Serial.printf("[TP] SDA=%d SCL=%d RST=%d(仅上拉) INT=%d  %s\n", TP_SDA, TP_SCL, TP_RST, TP_INT,
                g_touchOk ? "CST816S OK(已关自动休眠)" : "未检测到触摸（不影响显示）");
}

/* 每 25ms 采样一次；松开时判断单击 / 长按 */
static void touchPoll()
{
  if (!g_touchOk) return;
  static bool     down = false;
  static uint32_t tDown = 0, lastRd = 0;
  if (millis() - lastRd < 25) return;
  lastRd = millis();

  bool now = false;
  uint8_t b[6];
  static uint16_t nackCnt = 0;
  if (tpRead(b, 6)) { now = ((b[0] & 0x0F) > 0); nackCnt = 0; }
  else if (++nackCnt > 20) {            /* 连续不应答，尝试唤醒一次 */
    nackCnt = 0;
    tpWrite(0xFA, 0x01); tpWrite(0xFB, 0xFF);
  }
  if (now && !down) {
    down = true; tDown = millis();
    Serial.printf("[TP] 按下 fingers=%d x=%d y=%d\n", b[0] & 0x0F, ((b[1]&0x0F)<<8)|b[2], ((b[3]&0x0F)<<8)|b[4]);
  } else if (!now && down) {
    down = false;
    uint32_t held = millis() - tDown;
    if (held > 1200) {                       /* 长按：亮度档循环 */
      g_blLevel = (g_blLevel + 1) & 3;
      refresh_backlight();
      Serial.printf("[TP] 长按 %lums -> 亮度档 %d\n", held, g_blLevel);
    } else if (held > 30) {                  /* 单击：切页，自动切页暂停 2 分钟 */
      g_auto = false; g_autoHold = true; g_autoHoldMs = millis();
      g_mode = (g_mode == 0) ? 1 : 0;
      g_modeDirty = true;
      Serial.printf("[TP] 单击 %lums -> 页面 %d\n", held, g_mode);
    }
  }
}

/* ================= 码表页刷新 ================= */
static void refresh_clock()
{
  int h = g_hour, m = g_min;
  if (h < 0 || h > 23 || m < 0 || m > 59) {
    time_t now = time(nullptr);
    if (now < 1600000000UL) {          /* NTP 未同步，也没有手机传来的时间 */
      lv_label_set_text(lab_clock, "00:00");
      lv_label_set_text(lab_nav_clock, "00:00");
      return;
    }
    struct tm ti;
    localtime_r(&now, &ti);
    h = ti.tm_hour;
    m = ti.tm_min;
  }
  char tb[8];
  snprintf(tb, sizeof(tb), "%02d:%02d", h, m);
  lv_label_set_text(lab_clock, tb);
  lv_label_set_text(lab_nav_clock, tb);
}

static void update_dash()
{
  refresh_clock();
  int v = (int)(g_speed + 0.5f);
  if (v < 0) v = 0;
  if (v > 180) v = 180;
  lv_arc_set_value(dash_arc, v);

  char b[16];
  snprintf(b, sizeof(b), "%d", v);
  lv_label_set_text(dash_v, b);

  /* 超速：超过阈值变红，并每 500ms 闪一次 */
  bool over = (g_limit > 0 && v > g_limit);
  bool blinkOn = over && (((millis() / 500) % 2) == 0);
  lv_obj_set_style_text_color(dash_v,
      lv_color_hex(over ? (blinkOn ? 0xE8252C : 0x7A1014) : 0xFFFFFF), 0);

  /* 音乐条 */
  if (g_music.length() > 0) {
    lv_label_set_text(lab_music, g_music.c_str());
    lv_obj_clear_flag(lab_music, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(lab_music, LV_OBJ_FLAG_HIDDEN);
  }

  char s[48];
  snprintf(s, sizeof(s), "最高%d  均%d  %.1fkm",
           (int)(g_vmax + 0.5f),
           (int)((g_runT > 1 ? (g_vsum / g_runT) : 0) + 0.5),
           g_odo_km);
  lv_label_set_text(dash_stat, s);

  /* IP 只在没连上热点时显示（配网用），连上就让位给别的信息 */
  if (WiFi.status() == WL_CONNECTED) {
    lv_obj_add_flag(dash_ip, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_label_set_text(dash_ip, g_ipStr.c_str());
    lv_obj_clear_flag(dash_ip, LV_OBJ_FLAG_HIDDEN);
  }
}

/* ================= 建界面 ================= */
/* 歌名/路名用：手生成的汉字字体（黑体 16px 2bpp，GB2312 一级汉字全含） */
LV_FONT_DECLARE(font_cjk_16);

static void style_screen(lv_obj_t *scr)
{
  lv_obj_set_style_bg_color(scr, lv_color_black(), 0);
  lv_obj_set_style_bg_opa(scr, LV_OPA_COVER, 0);
}

static void build_nav_ui()
{
  scr_nav = lv_obj_create(NULL);
  style_screen(scr_nav);

  /* 导航页蓝环：与码表页同一圈（336 直径 / 7px），纯装饰不表示进度；
     必须在其它控件之前建，才能压在底层 */
  {
    lv_obj_t *ring = lv_arc_create(scr_nav);
    lv_obj_set_size(ring, 336, 336);
    lv_obj_align(ring, LV_ALIGN_CENTER, 0, 0);
    lv_arc_set_range(ring, 0, 180);
    lv_arc_set_bg_angles(ring, 0, 359);
    lv_arc_set_rotation(ring, 0);
    lv_arc_set_value(ring, 0);
    lv_obj_set_style_arc_width(ring, 7, LV_PART_MAIN);
    lv_obj_set_style_arc_color(ring, lv_color_hex(0x1E7BFF), LV_PART_MAIN);
    lv_obj_set_style_arc_width(ring, 0, LV_PART_INDICATOR);
    lv_obj_set_style_arc_opa(ring, LV_OPA_TRANSP, LV_PART_INDICATOR);
    lv_obj_remove_style(ring, NULL, LV_PART_KNOB);
    lv_obj_clear_flag(ring, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_clear_flag(ring, LV_OBJ_FLAG_SCROLLABLE);
  }

  lab_road = lv_label_create(scr_nav);
  lv_obj_set_style_text_font(lab_road, &font_cjk_16, 0);
  lv_obj_set_style_text_color(lab_road, lv_color_hex(0x8A8A8A), 0);
  lv_obj_set_style_text_align(lab_road, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_width(lab_road, 260);
  lv_label_set_long_mode(lab_road, LV_LABEL_LONG_WRAP);
  lv_obj_align(lab_road, LV_ALIGN_TOP_MID, 0, 26);
  lv_label_set_text(lab_road, "");

  cont_arrow = lv_obj_create(scr_nav);
  lv_obj_remove_style_all(cont_arrow);
  lv_obj_set_size(cont_arrow, 180, 180);
  lv_obj_align(cont_arrow, LV_ALIGN_TOP_MID, 0, 46);
  lv_obj_clear_flag(cont_arrow, LV_OBJ_FLAG_SCROLLABLE);

  for (int i = 0; i < 6; i++) {
    lines[i] = lv_line_create(cont_arrow);
    lv_obj_set_style_line_width(lines[i], 20, 0);
    lv_obj_set_style_line_color(lines[i], lv_color_white(), 0);
    lv_obj_set_style_line_rounded(lines[i], true, 0);
    lv_obj_add_flag(lines[i], LV_OBJ_FLAG_HIDDEN);
  }

  lab_num = lv_label_create(scr_nav);
  lv_obj_set_style_text_font(lab_num, &font_furore_62, 0);
  lv_obj_set_style_text_color(lab_num, lv_color_white(), 0);
  lv_obj_align(lab_num, LV_ALIGN_TOP_MID, 0, 222);   /* 原 208 被 180px 箭头容器压住，下移 14 */
  lv_label_set_text(lab_num, "");

  lab_unit = lv_label_create(scr_nav);
  lv_obj_set_style_text_font(lab_unit, &lv_font_montserrat_20, 0);
  lv_obj_set_style_text_color(lab_unit, lv_color_hex(0x9A9A9A), 0);
  lv_obj_align_to(lab_unit, lab_num, LV_ALIGN_OUT_BOTTOM_MID, 0, 2);

  /* 红绿灯倒计时：实心圆点 + 秒数（数字与左侧车速同一水平线） */
  dot_tl = lv_obj_create(scr_nav);
  lv_obj_remove_style_all(dot_tl);
  lv_obj_set_size(dot_tl, 36, 36);
  lv_obj_set_style_radius(dot_tl, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_bg_opa(dot_tl, LV_OPA_COVER, 0);
  lv_obj_set_style_bg_color(dot_tl, lv_color_hex(0xE8252C), 0);
  lv_obj_set_pos(dot_tl, 260, 76);
  lv_obj_clear_flag(dot_tl, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_add_flag(dot_tl, LV_OBJ_FLAG_HIDDEN);

  lab_tl = lv_label_create(scr_nav);
  lv_obj_set_style_text_font(lab_tl, &lv_font_montserrat_32, 0);
  lv_obj_set_style_text_color(lab_tl, lv_color_white(), 0);
  lv_label_set_text(lab_tl, "");
  lv_obj_add_flag(lab_tl, LV_OBJ_FLAG_HIDDEN);

  /* 车速：右对齐锚定（右边界 x=112），三位数往左长，不挤箭头 */
  lab_nav_spd = lv_label_create(scr_nav);
  lv_obj_set_style_text_font(lab_nav_spd, &font_furore_34, 0);
  lv_obj_set_style_text_color(lab_nav_spd, lv_color_white(), 0);
  lv_obj_align(lab_nav_spd, LV_ALIGN_TOP_RIGHT, -272, 112);   /* 右边缘落在 x=88，箭头容器从 90 起，留 2px 缝 */
  lv_label_set_text(lab_nav_spd, "0");

  /* 时钟：贴在车速右下角，右边缘与车速对齐 */
  lab_nav_clock = lv_label_create(scr_nav);
  lv_obj_set_style_text_font(lab_nav_clock, &font_furore_24, 0);
  lv_obj_set_style_text_color(lab_nav_clock, lv_color_hex(0x8A8A8A), 0);
  lv_obj_align_to(lab_nav_clock, lab_nav_spd, LV_ALIGN_OUT_BOTTOM_RIGHT, -10, 7);   /* 往左收 10px，靠近车速数字 */
  lv_label_set_text(lab_nav_clock, "00:00");

  /* 歌曲：最底部一行，没有歌名时隐藏 */
  lab_nav_music = lv_label_create(scr_nav);
  lv_obj_set_style_text_font(lab_nav_music, &font_cjk_16, 0);
  lv_obj_set_style_text_color(lab_nav_music, lv_color_hex(0x8A8A8A), 0);
  lv_obj_set_style_text_align(lab_nav_music, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_width(lab_nav_music, 186);
  lv_label_set_long_mode(lab_nav_music, LV_LABEL_LONG_SCROLL_CIRCULAR);
  lv_obj_align(lab_nav_music, LV_ALIGN_TOP_MID, 0, 300);
  lv_label_set_text(lab_nav_music, "");
  lv_obj_add_flag(lab_nav_music, LV_OBJ_FLAG_HIDDEN);

}

static void build_dash_ui()
{
  scr_dash = lv_obj_create(NULL);
  style_screen(scr_dash);

  /* 整圈蓝色外环（参考参考图样式） */
  dash_arc = lv_arc_create(scr_dash);
  lv_obj_set_size(dash_arc, 336, 336);
  lv_obj_align(dash_arc, LV_ALIGN_CENTER, 0, 0);
  lv_arc_set_range(dash_arc, 0, 180);
  lv_arc_set_bg_angles(dash_arc, 0, 359);
  lv_arc_set_rotation(dash_arc, 0);
  lv_arc_set_value(dash_arc, 0);

  lv_obj_set_style_arc_width(dash_arc, 7, LV_PART_MAIN);
  lv_obj_set_style_arc_color(dash_arc, lv_color_hex(0x1E7BFF), LV_PART_MAIN);
  lv_obj_set_style_arc_width(dash_arc, 0, LV_PART_INDICATOR);
  lv_obj_set_style_arc_opa(dash_arc, LV_OPA_TRANSP, LV_PART_INDICATOR);
  lv_obj_remove_style(dash_arc, NULL, LV_PART_KNOB);
  lv_obj_clear_flag(dash_arc, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_clear_flag(dash_arc, LV_OBJ_FLAG_SCROLLABLE);

  /* 顶部时钟 */
  lab_clock = lv_label_create(scr_dash);
  lv_obj_set_style_text_font(lab_clock, &font_furore_34, 0);
  lv_obj_set_style_text_color(lab_clock, lv_color_hex(0x8A8A8A), 0);
  lv_obj_align(lab_clock, LV_ALIGN_TOP_MID, 0, 54);
  lv_label_set_text(lab_clock, "00:00");

  /* 中间大数字 */
  dash_v = lv_label_create(scr_dash);
  lv_obj_set_style_text_font(dash_v, &font_furore_155, 0);
  lv_obj_set_style_text_color(dash_v, lv_color_white(), 0);
  lv_obj_align(dash_v, LV_ALIGN_CENTER, 0, -10);
  lv_label_set_text(dash_v, "0");

  dash_unit = lv_label_create(scr_dash);
  lv_obj_set_style_text_font(dash_unit, &lv_font_montserrat_14, 0);
  lv_obj_set_style_text_color(dash_unit, lv_color_hex(0x8A8A8A), 0);
  lv_obj_align_to(dash_unit, dash_v, LV_ALIGN_OUT_BOTTOM_MID, 0, 16);
  lv_label_set_text(dash_unit, "km/h");

  /* 统计行 */
  dash_stat = lv_label_create(scr_dash);
  lv_obj_set_style_text_font(dash_stat, &font_stat_18, 0);
  lv_obj_set_style_text_color(dash_stat, lv_color_hex(0x9A9A9A), 0);
  lv_obj_align(dash_stat, LV_ALIGN_BOTTOM_MID, 0, -74);
  lv_label_set_text(dash_stat, "最高0  均0  0.0km");

  /* IP */
  dash_ip = lv_label_create(scr_dash);
  lv_obj_set_style_text_font(dash_ip, &lv_font_montserrat_14, 0);
  lv_obj_set_style_text_color(dash_ip, lv_color_hex(0x546E7A), 0);
  lv_obj_align(dash_ip, LV_ALIGN_BOTTOM_MID, 0, -40);
  lv_label_set_text(dash_ip, "");

  /* 音乐条（没有歌名时整行隐藏） */
  lab_music = lv_label_create(scr_dash);
  lv_obj_set_style_text_font(lab_music, &font_cjk_16, 0);
  lv_obj_set_style_text_color(lab_music, lv_color_hex(0x8A8A8A), 0);
  lv_obj_set_style_text_align(lab_music, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_width(lab_music, 186);
  lv_label_set_long_mode(lab_music, LV_LABEL_LONG_SCROLL_CIRCULAR);
  lv_obj_align(lab_music, LV_ALIGN_TOP_MID, 0, 300);
  lv_label_set_text(lab_music, "");
  lv_obj_add_flag(lab_music, LV_OBJ_FLAG_HIDDEN);
}

/* ================= HTTP ================= */
static void handleHud()
{
  g_turn  = server.arg("t").toInt();
  g_dist  = server.arg("d").toInt();
  g_tl    = server.arg("tl").toInt();
  g_tlMs  = millis();              /* 本地每秒递减，圆点才能平滑消失 */
  g_tc    = server.arg("tc").toInt();
  g_road  = server.arg("r");
  g_speed = server.arg("s").toFloat();
  if (server.hasArg("th")) g_hour = server.arg("th").toInt();
  if (server.hasArg("tm")) g_min  = server.arg("tm").toInt();
  if (server.hasArg("l")) { int lv = server.arg("l").toInt(); if (lv > 0) g_limit = lv; }
  if (server.hasArg("mus")) g_music = server.arg("mus");
  g_lastHudMs = millis();
  g_dirty = true;
  server.send(200, "text/plain; charset=utf-8", "ok");
}

static void handleMode()
{
  String m = server.arg("m");
  if (server.hasArg("auto")) g_auto = server.arg("auto") != "0";
  if (m == "0")      { g_mode = 0; g_auto = false; }
  else if (m == "1") { g_mode = 1; g_auto = false; }
  else if (m == "t") { g_mode = (g_mode == 0) ? 1 : 0; g_auto = false; }

  if (server.hasArg("rst")) {
    g_odo_km = 0; g_vmax = 0; g_vsum = 0; g_runT = 0;
  }
  g_modeDirty = true;
  server.send(200, "text/plain; charset=utf-8", g_mode == 0 ? "nav" : "dash");
}

static void handleWifiGet()
{
  String s0 = prefs.getString("ssid", "");
  String p0 = prefs.getString("pass", "");
  int    l0 = prefs.getInt("limit", 0);

  String html =
    "<!DOCTYPE html><html><head><meta charset='utf-8'>"
    "<meta name='viewport' content='width=device-width,initial-scale=1'>"
    "<title>HUD 设置</title></head>"
    "<body style='font-family:-apple-system,sans-serif;padding:24px;background:#111;color:#eee'>"
    "<h2>HUD 设置</h2>"
    "<p style='color:#999'>填一次就存住了，下次开机自动用，不用再填。</p>"
    "<form method='POST' action='/wifi'>"
    "<p>热点名称<br><input name='ssid' value='" + s0 + "' style='width:100%;padding:8px;font-size:16px'></p>"
    "<p>热点密码<br><input name='pass' value='" + p0 + "' style='width:100%;padding:8px;font-size:16px'></p>"
    "<p>超速阈值 km/h（0 = 不判断）<br><input name='limit' value='" + String(l0) + "' inputmode='numeric' style='width:100%;padding:8px;font-size:16px'></p>"
    "<p><button style='padding:12px 40px;font-size:16px'>保存</button></p>"
    "</form>"
    "<p style='color:#666;font-size:13px'>只改限速不用重启；改了热点才会重启。</p>"
    "</body></html>";
  server.send(200, "text/html; charset=utf-8", html);
}

static void handleWifiPost()
{
  String s = server.arg("ssid");
  String p = server.arg("pass");
  bool reconnect = false;

  if (s.length() > 0) {
    if (s != prefs.getString("ssid", "")) reconnect = true;
    prefs.putString("ssid", s);
    prefs.putString("pass", p);
  }

  String l = server.arg("limit");
  if (l.length() > 0) {
    int lv = l.toInt();
    if (lv < 0) lv = 0;
    prefs.putInt("limit", lv);
    g_limit = lv;
  }

  if (reconnect) {
    server.send(200, "text/html; charset=utf-8",
                "<meta charset='utf-8'><body style='background:#111;color:#eee;font-family:sans-serif;padding:24px'>"
                "<h3>已保存，正在重启连热点…</h3>");
    delay(800);
    ESP.restart();
  } else {
    server.send(200, "text/html; charset=utf-8",
                "<meta charset='utf-8'><body style='background:#111;color:#eee;font-family:sans-serif;padding:24px'>"
                "<h3>已保存</h3><p>限速阈值 " + String(g_limit) +
                " km/h，立即生效。返回 <a style='color:#4ea8ff' href='/wifi'>设置页</a></p>");
  }
}

/* 一键改限速：/set?l=80   0 = 不判断 */
static void handleSet()
{
  if (server.hasArg("l")) {
    int v = server.arg("l").toInt();
    if (v < 0) v = 0;
    prefs.putInt("limit", v);
    g_limit = v;
  }
  server.send(200, "text/plain; charset=utf-8", "ok l=" + String(g_limit));
}

static void handleRoot()
{
  String t = "ESP32-S3 HUD v3\n";
  t += "IP: " + g_ipStr + "\n";
  t += "mode: " + String(g_mode) + " (0 nav / 1 dash), auto=" + String(g_auto ? 1 : 0) + "\n";
  t += "GET /hud?t=&d=&tl=&tc=&th=&tm=&r=&s=\n";
  t += "GET /mode?m=0|1|t  (&rst=1 清行程, &auto=1 开自动切页)\n";
  t += "GET /wifi  设置（热点 + 超速阈值，存 NVS）\n";
  t += "GET /set?l=80  一键改超速阈值\n";
  server.send(200, "text/plain; charset=utf-8", t);
}

/* ================= 联网 ================= */
/* 连上热点的收尾：刷 IP、开 NTP（只做一次） */
static bool g_timeSynced = false;
static void onStaConnected()
{
  g_ipStr = WiFi.localIP().toString();
  Serial.print("[WiFi] STA OK  IP = ");
  Serial.println(g_ipStr);
  if (!g_timeSynced) {
    configTime(8 * 3600, 0, "ntp.aliyun.com", "ntp.tencent.com");   /* 东八区 */
    g_timeSynced = true;
  }
}

/* AP 常开（192.168.4.1 随时能进配网页）+ STA 后台自动重连：
   开车时热点可能比板子晚上线，靠 autoReconnect 自己连上，不用手动重启 */
static void wifiSetup()
{
  prefs.begin("hud", false);
  String ssid = prefs.getString("ssid", "");
  String pass = prefs.getString("pass", "");
  g_ssid = ssid; g_pass = pass;
  g_limit = prefs.getInt("limit", 0);   /* 超速阈值，填一次一直记住 */

  /* 只起 STA 并立刻发起连接，不等待结果（省掉原来最多 1.76s 的 softAP 阻塞） */
  WiFi.mode(WIFI_STA);
  if (ssid.length() > 0) {
    WiFi.setSleep(false);
    WiFi.setAutoReconnect(true);
    WiFi.begin(ssid.c_str(), pass.c_str());
    Serial.print("[WiFi] connecting to ");
    Serial.println(ssid);
  } else {
    Serial.println("[WiFi] 还没配网：手机连 HUD / 12345678，开 http://192.168.4.1/wifi");
  }
  g_apPending = true;   /* 自己的 AP 延后 8 秒再开，开机更快 */
}

/* 延后启动板子自己的 AP（不影响开机速度） */
static void apStart()
{
  WiFi.mode(WIFI_AP_STA);
  WiFi.softAP(AP_SSID, AP_PASS);
  Serial.print("[WiFi] AP = ");
  Serial.print(WiFi.softAPIP().toString());
  Serial.print("  ");
  Serial.print(AP_SSID);
  Serial.print(" / ");
  Serial.println(AP_PASS);
  if (WiFi.status() != WL_CONNECTED) g_ipStr = WiFi.softAPIP().toString();
  g_apPending = false;
}

/* ================= setup / loop ================= */
/* 开屏：Fiat 白色标志淡入 → 停留 → 淡出 */
extern const lv_img_dsc_t fiat_logo;

static void splash_play()
{
  lv_obj_t *sc = lv_obj_create(NULL);
  lv_obj_set_style_bg_color(sc, lv_color_black(), 0);
  lv_obj_set_style_bg_opa(sc, LV_OPA_COVER, 0);
  lv_obj_set_style_border_width(sc, 0, 0);
  lv_obj_set_style_pad_all(sc, 0, 0);
  lv_obj_clear_flag(sc, LV_OBJ_FLAG_SCROLLABLE);

  lv_obj_t *img = lv_img_create(sc);
  lv_img_set_src(img, &fiat_logo);
  lv_img_set_zoom(img, 256);          /* 图片已按 170×172 预生成，1:1 显示不缩放 */
  lv_obj_set_style_img_recolor(img, lv_color_white(), 0);
  lv_obj_set_style_img_recolor_opa(img, LV_OPA_COVER, 0);
  lv_obj_set_style_img_opa(img, 0, 0);
  lv_obj_align(img, LV_ALIGN_CENTER, 0, 0);
  Serial.printf("[Splash] img w=%d h=%d\n", fiat_logo.header.w, fiat_logo.header.h);



  lv_scr_load(sc);
  Serial.println("[Splash] 开屏页已加载");

  /* 不做动画：红标静态停留 0.8s，然后直接切下一页 */
  lv_obj_set_style_img_recolor(img, lv_color_make(0xC8, 0x10, 0x2E), 0);
  lv_obj_set_style_img_opa(img, 255, 0);
  lv_refr_now(NULL);       /* 先把红标整帧刷上去 */
  refresh_backlight();     /* 再开背光：屏幕亮起的第一画面就是 LOGO */
  unsigned long t0 = millis();
  while (millis() - t0 < 800) {
    lv_timer_handler();
    delay(10);
  }


  Serial.println("[Splash] 结束");
  lv_scr_load(scr_nav);   /* 先切走，再删开屏页；否则 act_scr 悬空会崩 */
  lv_obj_del(sc);
}

void setup()
{
  Serial.begin(115200);
  delay(300);
  Serial.println("\n[Booting] ESP32-S3 HUD v3");

#if PIN_BL >= 0
  ledcAttach(PIN_BL, 5000, 8);     /* 背光 PWM，用于按时间自动调亮度 */
  ledcWrite(PIN_BL, 0);            /* 先关背光：开机第一眼必须是 LOGO，不能先闪页面 */
#endif

  bool okTft = gfx->begin(10 * 1000 * 1000);   /* 杜邦线先 10MHz，稳了可试 20/40 */
  Serial.printf("[TFT] begin=%s\n", okTft ? "OK" : "FAILED");

  lv_init();
  lv_disp_draw_buf_init(&draw_buf, buf1, NULL, SCREEN_W * 40);

  static lv_disp_drv_t disp_drv;
  lv_disp_drv_init(&disp_drv);
  disp_drv.hor_res  = SCREEN_W;
  disp_drv.ver_res  = SCREEN_H;
  disp_drv.flush_cb = disp_flush;
  disp_drv.draw_buf = &draw_buf;
  disp_drv.full_refresh = 0;
  lv_disp_drv_register(&disp_drv);

  build_nav_ui();
  touchInit();          /* I2C 触摸，约 80ms；没接就自动跳过 */
  wifiSetup();          /* 先发起连热点，让连接在开屏的 0.8s 里后台进行 */
  splash_play();
  build_dash_ui();
  lv_scr_load(scr_nav);
  update_nav();
  lv_timer_handler();

  update_nav();
  update_dash();
  lv_timer_handler();

  server.on("/", handleRoot);
  server.on("/hud", handleHud);
  server.on("/mode", handleMode);
  server.on("/wifi", HTTP_GET, handleWifiGet);
  server.on("/wifi", HTTP_POST, handleWifiPost);
  server.on("/set", handleSet);
  server.begin();
  Serial.println("[HTTP] :80 ready");

  g_lastTick = millis();
}

void loop()
{
  server.handleClient();
  lv_timer_handler();

  /* STA 后台重连成功（开机时热点没起来的情况）→ 刷 IP、校时 */
  static bool staWasOk = false;
  bool staNow = (WiFi.status() == WL_CONNECTED);
  if (staNow && !staWasOk) { onStaConnected(); update_dash(); update_nav(); staWasOk = true; }
  else if (!staNow) staWasOk = false;

  /* 触摸：单击切页 / 长按调亮度 */
  touchPoll();
  if (g_autoHold && millis() - g_autoHoldMs > 120000UL) { g_autoHold = false; g_auto = true; }

  /* 开机 8 秒后再开自己的 AP，避开开机关键路径 */
  if (g_apPending && millis() > 8000) apStart();

  /* 热点晚开/重启后，每 15 秒补发一次连接（非阻塞，不卡界面） */  static unsigned long lastTry = 0;
  if (!staNow && g_ssid.length() > 0 && millis() - lastTry > 15000) {
    lastTry = millis();
    WiFi.begin(g_ssid.c_str(), g_pass.c_str());
    Serial.println("[WiFi] 未连上，15 秒后继续重试");
  }

  /* 每 3 秒广播一次自己的 STA IP，手机端收到就知道板子在哪（热点模式 IP 会变） */
  static unsigned long lastBeacon = 0;
  if (staNow && millis() - lastBeacon > 3000) {
    lastBeacon = millis();
    g_udp.beginPacket(IPAddress(255, 255, 255, 255), 8266);
    g_udp.print("HUD ");
    g_udp.print(WiFi.localIP());
    g_udp.endPacket();
  }

  /* 自动切页：1 分钟内有导航数据 → 导航页，否则回码表 */
  if (g_auto) {
    int want = (millis() - g_lastHudMs < 60000UL) ? 0 : 1;
    if (want != g_mode) { g_mode = want; g_modeDirty = true; }
  }

  /* 模式切换 */
  if (g_modeDirty) {
    g_modeDirty = false;
    if (g_mode == 1) { lv_scr_load(scr_dash); update_dash(); }
    else             { lv_scr_load(scr_nav);  update_nav();  }
  }

  /* 里程/统计积分（0.5 秒一次） */
  static unsigned long lastTickMs = 0;
  if (millis() - lastTickMs > 500) {
    float dt = (millis() - lastTickMs) / 1000.0f;
    lastTickMs = millis();
    if (dt > 0 && dt < 3 && g_speed > 0.5f) {
      g_odo_km += g_speed * dt / 3600.0f;
      g_runT   += dt;
      g_vsum   += (double)g_speed * dt;
      if (g_speed > g_vmax) g_vmax = g_speed;
    }
  }

  /* 导航页刷新；倒计时或超速闪烁进行中每 150ms 重绘一次，秒数/闪才走得动 */
  static unsigned long lastDraw = 0;
  static bool lastStale = false;
  bool nowStale = (millis() - g_lastHudMs > 30000UL);
  if (nowStale != lastStale) { lastStale = nowStale; g_dirty = true; }   /* 变暗/变亮时强制重绘一次 */
  bool tlLive = (g_tl > 0 && g_tc != 0);
  bool overLive = (g_limit > 0 && g_speed > (float)g_limit);
  if (g_mode == 0 && (g_dirty || tlLive || overLive) && millis() - lastDraw > 150) {
    g_dirty = false;
    lastDraw = millis();
    update_nav();
  }

  /* 背光：每 10 秒按时间校一次 */
  static unsigned long lastBlMs = 0;
  if (millis() - lastBlMs > 10000) {
    lastBlMs = millis();
    refresh_backlight();
  }

  /* 码表页刷新（0.5 秒，超速闪烁需要） */
  static unsigned long lastDashDraw = 0;
  if (g_mode == 1 && millis() - lastDashDraw > 500) {
    lastDashDraw = millis();
    update_dash();
  }


  delay(5);
}












