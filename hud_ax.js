// HUD 手机端 —— 无障碍读屏版（不截图、不需要屏幕捕获授权）
// 数据来源：百度地图导航界面 AX 节点文字 + 通知（歌名）+ GPS（车速）
auto.waitFor();

var SCALE = device.width / 1080.0;
var OUT_FILE = "/sdcard/hud_out.txt";
files.write(OUT_FILE, "启动(AX版) " + new java.util.Date() + "\n");
function writeOut(s) { try { files.append(OUT_FILE, s + "\n"); } catch (e) { } }

var HUD_HOST = "10.114.172.139";
var T_MAP = { straight: 0, left: 1, right: 2 };

var lastDist = null, lastRoad = null;
var lastMusic = "";

/* ---------- 歌名：通知 ---------- */
events.observeNotification();
events.onNotification(function (n) {
    try {
        var pkg = n.getPackageName() || "";
        if (/music|kugou|netease|spotify|qiy|tme|kuwo/i.test(pkg)) {
            var t = n.getTitle(), tx = n.getText();
            if (t && String(t).length > 0) {
                lastMusic = tx ? (String(t) + " - " + String(tx)) : String(t);
                writeOut("MUSIC " + lastMusic);
            }
        }
    } catch (e) { }
});

/* ---------- 车速：GPS ---------- */
function readSpeed() {
    try {
        var lm = context.getSystemService(android.content.Context.LOCATION_SERVICE);
        var loc = lm.getLastKnownLocation("gps");
        if (loc == null) loc = lm.getLastKnownLocation("network");
        if (loc && loc.hasSpeed()) {
            var v = Math.round(loc.getSpeed() * 3.6);
            if (v >= 0 && v < 220) return v;
        }
    } catch (e) { }
    return 0;
}

/* ---------- 限速三档 ---------- */
var LIMIT_EXPRESS = 110, LIMIT_NATIONAL = 80, LIMIT_NORMAL = 60;
function pickLimit(road) {
    var r = road || "";
    if (/高速|高架|快速/.test(r)) return LIMIT_EXPRESS;
    if (/国道|省道|县道|环线|G\d{2,4}|S\d{2,4}|X\d{2,4}/i.test(r)) return LIMIT_NATIONAL;
    return LIMIT_NORMAL;
}

/* ---------- 读导航文字（AX） ---------- */
var BLACK = ["全域护航", "手机定位异常", "退出", "全屏", "中速", "暂停", "全览", "全程",
             "松手切换为分屏", "我的位置", "模拟导航", "开始导航", "更多", "路线"];

function readTexts() {
    var res = { dist: null, road: null, nav: false, all: [] };
    var nodes = className("android.widget.TextView").find();
    var TOPLIM = Math.round(420 * SCALE);
    var list = [];
    var unitKm = null, unitM = null;
    for (var i = 0; i < nodes.size(); i++) {
        var n = nodes.get(i);
        var t = n.text();
        if (!t) continue;
        res.all.push(t);
        if (t === "退出" || t === "全览") res.nav = true;
        var b = n.bounds();
        list.push({ t: t, b: b });
        if (b.top > TOPLIM) continue;
        if ((t === "公里" || t.toLowerCase() === "km") && unitKm == null) unitKm = b;
        if ((t === "米" || t.toLowerCase() === "m") && unitM == null) unitM = b;
    }
    var unit = unitKm || unitM;
    var mul = unitKm ? 1000 : 1;
    if (unit) {
        var best = null, bestGap = 9999;
        for (var k = 0; k < list.length; k++) {
            var it = list[k];
            if (!/^\d+(\.\d+)?$/.test(it.t)) continue;
            if (Math.abs(it.b.top - unit.top) > 70 * SCALE) continue;
            var gap = unit.left - it.b.right;
            if (gap >= -8 && gap < bestGap) { bestGap = gap; best = it; }
        }
        if (best) res.dist = Math.round(parseFloat(best.t) * mul);
        // 路名：单位文字右边、同一行
        for (var k2 = 0; k2 < list.length; k2++) {
            var it2 = list[k2];
            if (it2.b.left > unit.left && Math.abs(it2.b.top - unit.top) < 70 * SCALE &&
                BLACK.indexOf(it2.t) < 0 && !/^\d+(\.\d+)?$/.test(it2.t)) {
                if (res.road == null) res.road = it2.t;
            }
        }
    }
    if (res.road == null) {
        for (var k3 = 0; k3 < list.length; k3++) {
            var it3 = list[k3];
            if (it3.b.top > TOPLIM) continue;
            if (it3.t.length <= 12 && BLACK.indexOf(it3.t) < 0 && !/^\d/.test(it3.t)) { res.road = it3.t; break; }
        }
    }
    return res;
}

/* ---------- 发送 ---------- */
var lastSent = "";
function send(dist, road, spd) {
    if (dist == null || !road) return;
    var now = new java.util.Date();
    var url = "http://" + HUD_HOST + "/hud?t=0&d=" + dist +
              "&tl=0&tc=0&s=" + (spd || 0) + "&l=" + pickLimit(road) +
              "&mus=" + encodeURIComponent(lastMusic) +
              "&th=" + now.getHours() + "&tm=" + now.getMinutes() +
              "&r=" + encodeURIComponent(road);
    if (url === lastSent) return;
    try {
        var r = http.get(url, { timeout: 3000 });
        lastSent = url;
        writeOut("SENT " + url + " code=" + (r ? r.statusCode : "null"));
    } catch (e) { writeOut("SEND_ERR " + e); }
}

/* ---------- 主循环 ---------- */
function mainLoop() {
    while (true) {
        var t0 = Date.now();
        var txt = readTexts();
        if (txt.dist != null) lastDist = txt.dist;
        if (txt.road != null) lastRoad = txt.road;
        var spd = readSpeed();
        var line = new java.util.Date().toLocaleString() + "  nav=" + (txt.nav ? 1 : 0) +
                   " d=" + lastDist + " r=" + lastRoad + " s=" + spd +
                   " mus=" + lastMusic + " cyc=" + (Date.now() - t0) + "ms";
        writeOut(line);
        if (txt.nav) send(lastDist, lastRoad, spd);
        var spent = Date.now() - t0;
        sleep(spent < 400 ? 400 - spent : 0);
    }
}

threads.start(function () { try { mainLoop(); } catch (e) { writeOut("LOOP_ERR " + e); } });
while (true) sleep(1000);
