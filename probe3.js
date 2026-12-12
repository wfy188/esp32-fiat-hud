// 探测：requestScreenCapture 弹窗长什么样，能否用无障碍自动点掉
files.write("/sdcard/ax_out.txt", "START\n");
threads.start(function () {
    for (var i = 0; i < 14; i++) {
        sleep(700);
        try {
            var ns = classNameMatches(/.*/).find();
            var s = [];
            for (var k = 0; k < ns.size(); k++) {
                var o = ns.get(k);
                var t = o.text() || "";
                var d = o.desc() || "";
                if (t.length > 0 || d.length > 0) s.push(o.className() + " | " + t + " | " + d + " | " + o.bounds().toString());
            }
            files.append("/sdcard/ax_out.txt", "== i=" + i + " n=" + ns.size() + "\n" + s.join("\n") + "\n");
        } catch (e) { files.append("/sdcard/ax_out.txt", "E " + e + "\n"); }
    }
});
sleep(1500);
var ok = requestScreenCapture(false);
files.append("/sdcard/ax_out.txt", "CAP=" + ok + "\n");
sleep(9000);
