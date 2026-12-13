"""Bangun assets/fallback.json: salinan data MAGMA (lewat proxy SIGAP) untuk dipakai
aplikasi ketika server tidak terjangkau dan belum ada cache di HP.

Jalankan: python tool/build_fallback.py [URL_API]
"""
import json
import sys
import time
import urllib.request
from pathlib import Path

API = sys.argv[1] if len(sys.argv) > 1 else "https://sigap-api-six.vercel.app"
OUT = Path(__file__).resolve().parent.parent / "assets" / "fallback.json"


def get(path):
    with urllib.request.urlopen(API + path, timeout=30) as r:
        return json.load(r)


vol = get("/api/volcanoes")
items = []
for v in vol["data"]:
    item = {
        "code": v["code"],
        "name": v["name"],
        "lat": v["lat"],
        "lng": v["lng"],
        "level": v["level"],
        "level_since": v.get("level_since"),
        "danger_km": None,
        "recommendation": None,
        "report_date": None,
    }
    if v["level"] >= 2:
        try:
            rep = get(f"/api/volcanoes/{v['code']}/report")["data"]
            item["danger_km"] = rep.get("danger_distance_km")
            item["recommendation"] = rep.get("recommendation")
            item["report_date"] = rep.get("report_date")
        except Exception as e:  # laporan opsional
            print("lewati laporan", v["code"], e)
        time.sleep(1.2)
    items.append(item)

OUT.write_text(
    json.dumps(
        {
            "source": "MAGMA Indonesia, PVMBG (salinan lewat SIGAP API)",
            "fetched_at": vol["meta"]["fetched_at"],
            "volcanoes": items,
        },
        ensure_ascii=False,
        indent=1,
    ),
    encoding="utf-8",
)
print("tulis", OUT, len(items), "gunung,", sum(1 for i in items if i["danger_km"]), "dengan radius")
