/*
  ============================================================
  ESP32-S3 导航副屏  v2 —— ST77916 360×360 圆屏 + LVGL 8.3.10
  ============================================================
  硬件：拼多多 ESP32-S3-N16R8 核心板 + 微雪 1.85 寸圆屏模块（ST77916 + CST816S）
  显示接口：4 线 SPI（模块 15PIN 只有 SCL/SDA/RS/CS，不是 QSPI 四数据线）
  触摸：本版不用（CST816S 走 I2C，TP-SDA/TP-SCL/TP-INT/TP-RST）

  网络：ESP32 开热点  HUD / 12345678，手机连上后发
        GET http://192.168.4.1/hud?t=2&d=300&l=60&r=中岳路&s=42

    t  转向   0 直行  1 左转  2 右转  3 掉头  4 左前  5 右前
    d  剩余距离（米），-1 未知
    l  限速（km/h），0 不显示
    r  路名（UTF-8，中文可直接发，需 URL 编码）
    s  车速（km/h），0 不显示

  ★ 引脚表（务必对着模块 15PIN 丝印核一遍再接）
     模块 15PIN         ESP32-S3
     ──────────────────────────────
     RS  (Data/Command)   GPIO8
     CS  (Chip select)    GPIO10
     SCL (Clock)          GPIO12
     SDA (Data)           GPIO11
     RST (Reset)          GPIO9
     LEDK (背光负极)       GND
     LEDA (背光阴极+)     GPIO7 或 3.3V（见下方 BACKLIGHT_PIN 说明）
     GND                  GND
     VDD2.8V              模块内部 LDO 输出，一般不用外接
     TP-*                 本版不接

  依赖库：GFX_Library_for_Arduino 1.7.0、lvgl 8.3.10
  lv_conf.h 必须放在 D:\Backup\Documents\Arduino\libraries\lv_conf.h

  ★★ Arduino IDE 里必选的设置（不一致会装不下或起不来）
     开发板            ESP32S3 Dev Module
     Flash Size        16MB (128Mb)
     Partition Scheme  16M Flash (3MB APP/9.9MB FATFS)
     PSRAM             OPI PSRAM
     USB CDC On Boot   Enabled   （串口日志从这里看）
     上传速度          921600
     已实测：Flash 占用 1.43MB / 3MB，RAM 142KB / 320KB
  ============================================================
*/

#include <WiFi.h>
#include <WebServer.h>
#include <Arduino_GFX_Library.h>
#include <lvgl.h>

/* ---------------- 引脚（待实物核对） ---------------- */
#define PIN_SCK   12
#define PIN_MOSI  11
#define PIN_CS    10
#define PIN_DC     8
#define PIN_RST    9

/* 背光：模块 LEDA 若已接 3.3V，这里设为 -1 关闭 GPIO 控制；
   若 LEDA 接到 ESP32 某脚，则填该脚号走 PWM 调光 */
#define PIN_BL     7

#define SCREEN_W 360
#define SCREEN_H 360

/* ---------------- 显示总线 ---------------- */
#if PIN_BL >= 0
Arduino_DataBus *bus = new Arduino_ESP32SPI(PIN_DC, PIN_CS, PIN_SCK, PIN_MOSI, GFX_NOT_DEFINED, FSPI);
#else
Arduino_DataBus *bus = new Arduino_ESP32SPI(PIN_DC, PIN_CS, PIN_SCK, PIN_MOSI, GFX_NOT_DEFINED, FSPI);
#endif

Arduino_GFX *gfx = new Arduino_ST77916(bus, PIN_RST, 0 /* rotation */, true /* IPS */, SCREEN_W, SCREEN_H);

/* ---------------- LVGL 缓冲 ---------------- */
static lv_disp_draw_buf_t draw_buf;
static lv_color_t buf1[SCREEN_W * 40];        // 360×40×2B ≈ 28.8KB

static void disp_flush(lv_disp_drv_t *drv, const lv_area_t *area, lv_color_t *color_p)
{
  uint32_t w = (area->x2 - area->x1 + 1);
  uint32_t h = (area->y2 - area->y1 + 1);
  gfx->draw16bitRGBBitmap(area->x1, area->y1, (uint16_t *)color_p, w, h);
  lv_disp_flush_ready(drv);
}

/* ---------------- 数据 ---------------- */
volatile int  g_turn  = 0;
volatile int  g_dist  = -1;
volatile int  g_limit = 0;
volatile float g_speed = 0;
String        g_road  = "";
volatile bool g_dirty = true;
volatile unsigned long g_lastRx = 0;

WebServer server(80);

/* ---------------- UI 对象 ---------------- */
lv_obj_t *lab_road;
lv_obj_t *lab_num;
lv_obj_t *lab_unit;
lv_obj_t *lab_limit;    // 限速
lv_obj_t *lab_speed;    // 车速
lv_obj_t *cont_arrow;
static lv_obj_t *lines[6];
static lv_point_t pts[6][2];

/* ------------- 箭头线段表（120×120 坐标框内） ------------- *
 * 直行 3 段、左转/右转 4 段、掉头 5 段
 */
