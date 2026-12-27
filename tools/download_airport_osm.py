#!/usr/bin/env python3
"""Download compact, offline airport surface layouts from OpenStreetMap.

Each airport is emitted as a separate Godot script and loaded on demand, keeping Android startup and memory use lower.
OSM attribution is displayed in-game and documented in godot/OSM_AIRPORT_DATA_LICENSE.md.
"""
from __future__ import annotations

import json
import math
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "src/js/data.js"
OUTPUT = ROOT / "godot/airport_osm_layout.gd"  # legacy source, consumed once during migration
OUTPUT_DIR = ROOT / "godot/airport_osm_layouts"
RADIUS_M = 5500.0
BATCH_SIZE = 4
REQUEST_TIMEOUT = 145
ENDPOINTS = (
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://overpass.nchc.org.tw/api/interpreter",
)
FIELDS = ("taxiways", "taxilanes", "aprons", "terminals", "hangars",
          "parking", "gates", "holding", "windsocks")
MAX_ITEMS = {
    "taxiways": 360, "taxilanes": 420, "aprons": 160,
    "terminals": 90, "hangars": 120, "parking": 420,
    "gates": 120, "holding": 100, "windsocks": 40,
}
USER_AGENT = "PilotSimulatorOfflineAirportData/1.0 (OpenStreetMap data; project asset builder)"


def airport_catalog() -> list[dict[str, Any]]:
    text = CATALOG.read_text(encoding="utf-8")
    start = text.find("const AIRPORTS = [")
    end = text.find("];", start)
    if start < 0 or end < 0:
        raise RuntimeError("Could not locate AIRPORTS catalogue in src/js/data.js")
    block = text[start:end]
    rows: list[dict[str, Any]] = []
    for line in block.splitlines():
        match = re.search(r"\bid:\s*'([A-Z0-9]+)'", line)
        if not match:
            continue
        lat = re.search(r"\blat:\s*(-?\d+(?:\.\d+)?)", line)
        lon = re.search(r"\blon:\s*(-?\d+(?:\.\d+)?)", line)
        if not lat or not lon:
            continue
        code = match.group(1)
        if code == "XIA":
            continue
        rows.append({"id": code, "lat": float(lat.group(1)), "lon": float(lon.group(1))})
    if len(rows) != 82:
        raise RuntimeError(f"Expected 82 real airports in the catalogue, found {len(rows)}")
    return rows


def _read_script_data(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8")
    marker = "const DATA :="
    start = text.find(marker)
    if start < 0:
        return {}
    start = text.find("{", start + len(marker))
    end = text.rfind("}")
    if start < 0 or end <= start:
        return {}
    try:
        value = json.loads(text[start:end + 1])
        return value if isinstance(value, dict) else {}
    except json.JSONDecodeError as exc:
        print(f"Warning: could not parse previous OSM data in {path.name}: {exc}", file=sys.stderr)
        return {}


def existing_layouts() -> dict[str, Any]:
    layouts: dict[str, Any] = {}
    legacy = _read_script_data(OUTPUT)
    layouts.update(legacy)
    if OUTPUT_DIR.exists():
        for path in sorted(OUTPUT_DIR.glob("*.gd")):
            value = _read_script_data(path)
            if value:
                layouts[path.stem] = value
    return layouts


def query_for(airports: list[dict[str, Any]]) -> str:
    clauses: list[str] = []
    for airport in airports:
        lat = f"{airport['lat']:.6f}"
        lon = f"{airport['lon']:.6f}"
        around = f"(around:{RADIUS_M:.0f},{lat},{lon})"
        clauses.append(
            f'nwr{around}["aeroway"~"^(taxiway|taxilane|apron|parking_position|gate|holding_position|windsock|terminal|hangar)$"];'
        )
        clauses.append(
            f'nwr{around}["building"~"^(terminal|hangar)$"];'
        )
    return "[out:json][timeout:120][maxsize:536870912];\n(\n" + "\n".join(clauses) + "\n);\nout body geom;"


def request_overpass(query: str, batch_number: int) -> dict[str, Any]:
    body = urllib.parse.urlencode({"data": query}).encode("utf-8")
    last_error: Exception | None = None
    for endpoint in ENDPOINTS:
        for attempt in range(3):
            request = urllib.request.Request(
                endpoint,
                data=body,
                headers={
                    "User-Agent": USER_AGENT,
                    "Content-Type": "application/x-www-form-urlencoded",
                    "Accept": "application/json",
                },
                method="POST",
            )
            try:
                with urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT) as response:
                    payload = json.loads(response.read().decode("utf-8"))
                if not isinstance(payload.get("elements"), list):
                    raise RuntimeError("Overpass response has no elements array")
                return payload
            except (urllib.error.URLError, urllib.error.HTTPError, TimeoutError,
                    json.JSONDecodeError, RuntimeError) as exc:
                last_error = exc
                wait = min(18, 3 * (attempt + 1))
                print(
                    f"Overpass batch {batch_number}: {endpoint} attempt {attempt + 1} "
                    f"failed ({exc}); retrying in {wait}s",
                    file=sys.stderr,
                    flush=True,
                )
                time.sleep(wait)
    raise RuntimeError(f"All Overpass endpoints failed for batch {batch_number}: {last_error}")


