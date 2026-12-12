// HUD 手机端 —— 全自动 + 空闲降频版
// 空闲：每 3 秒只读一次界面文字，判断是否在导航（不截图、不申请权限）
// 导航中：400ms 一轮读距离/路名，箭头每 3 轮截一次图
auto.waitFor();

var SCALE = device.width / 1080.0;
var OUT_FILE = "/sdcard/hud_out.txt";
files.write(OUT_FILE, "启动(降频版) " + new java.util.Date() + "\n");
function writeOut(s) { try { files.append(OUT_FILE, s + "\n"); } catch (e) { } }

var HOSTS = ["10.114.172.139", "192.168.4.1"];   /* 会被板子的 UDP 广播自动更新到第一位 */

/* ---------- 监听板子广播的 "HUD <ip>"，热点模式下 IP 变了也能自己找到 ---------- */
threads.start(function () {
    while (true) {
        try {
            var ds = new java.net.DatagramSocket(8266);
            ds.setSoTimeout(0);
            var buf = java.lang.reflect.Array.newInstance(java.lang.Byte.TYPE, 128);
            var pkt = new java.net.DatagramPacket(buf, 128);
            while (true) {
                ds.receive(pkt);
                var s = new java.lang.String(pkt.getData(), 0, pkt.getLength(), "UTF-8").trim();
                var m = s.match(/^HUD\s+(\d+\.\d+\.\d+\.\d+)$/);
                if (m && m[1] && HOSTS[0] !== m[1]) {
                    var ip = m[1];
                    var rest = HOSTS.filter(function (h) { return h !== ip; });
                    HOSTS = [ip].concat(rest);
                    lastSent = "";
                    writeOut("BOARD_IP " + ip);
                }
            }
        } catch (e) {
            writeOut("UDP_ERR " + e);
            sleep(5000);
        }
    }
});
var T_MAP = { straight: 0, left: 1, right: 2 };
var lastSent = "";
/* ---------- 自动授权：点掉系统"录制或投放"弹窗 ---------- */
function autoGrant() {
    var t0 = Date.now();
    while (Date.now() - t0 < 12000) {
        try {
            var b = text("开始").className("android.widget.Button").findOnce();
            if (b == null) b = text("开始").findOnce();
            if (b != null) {
                var bb = b.bounds();
                if (bb.top > device.height * 0.5) { b.click(); writeOut("GRANT 点击开始"); sleep(600); return true; }
            }
        } catch (e) { }
        sleep(400);
    }
    writeOut("GRANT 超时");
    return false;
}

/* 截图权限必须在主线程申请（在工作线程里申请会让 captureScreen 卡死），
   所以：数据线程只置 needCap 标记，主线程看到标记再去申请。 */
var capOk = false, capTried = false, capReady = false, needCap = false;

/* ---------- 箭头 ---------- */
var AR = {
    left: Math.round(60 * SCALE), top: Math.round(175 * SCALE),
    width: Math.round(140 * SCALE), height: Math.round(135 * SCALE)
};
function isWhite(c) { return colors.red(c) > 200 && colors.green(c) > 200 && colors.blue(c) > 200; }
function classifyArrow(img) {
    var minx = 9999, maxx = -1, miny = 9999, maxy = -1, cnt = 0, step = 3;
    for (var y = 0; y < AR.height; y += step) {
        for (var x = 0; x < AR.width; x += step) {
            if (isWhite(images.pixel(img, AR.left + x, AR.top + y))) {
                cnt++;
                if (x < minx) minx = x; if (x > maxx) maxx = x;
                if (y < miny) miny = y; if (y > maxy) maxy = y;
            }
        }
    }
    if (cnt < 30) return { kind: "none", px: cnt };
    if (cnt > 1500) return { kind: "offnav", px: cnt };
    var bw = maxx - minx + 1, bh = maxy - miny + 1, ratio = bw / bh;
    var topLimit = miny + Math.round(bh * 0.25);
    var sumX = 0, nTop = 0;
    for (var y2 = miny; y2 <= topLimit; y2 += 1) {
        for (var x2 = minx; x2 <= maxx; x2 += 1) {
            if (isWhite(images.pixel(img, AR.left + x2, AR.top + y2))) { sumX += x2; nTop++; }
        }
    }
    var topcx = nTop > 0 ? (sumX / nTop - minx) / bw : 0.5;
    var kind;
    if (ratio < 0.7) kind = "straight";
    else if (topcx > 0.5) kind = "right";
    else kind = "left";
    return { kind: kind, ratio: ratio, px: cnt };
}

/* ---------- 距离 / 路名（无障碍文本） ---------- */
var BLACK = ["全域护航", "手机定位异常", "隧道定位中", "退出", "全屏", "中速", "暂停", "全览", "全程",
             "松手切换为分屏", "我的位置", "模拟导航", "开始导航", "更多", "路线", "车头朝上"];
