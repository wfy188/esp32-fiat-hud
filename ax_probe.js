// 快速导出当前界面所有文字（含 bounds）
auto.waitFor();
sleep(300);
var lines = [];
var nodes = className("android.widget.TextView").find();
for (var i = 0; i < nodes.size(); i++) {
    var o = nodes.get(i);
    var t = o.text() || "";
    if (t.length > 0) lines.push(t + "  @ " + o.bounds().toString());
}
files.write("/sdcard/ax_out.txt", "N=" + nodes.size() + "\n" + lines.join("\n") + "\n");