def point_distance_m(a: tuple[float, float], b: tuple[float, float]) -> float:
    lon_a, lat_a = a
    lon_b, lat_b = b
    mean_lat = math.radians((lat_a + lat_b) * 0.5)
    dx = (lon_b - lon_a) * 111320.0 * math.cos(mean_lat)
    dy = (lat_b - lat_a) * 110574.0
    return math.hypot(dx, dy)


def to_points(raw: list[dict[str, Any]]) -> list[tuple[float, float]]:
    out: list[tuple[float, float]] = []
    for point in raw:
        try:
            lon = float(point["lon"])
            lat = float(point["lat"])
        except (KeyError, TypeError, ValueError):
            continue
        if math.isfinite(lon) and math.isfinite(lat) and -180 <= lon <= 180 and -90 <= lat <= 90:
            out.append((lon, lat))
    return out


def join_relation_outer(element: dict[str, Any]) -> list[list[tuple[float, float]]]:
    members = element.get("members", [])
    chains: list[list[tuple[float, float]]] = []
    for member in members:
        if member.get("type") != "way" or member.get("role", "outer") not in ("outer", ""):
            continue
        points = to_points(member.get("geometry", []))
        if len(points) >= 2:
            chains.append(points)
    rings: list[list[tuple[float, float]]] = []
    while chains:
        chain = chains.pop(0)
        changed = True
        while changed and len(chain) >= 2:
            changed = False
            for index, other in enumerate(chains):
                if point_distance_m(chain[-1], other[0]) < 0.75:
                    chain.extend(other[1:])
                elif point_distance_m(chain[-1], other[-1]) < 0.75:
                    chain.extend(reversed(other[:-1]))
                elif point_distance_m(chain[0], other[-1]) < 0.75:
                    chain = other[:-1] + chain
                elif point_distance_m(chain[0], other[0]) < 0.75:
                    chain = list(reversed(other[1:])) + chain
                else:
                    continue
                chains.pop(index)
                changed = True
                break
        if len(chain) >= 4 and point_distance_m(chain[0], chain[-1]) < 1.5:
            if chain[0] != chain[-1]:
                chain.append(chain[0])
            rings.append(chain)
    return rings


def element_geometries(element: dict[str, Any]) -> list[list[tuple[float, float]]]:
    if element.get("type") == "node":
        return []
    geometry = to_points(element.get("geometry", []))
    if len(geometry) >= 2:
        return [geometry]
    return join_relation_outer(element)


