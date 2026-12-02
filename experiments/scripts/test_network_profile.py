"""Tests for network_profile.py against a fake Toxiproxy API (no Toxiproxy needed)."""
import json
import os
import sys
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import network_profile as npf  # noqa: E402


class FakeToxiproxy(BaseHTTPRequestHandler):
    calls = []
    toxics = {}

    def _reply(self, status, body=None):
        data = b"" if body is None else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n)) if n else None

    def do_GET(self):
        self.calls.append(("GET", self.path, None))
        if self.path.endswith("/toxics"):
            return self._reply(200, list(self.toxics.values()))
        return self._reply(200, {"name": npf.PROXY})

    def do_POST(self):
        body = self._body()
        self.calls.append(("POST", self.path, body))
        if self.path.endswith("/toxics"):
            self.toxics[body["name"]] = body
        return self._reply(200, body)

    def do_DELETE(self):
        self.calls.append(("DELETE", self.path, None))
        name = self.path.rsplit("/", 1)[-1]
        if "/toxics/" in self.path:
            self.toxics.pop(name, None)
            return self._reply(204)
        return self._reply(404, {"error": "proxy not found"})

    def log_message(self, *args):
        pass


class NetworkProfileTest(unittest.TestCase):
    def setUp(self):
        FakeToxiproxy.calls = []
        FakeToxiproxy.toxics = {}
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), FakeToxiproxy)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.tp = npf.Toxiproxy("http://127.0.0.1:%d" % self.server.server_address[1])

    def tearDown(self):
        self.server.shutdown()

    def test_setup_creates_the_proxy_even_if_none_existed(self):
        self.tp.setup("0.0.0.0:8666", "192.168.1.20:5000")
        post = [c for c in FakeToxiproxy.calls if c[0] == "POST"][0]
        self.assertEqual(post[2], {"name": "littlebloom", "listen": "0.0.0.0:8666",
                                   "upstream": "192.168.1.20:5000", "enabled": True})

    def test_profile_sets_latency_and_bandwidth_both_ways(self):
        self.tp.set_profile("3G")
        t = FakeToxiproxy.toxics
        self.assertEqual(sorted(t), ["bandwidth_downstream", "bandwidth_upstream",
                                     "latency_downstream", "latency_upstream"])
        self.assertEqual(t["latency_downstream"]["attributes"], {"latency": 200, "jitter": 50})
        self.assertEqual(t["bandwidth_upstream"]["attributes"], {"rate": 200})

    def test_switching_profile_replaces_the_old_toxics(self):
        self.tp.set_profile("2G")
        self.tp.set_profile("4G")
        self.assertEqual(FakeToxiproxy.toxics["bandwidth_downstream"]["attributes"], {"rate": 1500})
        self.assertEqual(len(FakeToxiproxy.toxics), 4)
        self.tp.set_profile("none")
        self.assertEqual(FakeToxiproxy.toxics, {})

    def test_drops_cut_and_restore_on_schedule(self):
        slept = []
        cuts = self.tp.drops(every=5, down=1, duration=12, sleep=slept.append, log=lambda *_: None)
        self.assertEqual(cuts, 2)  # at 4 s and 9 s; a third would end after 12 s
        self.assertEqual(slept, [4, 1, 4, 1])
        enables = [c[2]["enabled"] for c in FakeToxiproxy.calls if c[1] == "/proxies/littlebloom"]
        self.assertEqual(enables, [False, True, False, True])


if __name__ == "__main__":
    unittest.main()