function readTexts() {
    var res = { dist: null, road: null, nav: false };
    var nodes = className("android.widget.TextView").find();
    var TOPLIM = Math.round(420 * SCALE);
    var list = [], unitKm = null, unitM = null;
    for (var i = 0; i < nodes.size(); i++) {
        var n = nodes.get(i), t = n.text();
        if (!t) continue;
        if (t === "退出" || t === "全览") res.nav = true;
        var b = n.bounds();
        list.push({ t: t, b: b });
        if (b.top > TOPLIM) continue;
        if ((t === "公里" || t.toLowerCase() === "km") && unitKm == null) unitKm = b;
        if ((t === "米" || t.toLowerCase() === "m") && unitM == null) unitM = b;
    }
    var unit = unitKm || unitM, mul = unitKm ? 1000 : 1;
    if (unit) {
        var best = null, bestGap = 9999;
        for (var k = 0; k < list.length; k++) {
            var it = list[k];
            if (!/^\d+(\.\d+)?$/.test(it.t)) continue;
            if (Math.abs(it.b.top - unit.top) > 75 * SCALE) continue;
            var gap = unit.left - it.b.right;
            if (gap >= -8 && gap < bestGap) { bestGap = gap; best = it; }
        }
        if (best) res.dist = Math.round(parseFloat(best.t) * mul);
        for (var k2 = 0; k2 < list.length; k2++) {
            var it2 = list[k2];
            if (it2.b.left > unit.left && Math.abs(it2.b.top - unit.top) < 75 * SCALE &&
                BLACK.indexOf(it2.t) < 0 && !/^\d+(\.\d+)?$/.test(it2.t) &&
                !/定位|护航|导航|切换|分屏|提示/.test(it2.t) && it2.t.length <= 14) {
                if (res.road == null) res.road = it2.t;
            }
        }
    }
    return res;
}

/* ---------- 歌名 ---------- */
var lastMusic = "";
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

/* ---------- 车速 ---------- */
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

/* ---------- 限速 ---------- */
function pickLimit(road) {
    var r = road || "";
    if (/高速|高架|快速/.test(r)) return 110;
    if (/国道|省道|县道|环线|G\d{2,4}|S\d{2,4}|X\d{2,4}/i.test(r)) return 80;
    return 60;
}

/* ---------- 发送 ---------- */
var lastSent = "";
function send(kind, dist, road, spd) {
    if (dist == null || !road) return;
    var now = new java.util.Date();
    var qs = "/hud?t=" + (T_MAP[kind] == null ? 0 : T_MAP[kind]) +
              "&d=" + dist + "&tl=0&tc=0&s=" + (spd || 0) + "&l=" + pickLimit(road) +
              "&mus=" + encodeURIComponent(lastMusic) +
              "&th=" + now.getHours() + "&tm=" + now.getMinutes() +
              "&r=" + encodeURIComponent(road);
    if (qs === lastSent) return;
    /* 两个地址自动切换：10.114.172.139=手机热点网段，192.168.4.1=板子自己开的 HUD 热点 */
    for (var h = 0; h < HOSTS.length; h++) {
        var url = "http://" + HOSTS[h] + qs;
        try {
            var r = http.get(url, { timeout: 2500 });
            if (r && r.statusCode === 200) {
                if (h > 0) { HOSTS.unshift(HOSTS.splice(h, 1)[0]); }   // 记住能用那个
                lastSent = qs;
                writeOut("SENT " + url + " code=200");
                return;
            }
        } catch (e) { }
    }
    writeOut("SEND_FAIL 两个地址都不通");
}

/* ---------- 主循环：空闲 3s / 导航 400ms ---------- */
var lastKind = "straight", tick = 0, idleLog = 0;
function mainLoop() {
    while (true) {
        var t0 = Date.now();
        var txt = readTexts();

        if (!txt.nav) {
            /* 空闲：只读文字，不截图、不申请权限、不发送 */
            if (Date.now() - idleLog > 60000) {
                idleLog = Date.now();
                writeOut(new java.util.Date().toLocaleString() + "  IDLE cyc=" + (Date.now() - t0) + "ms");
            }
            sleep(3000);
            continue;
        }

        if (!needCap) needCap = true;          // 通知主线程去申请截图权限
        if (capOk && capReady && (tick++ % 3 === 0)) {
            var img = captureScreen();
            if (img != null) {
                var a = classifyArrow(img);
                if (a.kind !== "none" && a.kind !== "offnav") lastKind = a.kind;
            }
        }
        var spd = readSpeed();
        if (tick % 15 === 0) {
            writeOut(new java.util.Date().toLocaleString() + "  NAV k=" + lastKind + " d=" + txt.dist +
                     " r=" + txt.road + " s=" + spd + " mus=" + lastMusic + " cyc=" + (Date.now() - t0) + "ms");
        }
        send(lastKind, txt.dist, txt.road, spd);
        var spent = Date.now() - t0;
        sleep(spent < 400 ? 400 - spent : 0);
    }
}

threads.start(function () { try { mainLoop(); } catch (e) { writeOut("LOOP_ERR " + e); } });

/* 主线程：申请截图权限（跑在主线程，工作线程才能正常截屏）+ 保持通知回调可用 */
while (true) {
    if (needCap && !capTried) {
        capTried = true;
        try {
            threads.start(function () { autoGrant(); });
            sleep(500);
            capOk = requestScreenCapture(false);
        } catch (e) { capOk = false; writeOut("CAP_ERR " + e); }
        capReady = true;
        writeOut("CAP=" + capOk);
    }
    sleep(300);
}


