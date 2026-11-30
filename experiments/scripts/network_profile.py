#!/usr/bin/env python3
"""Network conditions for the experiments with Toxiproxy (E3 network, E4 drops).

Toxiproxy sits between the phone and the API and adds delay, bandwidth limits and
cut connections. The phone talks to the proxy instead of the API:

    phone / emulator  ->  Toxiproxy on the Mac (port 8666)  ->  API (Mac or Windows PC, port 5000)

Install and start it once (free): `brew install toxiproxy`, then `toxiproxy-server`.
On the phone's tester screen set the server to http://10.0.2.2:8666 (emulator) or
http://<Mac Wi-Fi IP>:8666 (real phone), and pick the same profile name there so
each sync_log row says which network it ran on.

    python3 experiments/scripts/network_profile.py setup --upstream 192.168.1.20:5000
    python3 experiments/scripts/network_profile.py set 3G
    python3 experiments/scripts/network_profile.py drops --every 5 --down 1 --for 120   # E4
    python3 experiments/scripts/network_profile.py set none
    python3 experiments/scripts/network_profile.py status

Profiles (both directions; Toxiproxy bandwidth is in KB/s). Typical, not measured, values:
    4G : 50 ms +/- 10 ms latency, 1500 KB/s  (about 12 Mbit/s)
    3G : 200 ms +/- 50 ms latency, 200 KB/s  (about 1.6 Mbit/s)
    2G : 650 ms +/- 150 ms latency, 30 KB/s  (about 240 kbit/s, EDGE)
A limitation to state in the report: this is an emulated network on one Wi-Fi, not a
real cellular link (no radio wake-up time, no packet loss pattern of a real tower).

Python standard library only.
"""
import argparse
import json
import sys
import time
from typing import Any, Dict, List, Optional
from urllib import request as urlrequest
from urllib.error import HTTPError

PROXY = "littlebloom"

PROFILES: Dict[str, Dict[str, int]] = {
    "4G": {"latency": 50, "jitter": 10, "rate": 1500},
    "3G": {"latency": 200, "jitter": 50, "rate": 200},
    "2G": {"latency": 650, "jitter": 150, "rate": 30},
}


class Toxiproxy:
    def __init__(self, api: str) -> None:
        self.api = api.rstrip("/")

    def call(self, method: str, path: str, body: Any = None) -> Any:
        data = None if body is None else json.dumps(body).encode("utf-8")
        req = urlrequest.Request(self.api + path, data=data, method=method,
                                 headers={"Content-Type": "application/json"})
        with urlrequest.urlopen(req, timeout=10) as res:
            text = res.read().decode("utf-8")
            return json.loads(text) if text else None

    def setup(self, listen: str, upstream: str) -> Any:
        try:
            self.call("DELETE", "/proxies/" + PROXY)
        except HTTPError as e:
            if e.code != 404:
                raise
        return self.call("POST", "/proxies", {"name": PROXY, "listen": listen, "upstream": upstream, "enabled": True})

    def toxics(self) -> List[Dict[str, Any]]:
        return self.call("GET", "/proxies/%s/toxics" % PROXY) or []

    def clear(self) -> None:
        for toxic in self.toxics():
            self.call("DELETE", "/proxies/%s/toxics/%s" % (PROXY, toxic["name"]))

    def set_profile(self, name: str) -> List[str]:
        """Removes every toxic, then adds latency + bandwidth both ways."""
        self.clear()
        if name == "none":
            return []
        p = PROFILES[name]
        added = []
        for stream in ("upstream", "downstream"):
            for kind, attrs in (("latency", {"latency": p["latency"], "jitter": p["jitter"]}),
                                ("bandwidth", {"rate": p["rate"]})):
                toxic = "%s_%s" % (kind, stream)
                self.call("POST", "/proxies/%s/toxics" % PROXY,
                          {"name": toxic, "type": kind, "stream": stream, "toxicity": 1.0, "attributes": attrs})
                added.append(toxic)
        return added

    def enable(self, on: bool) -> None:
        self.call("POST", "/proxies/" + PROXY, {"enabled": on})

    def drops(self, every: float, down: float, duration: float, sleep=time.sleep, log=print) -> int:
        """E4: cut every connection for `down` s, every `every` s, for `duration` s.
        Disabling the proxy closes open connections, like a lost signal mid-sync."""
        cuts = 0
        elapsed = 0.0
        while elapsed + every <= duration:
            sleep(every - down)
            self.enable(False)
            cuts += 1
            log("cut %d at %.0f s" % (cuts, elapsed + every - down))
            sleep(down)
            self.enable(True)
            elapsed += every
        return cuts


def main(argv: Optional[List[str]] = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--api", default="http://localhost:8474", help="Toxiproxy's own API")
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("setup", help="create the proxy")
    s.add_argument("--listen", default="0.0.0.0:8666")
    s.add_argument("--upstream", required=True, help="API host:port, e.g. 192.168.1.20:5000")
    s = sub.add_parser("set", help="switch network profile")
    s.add_argument("profile", choices=sorted(PROFILES) + ["none"])
    s = sub.add_parser("drops", help="E4 connection drops")
    s.add_argument("--every", type=float, required=True, help="seconds between cuts (2, 5, 10)")
    s.add_argument("--down", type=float, default=1.0, help="seconds without connection per cut")
    s.add_argument("--for", dest="duration", type=float, default=120.0, help="total seconds")
    sub.add_parser("status")
    args = p.parse_args(argv)

    tp = Toxiproxy(args.api)
    if args.cmd == "setup":
        print(json.dumps(tp.setup(args.listen, args.upstream)))
    elif args.cmd == "set":
        print("toxics:", ", ".join(tp.set_profile(args.profile)) or "none")
    elif args.cmd == "drops":
        if args.down >= args.every:
            p.error("--down must be shorter than --every")
        print("%d cuts" % tp.drops(args.every, args.down, args.duration))
    else:
        print(json.dumps(tp.call("GET", "/proxies/" + PROXY), indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