def point_line_distance(point: tuple[float, float], a: tuple[float, float],
                        b: tuple[float, float], lat0: float) -> float:
    scale_x = 111320.0 * math.cos(math.radians(lat0))
    scale_y = 110574.0
    px, py = point[0] * scale_x, point[1] * scale_y
    ax, ay = a[0] * scale_x, a[1] * scale_y
    bx, by = b[0] * scale_x, b[1] * scale_y
    dx, dy = bx - ax, by - ay
    denominator = dx * dx + dy * dy
    if denominator <= 1e-12:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / denominator))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def simplify(points: list[tuple[float, float]], tolerance_m: float,
             closed: bool = False) -> list[list[float]]:
    if len(points) <= 2:
        return [[round(x, 6), round(y, 6)] for x, y in points]
    work = points[:-1] if closed and points[0] == points[-1] else points[:]
    if len(work) <= 3:
        result = work
    else:
        keep = {0, len(work) - 1}
        stack = [(0, len(work) - 1)]
        lat0 = sum(point[1] for point in work) / len(work)
        while stack:
            first, last = stack.pop()
            max_distance = tolerance_m
            selected = -1
            for index in range(first + 1, last):
                distance = point_line_distance(work[index], work[first], work[last], lat0)
                if distance > max_distance:
                    max_distance = distance
                    selected = index
            if selected >= 0:
                keep.add(selected)
                stack.append((first, selected))
                stack.append((selected, last))
        result = [work[index] for index in sorted(keep)]
    if closed and result and result[0] != result[-1]:
        result.append(result[0])
    if len(result) > 160:
        step = (len(result) - 1) / 159.0
        result = [result[min(len(result) - 1, int(round(i * step)))] for i in range(160)]
        if closed and result[0] != result[-1]:
            result[-1] = result[0]
    return [[round(x, 6), round(y, 6)] for x, y in result]


def parse_number(value: str | None) -> float | None:
    if not value:
        return None
    match = re.search(r"-?\d+(?:\.\d+)?", str(value).replace(",", "."))
    if not match:
        return None
    try:
        number = float(match.group(0))
    except ValueError:
        return None
    if not math.isfinite(number):
        return None
    return number


def height_m(tags: dict[str, str], fallback: float) -> float:
    raw = tags.get("height") or tags.get("building:height")
    value = parse_number(raw)
    if value is not None:
        if "ft" in str(raw).lower() or "'" in str(raw):
            value *= 0.3048
        return round(max(5.0, min(65.0, value)), 1)
    levels = parse_number(tags.get("building:levels"))
    if levels is not None:
        return round(max(5.0, min(65.0, levels * 3.5)), 1)
    return fallback


def closest_airport(points: list[tuple[float, float]], airports: list[dict[str, Any]]) -> tuple[str | None, float]:
    best_id: str | None = None
    best_distance = float("inf")
    for airport in airports:
        center = (airport["lon"], airport["lat"])
        distance = min((point_distance_m(point, center) for point in points), default=float("inf"))
        if distance < best_distance:
            best_distance = distance
            best_id = airport["id"]
    return best_id, best_distance


def new_layout() -> dict[str, Any]:
    return {field: [] for field in FIELDS}


