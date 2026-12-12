/* 诊断用：把收到的所有通知（包名 + 标题 + 正文）写到 /sdcard/noti_debug.txt
   用来查清音乐 App 到底发了什么通知、歌名在哪个字段 */
"auto";

files.write("/sdcard/noti_debug.txt", "开始 " + new java.util.Date() + "\n");

events.observeNotification();
events.onNotification(function (n) {
    try {
        var pkg = n.getPackageName() || "";
        var t = n.getTitle();
        var tx = n.getText();
        var sub = "";
        try { sub = n.getSubText() || ""; } catch (e) { }
        files.append("/sdcard/noti_debug.txt",
            new java.util.Date().toLocaleString() + "  pkg=" + pkg +
            " | title=" + (t || "") +
            " | text=" + (tx || "") +
            " | sub=" + sub + "\n");
    } catch (e) {
        files.append("/sdcard/noti_debug.txt", "ERR " + e + "\n");
    }
});

toast("通知记录中…");
while (true) {
    sleep(1000);
}
