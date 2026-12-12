# 假 ESP32：接收手机发来的 /hud 请求，落到 hud_recv.log
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlparse, parse_qs, unquote
import datetime, os

LOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hud_recv.log")


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        d = {k: unquote(v[0]) for k, v in q.items()}
        line = "[{}] {}  t={} d={} l={} r={} s={}".format(
            datetime.datetime.now().strftime("%H:%M:%S"), u.path,
            d.get("t"), d.get("d"), d.get("l"), d.get("r"), d.get("s"))
        with open(LOG, "a", encoding="utf-8") as f:
            f.write(line + "\n")
        print(line, flush=True)
        body = b"ok"
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    open(LOG, "w", encoding="utf-8").close()
    print("serving on 0.0.0.0:8080 ->", LOG, flush=True)
    HTTPServer(("0.0.0.0", 8080), H).serve_forever()
