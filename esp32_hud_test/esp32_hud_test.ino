/* =========================================================
   ST77916 360x360 点屏测试（QSPI 版）
   屏幕：Waveshare 1.85" 360x360 QSPI（无 DC 脚，IO0-IO3 四线）
   顺序：红→绿→蓝→白→黑底测试图（停住）
   ========================================================= */
#include <Arduino_GFX_Library.h>
#include "st77916_185_init.h"

/* ---- 接线（屏幕 15PIN） ---- */
#define PIN_CS     10
#define PIN_CLK    12
#define PIN_D0     11   /* LCD_IO0 */
#define PIN_D1     13   /* LCD_IO1 */
#define PIN_D2     14   /* LCD_IO2 */
#define PIN_D3     15   /* LCD_IO3 */
#define PIN_RST     9
#define PIN_BL      7

#define SCREEN_W 360
#define SCREEN_H 360

/* QSPI 总线：cs, sck, mosi(D0), miso(D1), quadwp(D2), quadhd(D3) */
Arduino_DataBus *bus = new Arduino_ESP32QSPI(PIN_CS, PIN_CLK, PIN_D0, PIN_D1, PIN_D2, PIN_D3);

Arduino_GFX *gfx = new Arduino_ST77916(bus, PIN_RST, 1, true, SCREEN_W, SCREEN_H,
                                       0, 0, 0, 0,
                                       st77916_185_init_operations,
                                       sizeof(st77916_185_init_operations));

static void testPattern()
{
  gfx->fillScreen(0x0000);

  gfx->fillRect(0,   0, 360, 50, 0xF800);   /* 红 */
  gfx->fillRect(0,  50, 360, 50, 0x07E0);   /* 绿 */
  gfx->fillRect(0, 100, 360, 50, 0x001F);   /* 蓝 */

  gfx->drawCircle(180, 180, 160, 0xFFFF);
  gfx->drawCircle(180, 180, 159, 0xFFFF);

  gfx->setTextColor(0xFFFF);
  gfx->setTextSize(3);
  gfx->setCursor(76, 226);
  gfx->print("360x360 OK");
  gfx->setTextSize(2);
  gfx->setCursor(118, 268);
  gfx->print("ST77916 QSPI");

  gfx->fillRect(0,   0, 10, 10, 0xFFFF);
  gfx->fillRect(350, 0, 10, 10, 0xFFFF);
  gfx->fillRect(0, 350, 10, 10, 0xFFFF);
  gfx->fillRect(350, 350, 10, 10, 0xFFFF);
}

void setup()
{
  Serial.begin(115200);
  delay(500);
  Serial.println("\n[TEST] boot QSPI");

  if (PIN_BL >= 0) {
    ledcAttach(PIN_BL, 5000, 8);
    ledcWrite(PIN_BL, 255);
  }

  if (!gfx->begin(4 * 1000 * 1000)) {   /* 杜邦线先跑 4MHz，稳定后再提速 */
    Serial.println("[TEST] gfx->begin() FAILED");
  }
  Serial.printf("[TEST] w=%d h=%d\n", gfx->width(), gfx->height());

  uint16_t seq[4] = { 0xF800, 0x07E0, 0x001F, 0xFFFF };
  const char *name[4] = { "RED", "GREEN", "BLUE", "WHITE" };
  for (int i = 0; i < 4; i++) {
    Serial.printf("[TEST] fill %s\n", name[i]);
    gfx->fillScreen(seq[i]);
    delay(800);
  }
  gfx->fillScreen(0x0000);
  delay(300);

  testPattern();
  Serial.println("[TEST] pattern done");
}

void loop()
{
  static uint32_t t = 0;
  if (millis() - t > 3000) {
    t = millis();
    Serial.printf("[TEST] alive %lus\n", millis() / 1000);
  }
  delay(50);
}