def make_layouts(elements: list[dict[str, Any]], airports: list[dict[str, Any]],
                 osm_base: str) -> dict[str, dict[str, Any]]:
    output: dict[str, dict[str, Any]] = {}
    seen: set[tuple[str, str]] = set()
    for element in elements:
        tags = element.get("tags", {})
        if not isinstance(tags, dict):
            continue
        aeroway = str(tags.get("aeroway", "")).lower()
        building = str(tags.get("building", "")).lower()
        if not aeroway and building not in ("terminal", "hangar"):
            continue
        key = (str(element.get("type", "")), str(element.get("id", "")))
        if key in seen:
            continue
        seen.add(key)
        airport_points: list[tuple[float, float]]
        if element.get("type") == "node":
            try:
                airport_points = [(float(element["lon"]), float(element["lat"]))]
            except (KeyError, TypeError, ValueError):
                continue
        else:
            geometries = element_geometries(element)
            airport_points = [point for ring in geometries for point in ring]
            if not airport_points:
                continue
        airport_id, distance = closest_airport(airport_points, airports)
        if not airport_id or distance > RADIUS_M + 250.0:
            continue
        layout = output.setdefault(airport_id, {"osm_base": osm_base, **new_layout()})
        reference = str(tags.get("ref") or tags.get("name") or "")
        if element.get("type") == "node":
            point = airport_points[0]
            lon, lat = round(point[0], 6), round(point[1], 6)
            if aeroway == "gate":
                layout["gates"].append([reference, lon, lat])
            elif aeroway == "holding_position":
                layout["holding"].append([reference, lon, lat])
            elif aeroway == "windsock":
                layout["windsocks"].append([reference, lon, lat])
            continue

        for geometry in element_geometries(element):
            closed = len(geometry) >= 4 and point_distance_m(geometry[0], geometry[-1]) < 2.0
            coords = simplify(geometry, 1.15 if aeroway in ("taxiway", "taxilane") else 1.0,
                              closed=closed)
            if len(coords) < 2:
                continue
            if aeroway == "taxiway":
                width = parse_number(tags.get("width")) or 23.0
                layout["taxiways"].append([reference, round(max(8.0, min(65.0, width)), 1),
                                            str(tags.get("surface", "")), coords])
            elif aeroway == "taxilane":
                width = parse_number(tags.get("width")) or 15.0
                layout["taxilanes"].append([reference, round(max(8.0, min(40.0, width)), 1),
                                             str(tags.get("surface", "")), coords])
            elif aeroway == "apron" and closed and len(coords) >= 4:
                layout["aprons"].append(coords)
            elif aeroway == "parking_position" and len(coords) >= 2:
                layout["parking"].append([reference, coords])
            elif aeroway == "terminal" or building == "terminal":
                if closed and len(coords) >= 4:
                    layout["terminals"].append([reference or "Terminal",
                                                height_m(tags, 14.0), coords])
            elif aeroway == "hangar" or building == "hangar":
                if closed and len(coords) >= 4:
                    layout["hangars"].append([reference or "Hangar",
                                              height_m(tags, 10.0), coords])
    for layout in output.values():
        for field in FIELDS:
            rows = layout[field]
            if field in ("taxiways", "taxilanes"):
                rows.sort(key=lambda row: (str(row[0]), len(row[3])))
            elif field in ("terminals", "hangars"):
                rows.sort(key=lambda row: str(row[0]))
            elif field == "parking":
                rows.sort(key=lambda row: str(row[0]))
            rows[:] = rows[:MAX_ITEMS[field]]
    return output


