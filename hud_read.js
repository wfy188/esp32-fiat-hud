// 百度地图导航读取 + 箭头识别 验证版（先只在屏幕上显示结果，不发网络请求）
auto.waitFor();

var SCALE = device.width / 1080.0;
toast("屏幕宽度 " + device.width + " 缩放 " + SCALE.toFixed(2));

if (!requestScreenCapture(false)) {
    toast("截图权限申请失败");
    exit();
}

// 箭头裁剪区（按 1080 设计稿换算到实际分辨率）
var AR = {
    left: Math.round(60 * SCALE),
    top: Math.round(175 * SCALE),
    width: Math.round(140 * SCALE),
    height: Math.round(135 * SCALE)
};

function isWhite(c) {
    return colors.red(c) > 200 && colors.green(c) > 200 && colors.blue(c) > 200;
}

// 读百度地图顶部引导区的文字：距离 / 路名
function readTexts() {
    var out = { dist: null, road: null, raw: [] };
    var distRight = null, distTop = null, miLeft = null, miTop = null;
    var cands = [];
    var nodes = className("android.widget.TextView").find();
    for (var i = 0; i < nodes.length; i++) {
        var n = nodes[i];
        var t = n.text();
        if (!t) continue;
        var b = n.bounds();
        if (b.top > Math.round(400 * SCALE)) continue;   // 只要顶部引导条
        out.raw.push(t);
        if (/^\d+$/.test(t) && out.dist == null) {
            out.dist = parseInt(t, 10);
            distRight = b.right;
            distTop = b.top;
        } else if (t === "米" || t === "公里") {
            miLeft = b.left; miTop = b.top;
        } else {
            cands.push(t, b);
        }
    }
    // 路名：以"米"为锚，取它右边、同一行的那段
    for (var k = 0; k < cands.length; k += 2) {
        var ct = cands[k], cb = cands[k + 1];
        if (miLeft != null && cb.left > miLeft && Math.abs(cb.top - miTop) < 40 * SCALE && out.road == null) {
            out.road = ct;
        }
    }
    // 兜底：没有"米"锚点时，按黑名单过滤
    var BLACK = ["全域护航", "手机定位异常", "松手切换为分屏", "我的位置", "退出", "全屏", "中速", "暂停"];
    if (out.road == null) {
        for (var k2 = 0; k2 < cands.length; k2 += 2) {
            var ct2 = cands[k2];
            if (ct2.length <= 10 && BLACK.indexOf(ct2) < 0) { out.road = ct2; break; }
        }
    }
    return out;
}

// 分析箭头：返回 kind 和特征
function classifyArrow(img) {
    var minx = 9999, maxx = -1, miny = 9999, maxy = -1, cnt = 0;
    var step = 2;
    for (var y = 0; y < AR.height; y += step) {
        for (var x = 0; x < AR.width; x += step) {
            var c = images.pixel(img, AR.left + x, AR.top + y);
            if (isWhite(c)) {
                cnt++;
                if (x < minx) minx = x;
                if (x > maxx) maxx = x;
                if (y < miny) miny = y;
                if (y > maxy) maxy = y;
            }
        }
    }
    if (cnt < 50) return { kind: "none", px: cnt };
    if (cnt > 2000) return { kind: "offnav", px: cnt };   // 白点太多 = 没在导航界面（整片白地图）

    var bw = maxx - minx + 1;
    var bh = maxy - miny + 1;
    var ratio = bw / bh;

    // 顶部 25% 区域白像素的横向质心（0=最左 1=最右）
    var topLimit = miny + Math.round(bh * 0.25);
    var sumX = 0, nTop = 0;
    for (var y2 = miny; y2 <= topLimit; y2 += 1) {
        for (var x2 = minx; x2 <= maxx; x2 += 1) {
            if (isWhite(images.pixel(img, AR.left + x2, AR.top + y2))) {
                sumX += x2; nTop++;
            }
        }
    }
    var topcx = nTop > 0 ? (sumX / nTop - minx) / bw : 0.5;

    var kind;
    if (ratio < 0.7) kind = "straight";
    else if (topcx > 0.5) kind = "right";
    else kind = "left";

    return { kind: kind, ratio: ratio, topcx: topcx, px: cnt };
}

