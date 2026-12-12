// 最小通知测试：只监听通知，不做其它任何事（验证 AutoJs6 通知事件在本机是否可用）
auto.waitFor();
files.write("/sdcard/noti_only.txt", "start " + new java.util.Date() + "\n");

events.observeNotification();
events.onNotification(function (n) {
    files.append("/sdcard/noti_only.txt",
        "pkg=" + n.getPackageName() + " | title=" + n.getTitle() + " | text=" + n.getText() + "\n");
});

while (true) sleep(1000);
