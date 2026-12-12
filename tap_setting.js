// 点侧边栏底部"设置"
auto.waitFor();
sleep(300);
var t = text("设置").findOnce();
if (t != null) { t.click(); files.write("/sdcard/ax_out.txt", "clicked 设置 " + t.bounds() + "\n"); }
else files.write("/sdcard/ax_out.txt", "not found\n");
sleep(1500);
var ns = className("android.widget.TextView").find();
var s = [];
for (var i = 0; i < ns.size(); i++) { var o = ns.get(i); var x = o.text(); if (x) s.push(x + " @ " + o.bounds()); }
files.append("/sdcard/ax_out.txt", s.join("\n") + "\n");