var KIND_CN = { straight: "直行", left: "左转", right: "右转", none: "未识别", offnav: "非导航" };

// 尝试读红绿灯倒计时（百度地图若以文字给出"红灯 12 秒"类提示）
// 说明：这一项未在真机验证过，读不到就返回 0，固件侧自动隐藏。
function readLight() {
    var res = { sec: 0, col: 0, src: "" };
    var nums = [], hints = [];
    var nodes = className("android.widget.TextView").find();
    for (var i = 0; i < nodes.length; i++) {
        var n = nodes[i], t = n.text();
        if (!t) continue;
        var m = t.match(/(红|绿)灯[^\d]{0,4}(\d{1,3})/);
        if (m) {
            res.col = (m[1] === "红") ? 1 : 2;
            res.sec = parseInt(m[2], 10);
            res.src = t;
            return res;
        }
        m = t.match(/(\d{1,3})\s*秒/);
        if (m) nums.push(parseInt(m[1], 10));
        if (/^红灯/.test(t) || t === "红") hints.push(1);
        if (/^绿灯/.test(t) || t === "绿") hints.push(2);
    }
    // 只有一个数字且恰好有红/绿提示时才认
    if (nums.length === 1 && hints.length === 1) {
        res.sec = nums[0];
        res.col = hints[0];
        res.src = "hint";
    }
    return res;
}

var OUT_FILE = "/sdcard/hud_out.txt";
files.write(OUT_FILE, "启动 " + new java.util.Date() + "\n");

function writeOut(s) {
    try { files.append(OUT_FILE, s + "\n"); } catch (e) { }
}

var lastKind = "none";      // 上一帧有效方向
var lastDist = null, lastRoad = null;

// ===== 发送 =====
var HUD_HOST = "10.114.172.139";   // 板子实际 IP（屏幕底部显示的那个；热点重启后可能变，改了要重推）
var T_MAP = { straight: 0, left: 1, right: 2 };
var lastSent = "";
var sentOk = 0, sentFail = 0;

// ===== GPS 车速 =====
function readSpeed() {
    try {
        var lm = context.getSystemService(android.content.Context.LOCATION_SERVICE);
        var loc = lm.getLastKnownLocation("gps");
        if (loc == null) loc = lm.getLastKnownLocation("network");
        if (loc && loc.hasSpeed()) {
            var v = Math.round(loc.getSpeed() * 3.6);
            if (v >= 0 && v < 200) return v;
        }
    } catch (e) { }
    return 0;
}

// ===== 从通知里抓歌名（需在系统设置里给 AutoJs6 开"通知使用权"）=====
var lastMusic = "";
events.observeNotification();
events.on("notification", function (n) { console.log("NOTI-ON pkg=" + (n.getPackageName() || "")); });
writeOut("NOTI observe 已注册");
events.onNotification(function (n) {
    try {
        var pkg = n.getPackageName() || "";
        /* 诊断：把所有通知原样记一份，查歌名到底在哪个字段 */
        console.log("NOTI pkg=" + pkg + " | title=" + (n.getTitle() || "") + " | text=" + (n.getText() || ""));
        if (/music|kugou|netease|spotify|qiy|tme|kuwo/i.test(pkg)) {
            writeOut("NOTI pkg=" + pkg + " | t=" + (n.getTitle() || "") + " | x=" + (n.getText() || ""));
            var t = n.getTitle();
            var tx = n.getText();
            if (t && String(t).length > 0) {
                lastMusic = tx ? (String(t) + " - " + String(tx)) : String(t);
            }
        }
    } catch (e) { }
});

