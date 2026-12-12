// 探测：AutoJs6 能否读 /proc/net/arp，以及手机各网卡地址
auto.waitFor();
var out = [];
try { out.push("ARP:\n" + files.read("/proc/net/arp")); } catch (e) { out.push("ARP_ERR " + e); }
try {
    var ifs = java.net.NetworkInterface.getNetworkInterfaces();
    while (ifs.hasMoreElements()) {
        var ni = ifs.nextElement();
        var ads = ni.getInetAddresses();
        while (ads.hasMoreElements()) {
            var a = ads.nextElement();
            out.push(ni.getName() + " = " + a.getHostAddress());
        }
    }
} catch (e2) { out.push("IF_ERR " + e2); }
files.write("/sdcard/ax_out.txt", out.join("\n") + "\n");
