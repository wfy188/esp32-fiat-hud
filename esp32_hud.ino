/*
  ============================================================
  ESP32 导航箭头副屏 (HUD)  v1
  ============================================================
  硬件：ESP32-S3（或普通 ESP32）+ GC9A01 1.28 寸圆屏，SPI 240x240
  手机：连 ESP32 开出的热点  HUD / 12345678
  接口：GET http://192.168.4.1/hud?t=2&d=300&l=60&r=JianSheAve

    t  转向   0 直行  1 左转  2 右转  3 掉头  4 左前  5 右前
    d  剩余距离（米），-1 表示未知
    l  限速（km/h），0 表示不显示
    r  路名（本版只走 ASCII，中文见文件末尾说明）

  依赖库：TFT_eSPI、WebServer（Arduino-ESP32 自带）
  安装后必须在 TFT_eSPI 的 User_Setup.h 里打开 GC9A01 驱动：

      #define GC9A01_DRIVER
      #define TFT_WIDTH  240
      #define TFT_HEIGHT 240
      // ESP32-S3 接法
      #define TFT_MOSI 11
      #define TFT_SCLK 12
      #define TFT_CS   10
      #define TFT_DC    8
      #define TFT_RST   9
      #define TFT_BL    7
      #define LOAD_GLCD
      #define LOAD_FONT2
      #define LOAD_FONT4

  普通 ESP32（WROOM）可改成：MOSI 23 / SCLK 18 / CS 5 / DC 27 / RST 26 / BL 25
  ============================================================
*/

#include <WiFi.h>
#include <WebServer.h>
#include <TFT_eSPI.h>

TFT_eSPI    tft;
TFT_eSprite spr(&tft);
WebServer   server(80);

const char* AP_SSID = "HUD";
const char* AP_PASS = "12345678";

int    g_turn  = 0;
int    g_dist  = -1;
int    g_limit = 0;
String g_road  = "";
bool   g_dirty = true;

unsigned long g_lastRx   = 0;
unsigned long g_lastDraw = 0;

// ---------------- 基础绘制 ----------------

// 画粗线（用多条偏移线模拟，避免依赖抗锯齿库）
void thickLine(int x1, int y1, int x2, int y2, int w, uint16_t c) {
  int h = w / 2;
  for (int i = -h; i <= h; i++) {
    spr.drawLine(x1 + i, y1, x2 + i, y2, c);
    spr.drawLine(x1, y1 + i, x2, y2 + i, c);
  }
}

// 转向箭头，S 为整体尺寸
void drawArrow(int cx, int cy, int S, int turn) {
  uint16_t c = TFT_GREEN;
  int w  = S / 9;    // 杆宽
  int hs = S / 3;    // 箭头三角边长

  switch (turn) {

    case 0: // 直行
      thickLine(cx, cy + S / 2, cx, cy - S / 3, w, c);
      spr.fillTriangle(cx, cy - S / 2, cx - hs / 2, cy - S / 3, cx + hs / 2, cy - S / 3, c);
      break;

    case 1: // 左转
      thickLine(cx, cy + S / 2, cx, cy, w, c);
      thickLine(cx, cy, cx - S / 2, cy, w, c);
      spr.fillTriangle(cx - S / 2 - hs / 2, cy, cx - S / 2, cy - hs / 2, cx - S / 2, cy + hs / 2, c);
      break;

    case 2: // 右转
      thickLine(cx, cy + S / 2, cx, cy, w, c);
      thickLine(cx, cy, cx + S / 2, cy, w, c);
      spr.fillTriangle(cx + S / 2 + hs / 2, cy, cx + S / 2, cy - hs / 2, cx + S / 2, cy + hs / 2, c);
      break;

    case 3: // 掉头
      thickLine(cx + S / 4, cy + S / 2, cx + S / 4, cy - S / 6, w, c);
      thickLine(cx + S / 4, cy - S / 6, cx - S / 6, cy - S / 6, w, c);
      thickLine(cx - S / 6, cy - S / 6, cx - S / 6, cy + S / 5, w, c);
      spr.fillTriangle(cx - S / 6, cy + S / 5 + hs / 2, cx - S / 6 - hs / 2, cy + S / 5, cx - S / 6 + hs / 2, cy + S / 5, c);
      break;

    case 4: // 左前（斜向左上）
      thickLine(cx + S / 5, cy + S / 2, cx - S / 5, cy - S / 4, w, c);
      spr.fillTriangle(cx - S / 5 - hs / 2, cy - S / 4 - hs / 2, cx - S / 5 - hs / 2, cy - S / 4 + hs / 3, cx - S / 5 + hs / 2, cy - S / 4 - hs / 2, c);
      break;

    case 5: // 右前（斜向右上）
      thickLine(cx - S / 5, cy + S / 2, cx + S / 5, cy - S / 4, w, c);
      spr.fillTriangle(cx + S / 5 + hs / 2, cy - S / 4 - hs / 2, cx + S / 5 + hs / 2, cy - S / 4 + hs / 3, cx + S / 5 - hs / 2, cy - S / 4 - hs / 2, c);
      break;

    default: // 兜底按直行画
      thickLine(cx, cy + S / 2, cx, cy - S / 3, w, c);
      spr.fillTriangle(cx, cy - S / 2, cx - hs / 2, cy - S / 3, cx + hs / 2, cy - S / 3, c);
      break;
  }
}