static void build_arrow(int kind)
{
  int n = 0;
  int mirror = 0;   // 右转镜像用

  switch (kind) {
    case 0: // 直行
      pts[0][0] = {60, 105}; pts[0][1] = {60, 15};
      pts[1][0] = {60, 15};  pts[1][1] = {41, 42};
      pts[2][0] = {60, 15};  pts[2][1] = {79, 42};
      n = 3; break;

    case 1: // 左转
      pts[0][0] = {60, 105}; pts[0][1] = {60, 55};
      pts[1][0] = {60, 55};  pts[1][1] = {22, 55};
      pts[2][0] = {22, 55};  pts[2][1] = {44, 33};
      pts[3][0] = {22, 55};  pts[3][1] = {44, 77};
      n = 4; break;

    case 2: // 右转（镜像）
      pts[0][0] = {60, 105}; pts[0][1] = {60, 55};
      pts[1][0] = {60, 55};  pts[1][1] = {98, 55};
      pts[2][0] = {98, 55};  pts[2][1] = {76, 33};
      pts[3][0] = {98, 55};  pts[3][1] = {76, 77};
      n = 4; break;

    case 3: // 掉头
      pts[0][0] = {85, 105}; pts[0][1] = {85, 40};
      pts[1][0] = {85, 40};  pts[1][1] = {35, 40};
      pts[2][0] = {35, 40};  pts[2][1] = {35, 90};
      pts[3][0] = {35, 90};  pts[3][1] = {20, 72};
      pts[4][0] = {35, 90};  pts[4][1] = {50, 72};
      n = 5; break;

    default: // 未知：画一个问号状斜线
      pts[0][0] = {60, 105}; pts[0][1] = {60, 40};
      pts[1][0] = {60, 40};  pts[1][1] = {80, 25};
      n = 2; break;
  }
  (void)mirror;

  for (int i = 0; i < 6; i++) {
    if (i < n) {
      lv_line_set_points(lines[i], pts[i], 2);
      lv_obj_clear_flag(lines[i], LV_OBJ_FLAG_HIDDEN);
    } else {
      lv_obj_add_flag(lines[i], LV_OBJ_FLAG_HIDDEN);
    }
  }
}

