"""Pack a pinned GeoBoundaries/DataMeet snapshot into a small offline app asset.

Pass the ADM1 simplified GeoJSON downloaded from the source in
assets/geography/ATTRIBUTION.md. No build-time network call is needed.
"""
import base64
import hashlib
import json
from pathlib import Path
import sys

SHA256 = "c9a7c06e804b1c9693953d2be6375f26f452ba5ae799a9d407641bcd71b3f2f5"
SCALE = 100_000
DISPLAY = {
    "Andaman & Nicobar": "Andaman and Nicobar Islands",
    "Jammu & Kashmir": "Jammu and Kashmir",
}


def ring_bytes(ring):
    """Round to 5 decimals, then use signed delta varints in x/y order."""
    previous = (0, 0)
    encoded = bytearray()
    for lon, lat in ring:
        point = (round(lon * SCALE), round(lat * SCALE))
        if point == previous:
            continue
        for current, prior in zip(point, previous):
            delta = current - prior
            value = 2 * delta if delta >= 0 else -2 * delta - 1
            while value >= 128:
                encoded.append((value & 127) | 128)
                value >>= 7
            encoded.append(value)
        previous = point
    return base64.b64encode(encoded).decode("ascii")


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("Pass the pinned simplified GeoJSON file.")
    raw = Path(sys.argv[1]).read_bytes()
    if hashlib.sha256(raw).hexdigest() != SHA256:
        raise SystemExit("The boundary snapshot does not match the reviewed hash.")
    src = json.loads(raw)
    areas = {}
    for item in src["features"]:
        name = item["properties"]["shapeName"]
        name = DISPLAY.get(name, name)
        geometry = item["geometry"]
        polygons = geometry["coordinates"]
        if geometry["type"] == "Polygon":
            polygons = [polygons]
        else:
            assert geometry["type"] == "MultiPolygon"
        assert name not in areas and polygons
        areas[name] = [[ring_bytes(ring) for ring in polygon] for polygon in polygons]
    assert len(areas) == 36
    output = Path(__file__).resolve().parents[1] / "assets/geography/india-adm1.json"
    output.write_text(json.dumps(areas, separators=(",", ":"), sort_keys=True) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