def merge_preserving_existing(old: dict[str, Any], new: dict[str, Any]) -> dict[str, Any]:
    merged: dict[str, Any] = {}
    for airport_id in sorted(set(old) | set(new)):
        old_layout = old.get(airport_id, {})
        new_layout = new.get(airport_id, {})
        if not isinstance(old_layout, dict):
            old_layout = {}
        if not isinstance(new_layout, dict):
            new_layout = {}
        combined: dict[str, Any] = {
            "retrieved": datetime.now(timezone.utc).strftime("%Y-%m-%d"),
            "osm_base": str(new_layout.get("osm_base") or old_layout.get("osm_base") or ""),
        }
        for field in FIELDS:
            rows: list[Any] = []
            seen: set[str] = set()
            for item in list(old_layout.get(field, [])) + list(new_layout.get(field, [])):
                signature = json.dumps(item, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
                if signature in seen:
                    continue
                seen.add(signature)
                rows.append(item)
            combined[field] = rows[:MAX_ITEMS[field]]
        if any(combined[field] for field in FIELDS):
            merged[airport_id] = combined
    return merged


def main() -> None:
    airports = airport_catalog()
    previous = existing_layouts()
    downloaded: dict[str, dict[str, Any]] = {}
    failed_batches: list[tuple[int, str, str]] = []
    batches = [airports[i:i + BATCH_SIZE] for i in range(0, len(airports), BATCH_SIZE)]
    for batch_number, batch in enumerate(batches, start=1):
        ids = ", ".join(airport["id"] for airport in batch)
        print(f"[{batch_number}/{len(batches)}] Downloading airport ground geometry: {ids}", flush=True)
        try:
            payload = request_overpass(query_for(batch), batch_number)
        except RuntimeError as exc:
            failed_batches.append((batch_number, ids, str(exc)))
            print(f"    WARNING: keeping previous geometry for this batch and continuing: {exc}",
                  file=sys.stderr, flush=True)
            if batch_number < len(batches):
                time.sleep(1.4)
            continue
        osm_base = str(payload.get("osm3s", {}).get("timestamp_osm_base", ""))
        layouts = make_layouts(payload["elements"], airports, osm_base)
        downloaded.update(layouts)
        feature_count = sum(len(items) for layout in layouts.values() for items in layout.values()
                            if isinstance(items, list))
        print(f"    received {len(payload['elements'])} OSM elements; "
              f"{len(layouts)} airports contain mapped features ({feature_count} features)", flush=True)
        if batch_number < len(batches):
            time.sleep(1.4)

    merged = merge_preserving_existing(previous, downloaded)
    if len(merged) < 5:
        raise RuntimeError(f"Refusing to replace airport layouts: only {len(merged)} airports have geometry")
    if failed_batches:
        print(f"WARNING: {len(failed_batches)} batch(es) could not be refreshed; "
              "their previous offline layouts were retained.", file=sys.stderr, flush=True)
        for batch_number, ids, reason in failed_batches:
            print(f"  batch {batch_number}: {ids} — {reason}", file=sys.stderr, flush=True)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    total_bytes = 0
    for stale_path in OUTPUT_DIR.glob("*.gd"):
        if stale_path.stem not in merged:
            stale_path.unlink()
    for airport_id, layout in sorted(merged.items()):
        result = "extends RefCounted\n"
        result += "# Offline airport geometry from OpenStreetMap; see OSM_AIRPORT_DATA_LICENSE.md.\n"
        result += "# Coordinates are [longitude, latitude]. Loaded only when this airport is in view.\n"
        result += "const DATA := " + json.dumps(layout, ensure_ascii=False, indent=0, separators=(",", ":"), allow_nan=False) + "\n"
        output_path = OUTPUT_DIR / f"{airport_id}.gd"
        result_bytes = result.encode("utf-8")
        output_path.write_bytes(result_bytes)
        total_bytes += len(result_bytes)
    # Remove the old all-airports script after its contents have been merged.
    if OUTPUT.exists():
        OUTPUT.unlink()
    taxiways = sum(len(layout["taxiways"]) for layout in merged.values())
    taxilanes = sum(len(layout["taxilanes"]) for layout in merged.values())
    aprons = sum(len(layout["aprons"]) for layout in merged.values())
    buildings = sum(len(layout["terminals"]) + len(layout["hangars"]) for layout in merged.values())
    parking = sum(len(layout["parking"]) for layout in merged.values())
    print(f"Saved {len(merged)}/82 offline airport layouts: "
          f"{taxiways} taxiways, {taxilanes} taxilanes, {aprons} aprons, "
          f"{buildings} terminals/hangars, {parking} parking positions.")
    print(f"Wrote {len(merged)} per-airport scripts in {OUTPUT_DIR.relative_to(ROOT)} ({total_bytes:,} bytes total).")


if __name__ == "__main__":
    main()