/* ------------- 刷新界面 ------------- */
static void update_ui()
{
  /* 路名 */
  if (g_road.length() > 0)
    lv_label_set_text(lab_road, g_road.c_str());
  else
    lv_label_set_text(lab_road, "");

  /* 距离 */
  if (g_dist < 0) {
    lv_label_set_text(lab_num, "--");
    lv_label_set_text(lab_unit, "");
  } else if (g_dist >= 1000) {
    char b[16];
    snprintf(b, sizeof(b), "%.1f", g_dist / 1000.0f);
    lv_label_set_text(lab_num, b);
    lv_label_set_text(lab_unit, "公里");
  } else {
    char b[16];
    snprintf(b, sizeof(b), "%d", g_dist);
    lv_label_set_text(lab_num, b);
    lv_label_set_text(lab_unit, "米");
  }
  /* 数字和单位并排：单位跟着数字右边缘走 */
  lv_obj_align_to(lab_unit, lab_num, LV_ALIGN_OUT_RIGHT_BOTTOM, 4, 0);

  /* 限速 */
  if (g_limit > 0) {
    char b[8];
    snprintf(b, sizeof(b), "%d", g_limit);
    lv_label_set_text(lab_limit, b);
    lv_obj_clear_flag(lab_limit, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(lab_limit, LV_OBJ_FLAG_HIDDEN);
  }

  /* 车速 */
  if (g_speed > 0.5f) {
    char b[12];
    snprintf(b, sizeof(b), "%.0f", g_speed);
    lv_label_set_text(lab_speed, b);
    lv_obj_clear_flag(lab_speed, LV_OBJ_FLAG_HIDDEN);
  } else {
    lv_obj_add_flag(lab_speed, LV_OBJ_FLAG_HIDDEN);
  }

  build_arrow(g_turn);
}

/* ------------- 建界面 ------------- */
static void build_ui()
{
  lv_obj_t *scr = lv_scr_act();
  lv_obj_set_style_bg_color(scr, lv_color_black(), 0);
  lv_obj_set_style_bg_opa(scr, LV_OPA_COVER, 0);

  /* 路名（顶部，中文 16px） */
  lab_road = lv_label_create(scr);
  lv_obj_set_style_text_font(lab_road, &lv_font_simsun_16_cjk, 0);
  lv_obj_set_style_text_color(lab_road, lv_color_hex(0xFFFFFF), 0);
  lv_obj_set_style_text_align(lab_road, LV_TEXT_ALIGN_CENTER, 0);
  lv_obj_set_width(lab_road, 260);
  lv_label_set_long_mode(lab_road, LV_LABEL_LONG_WRAP);
  lv_obj_align(lab_road, LV_ALIGN_TOP_MID, 0, 34);
  lv_label_set_text(lab_road, "");

  /* 箭头容器 120×120 */
  cont_arrow = lv_obj_create(scr);
  lv_obj_remove_style_all(cont_arrow);
  lv_obj_set_size(cont_arrow, 120, 120);
  lv_obj_align(cont_arrow, LV_ALIGN_TOP_MID, 0, 62);
  lv_obj_clear_flag(cont_arrow, LV_OBJ_FLAG_SCROLLABLE);

  for (int i = 0; i < 6; i++) {
    lines[i] = lv_line_create(cont_arrow);
    lv_obj_set_style_line_width(lines[i], 10, 0);
    lv_obj_set_style_line_color(lines[i], lv_color_white(), 0);
    lv_obj_set_style_line_rounded(lines[i], true, 0);
    lv_obj_add_flag(lines[i], LV_OBJ_FLAG_HIDDEN);
  }

  /* 距离数字（40px） */
  lab_num = lv_label_create(scr);
  lv_obj_set_style_text_font(lab_num, &lv_font_montserrat_40, 0);
  lv_obj_set_style_text_color(lab_num, lv_color_hex(0x4FC3F7), 0);
  lv_obj_align(lab_num, LV_ALIGN_TOP_MID, 0, 196);
  lv_label_set_text(lab_num, "--");

  /* 单位 */
  lab_unit = lv_label_create(scr);
  lv_obj_set_style_text_font(lab_unit, &lv_font_simsun_16_cjk, 0);
  lv_obj_set_style_text_color(lab_unit, lv_color_hex(0x81D4FA), 0);
  lv_obj_align_to(lab_unit, lab_num, LV_ALIGN_OUT_RIGHT_BOTTOM, 4, 0);

  /* 限速（左下，红色小圈感） */
  lab_limit = lv_label_create(scr);
  lv_obj_set_style_text_font(lab_limit, &lv_font_montserrat_20, 0);
  lv_obj_set_style_text_color(lab_limit, lv_color_hex(0xFF5252), 0);
  lv_obj_set_style_border_width(lab_limit, 2, 0);
  lv_obj_set_style_border_color(lab_limit, lv_color_hex(0xFF5252), 0);
  lv_obj_set_style_border_opa(lab_limit, LV_OPA_COVER, 0);
  lv_obj_set_style_radius(lab_limit, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_pad_all(lab_limit, 6, 0);
  lv_obj_align(lab_limit, LV_ALIGN_BOTTOM_LEFT, 40, -42);
  lv_label_set_text(lab_limit, "0");
  lv_obj_add_flag(lab_limit, LV_OBJ_FLAG_HIDDEN);

  /* 车速（右下） */
  lab_speed = lv_label_create(scr);
  lv_obj_set_style_text_font(lab_speed, &lv_font_montserrat_20, 0);
  lv_obj_set_style_text_color(lab_speed, lv_color_hex(0xB0BEC5), 0);
  lv_obj_align(lab_speed, LV_ALIGN_BOTTOM_RIGHT, -40, -42);
  lv_label_set_text(lab_speed, "0");
  lv_obj_add_flag(lab_speed, LV_OBJ_FLAG_HIDDEN);
}

/* ------------- HTTP ------------- */
static void handleHud()
{
  g_turn  = server.arg("t").toInt();
  g_dist  = server.arg("d").toInt();
  g_limit = server.arg("l").toInt();
  g_road  = server.arg("r");          // WebServer 已做 URL 解码
  g_speed = server.arg("s").toFloat();
  g_lastRx = millis();
  g_dirty = true;
  server.send(200, "text/plain; charset=utf-8", "ok");
}

static void handleRoot()
{
  server.send(200, "text/plain; charset=utf-8",
              "ESP32-S3 HUD 运行中\nGET /hud?t=&d=&l=&r=&s=");
}

/* ------------- setup / loop ------------- */
void setup()
{
  Serial.begin(115200);
  delay(300);
  Serial.println("\n[Booting] ESP32-S3 HUD v2");

#if PIN_BL >= 0
  pinMode(PIN_BL, OUTPUT);
  digitalWrite(PIN_BL, HIGH);
#endif

  /* 显示初始化 */
  if (!gfx->begin(40 * 1000 * 1000)) {   // 40MHz SPI
    Serial.println("[TFT] begin() failed");
  }
  gfx->fillScreen(0x0000);   // 黑

  /* LVGL */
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

  build_ui();
  update_ui();
  lv_timer_handler();

  /* WiFi 热点 */
  WiFi.mode(WIFI_AP);
  WiFi.softAP("HUD", "12345678");
  Serial.print("[WiFi] AP IP = ");
  Serial.println(WiFi.softAPIP());

  server.on("/", handleRoot);
  server.on("/hud", handleHud);
  server.begin();
  Serial.println("[HTTP] server started on :80");
}

void loop()
{
  server.handleClient();
  lv_timer_handler();

  /* 数据变化才重绘，且限频 100ms */
  static unsigned long lastDraw = 0;
  if (g_dirty && millis() - lastDraw > 100) {
    g_dirty = false;
    lastDraw = millis();
    update_ui();
  }

  delay(5);
}