// 限速圆牌：白底 + 红圈 + 黑字
void drawSpeedLimit(int x, int y, int limit) {
  int r = 25;
  spr.fillCircle(x, y, r, TFT_WHITE);
  spr.drawCircle(x, y, r,     TFT_RED);
  spr.drawCircle(x, y, r - 1, TFT_RED);
  spr.drawCircle(x, y, r - 2, TFT_RED);
  spr.setTextDatum(MC_DATUM);
  spr.setTextColor(TFT_BLACK, TFT_WHITE);
  spr.setTextFont(4);
  spr.drawString(String(limit), x, y);
  spr.setTextColor(TFT_WHITE, TFT_BLACK);
}

// ---------------- 整屏刷新 ----------------
void redraw() {
  spr.fillSprite(TFT_BLACK);
  spr.setTextDatum(MC_DATUM);

  if (g_limit > 0) drawSpeedLimit(196, 46, g_limit);

  drawArrow(120, 88, 100, g_turn);

  // 距离
  if (g_dist < 0) {
    spr.setTextFont(2);
    spr.setTextColor(TFT_DARKGREY);
    spr.drawString("WAIT", 120, 168);
  } else if (g_dist >= 1000) {
    float km = g_dist / 1000.0;
    spr.setTextFont(6);
    spr.setTextColor(TFT_WHITE);
    spr.drawString(String(km, 1), 104, 166);
    spr.setTextFont(2);
    spr.drawString("km", 172, 176);
  } else {
    spr.setTextFont(6);
    spr.setTextColor(TFT_WHITE);
    spr.drawString(String(g_dist), 108, 166);
    spr.setTextFont(2);
    spr.drawString("m", 168, 176);
  }

  // 路名（ASCII，最多 11 字符）
  String rd = g_road;
  if (rd.length() > 11) rd = rd.substring(0, 11);
  spr.setTextFont(2);
  spr.setTextColor(TFT_LIGHTGREY);
  spr.drawString(rd, 120, 208);

  // 心跳提示
  if (millis() - g_lastRx > 8000 && g_lastRx != 0) {
    spr.setTextFont(2);
    spr.setTextColor(TFT_DARKGREY);
    spr.drawString("NO LINK", 120, 232);
  }

  spr.pushSprite(0, 0);
}

// ---------------- HTTP ----------------
void handleHud() {
  if (server.hasArg("t")) g_turn  = server.arg("t").toInt();
  if (server.hasArg("d")) g_dist  = server.arg("d").toInt();
  if (server.hasArg("l")) g_limit = server.arg("l").toInt();
  if (server.hasArg("r")) g_road  = server.arg("r");

  g_lastRx = millis();
  g_dirty  = true;
  server.send(200, "text/plain", "ok");
}

void setup() {
  Serial.begin(115200);

  tft.init();
  tft.setRotation(0);
  tft.fillScreen(TFT_BLACK);

  spr.setColorDepth(16);
  spr.createSprite(240, 240);

  // 开热点：手机连这个就能发数据，IP 固定 192.168.4.1
  WiFi.mode(WIFI_AP);
  WiFi.softAP(AP_SSID, AP_PASS);
  Serial.print("AP IP: ");
  Serial.println(WiFi.softAPIP());

  server.on("/", []() {
    server.send(200, "text/plain",
      "HUD ready\n/hud?t=2&d=300&l=60&r=Road");
  });
  server.on("/hud", handleHud);
  server.begin();

  redraw();
}

void loop() {
  server.handleClient();

  // 限流：最快 20fps，避免频繁整屏推图
  if (g_dirty && millis() - g_lastDraw > 50) {
    g_dirty   = false;
    g_lastDraw = millis();
    redraw();
  }

  // 8 秒没有任何数据时刷新一次，把 NO LINK 显示出来
  static unsigned long lastCheck = 0;
  if (millis() - lastCheck > 3000) {
    lastCheck = millis();
    if (g_lastRx != 0) redraw();
  }
}

/*
  ---------------- 关于中文路名 ----------------
  这一版用 TFT_eSPI 内置字体，只支持 ASCII。
  要显示中文，两条路：

  1) LVGL + 自定义字体（推荐，效果好、抗锯齿）
     - 用 lv_font_conv 从思源黑体生成，只保留常用汉字
       lv_font_conv --font SourceHanSans.ttf --size 20 --bpp 4 \
         --range 0x4E00-0x9FA5 --format bin -o font_20.bin
     - LVGL 里 lv_font_load 加载，体积约 150-400KB
     - 240x240 圆形 + 中文字体，整体 RAM 占用在 200KB 左右，S3 上没问题

  2) HZK16 点阵字库 + SD 卡
     - 把 HZK16（16x16 点阵，GB2312）放 SD 卡，按区位码查字逐点画
     - 不需要生成字体，但字丑、要额外的 GB2312 编码转换
*/