// ===== 超速阈值：按路名自动选三档，改这三个数就行 =====
var LIMIT_EXPRESS  = 110;   // 高速 / 高架 / 快速路
var LIMIT_NATIONAL = 80;    // 国道 / 省道 / 县道（G/S/X 编号路）
var LIMIT_NORMAL   = 60;    // 市区道路
function pickLimit(road) {
    var r = road || "";
    if (/高速|高架|快速/.test(r)) return LIMIT_EXPRESS;
    if (/国道|省道|县道|环线|G\d{2,4}|S\d{2,4}|X\d{2,4}/i.test(r)) return LIMIT_NATIONAL;
    return LIMIT_NORMAL;
}

function send(kind, dist, road, tl, tc, spd) {
    var t = T_MAP[kind];
    if (t == null || dist == null || !road) return;
    var now = new java.util.Date();
    var lim = pickLimit(road);
    var url = "http://" + HUD_HOST + "/hud?t=" + t + "&d=" + dist +
              "&tl=" + (tl || 0) + "&tc=" + (tc || 0) +
              "&s=" + (spd || 0) + "&l=" + lim +
              "&mus=" + encodeURIComponent(lastMusic) +
              "&th=" + now.getHours() + "&tm=" + now.getMinutes() +
              "&r=" + encodeURIComponent(road);
    if (url === lastSent) return;                 // 内容没变就省一次请求
    try {
        var res = http.get(url, { timeout: 3000 });
        var code = (res == null) ? "null" : (res.statusCode || res.code || "?");
        lastSent = url;
        sentOk++;
        writeOut("SENT " + url + "  code=" + code);
    } catch (e) {
        sentFail++;
        writeOut("SEND_ERR " + e);
    }
}

function writeState(kind, dist, road, tl, tc) {
    try {
        files.write("/sdcard/hud_state.txt",
            "k=" + kind + "\nd=" + (dist == null ? -1 : dist) + "\nr=" + (road == null ? "" : road) +
            "\ntl=" + (tl || 0) + "\ntc=" + (tc || 0) + "\n");
    } catch (e) { }
}

var lastToast = 0;
var lastMsg = "";
var lastCycleStart = 0;

function mainLoop() {
while (true) {
    lastCycleStart = Date.now();
    var img = captureScreen();
    if (img == null) {
        sleep(500);
        continue;
    }
    var txt = readTexts();
    var arrow = classifyArrow(img);
    var light = readLight();

    var kind = null;
    if (arrow.kind === "offnav" || arrow.kind === "none") {
        kind = lastKind;                       // 瞬态丢帧：沿用上一帧
    } else {
        kind = arrow.kind;
        lastKind = kind;
    }
    if (txt.dist != null) lastDist = txt.dist;
    if (txt.road != null) lastRoad = txt.road;

    var msg = KIND_CN[kind] + " | " + lastDist + "米 | " + lastRoad +
              "\n灯 " + (light.sec > 0 ? ((light.col === 1 ? "红" : "绿") + light.sec + "s") : "-") +
              "\nr=" + (arrow.ratio == null ? "-" : arrow.ratio.toFixed(2)) +
              " cx=" + (arrow.topcx == null ? "-" : arrow.topcx.toFixed(2)) + " px=" + arrow.px +
              "  [" + arrow.kind + "]";
    /* toast 只在状态真的变了才弹，每轮都弹会拖慢循环 */
    var nowT = Date.now();
    if (msg !== lastMsg && nowT - lastToast > 1500) { lastMsg = msg; lastToast = nowT; toast(msg); }
    writeOut(new java.util.Date().toLocaleString() + "  " + msg.replace(/\n/g, "  ") +
             "  cyc=" + (nowT - lastCycleStart) + "ms");
    if (arrow.kind !== "offnav" && arrow.kind !== "none") {
        writeState(kind, lastDist, lastRoad, light.sec, light.col);
        send(kind, lastDist, lastRoad, light.sec, light.col, readSpeed());
    }
    var spent = Date.now() - lastCycleStart;
    sleep(spent < 300 ? 300 - spent : 0);      // 每轮最多约 0.3~0.6 秒
}
}

/* 轮询放子线程：主线程必须空出来，通知事件回调才进得来（AutoJs 事件走主线程） */
threads.start(function () {
    try { mainLoop(); } catch (e) { writeOut("LOOP_ERR " + e); }
});
while (true) sleep(1000);
