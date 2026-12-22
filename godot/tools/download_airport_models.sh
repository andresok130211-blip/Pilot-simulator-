#!/usr/bin/env bash
set -Eeuo pipefail

# Downloads only free GLB meshes for airport ground-service visuals.
# No source modules, HD editions, or external plugins are downloaded.

ROOT="$(cd -- "$(dirname -- "$0")/../.." && pwd)"
DEST="$ROOT/godot/assets/ground_services"
mkdir -p "$DEST"

set -- \
  "airstairs-truck-de0f4b|Airstairs Truck" \
  "aviation-fuel-tanker-truck-37ed29|Aviation Fuel Tanker Truck" \
  "baggage-tug-fb69f7|Baggage Tug" \
  "belt-loader-3d84fd|Belt Loader" \
  "catering-truck-496150|Catering Truck" \
  "pushback-tug-8eab46|Pushback Tug" \
  "towbarless-pushback-tug-989602|Towbarless Pushback Tug" \
  "airport-crash-tender-2422ba|Airport Crash Tender" \
  "ground-power-unit-326361|Ground Power Unit" \
  "apron-passenger-bus-c46aef|Apron Passenger Bus" \
  "de-icing-truck-36f09e|De-Icing Truck" \
  "follow-me-car-b3c6a5|Follow-Me Car"

tmp_file=""
cleanup() {
  if [[ -n "$tmp_file" && -f "$tmp_file" ]]; then
    rm -f -- "$tmp_file"
  fi
}
trap cleanup EXIT

for entry do
  IFS='|' read -r id name <<< "$entry"
  output="$DEST/$id.glb"

  if [[ -s "$output" ]] && [[ "$(LC_ALL=C head -c 4 "$output")" == "glTF" ]]; then
    printf 'Already present: %s\n' "$name"
    continue
  fi

  tmp_file="$(mktemp "$DEST/.$id.XXXXXX")"
  printf 'Downloading: %s\n' "$name"

  curl --fail --silent --show-error --location \
    --retry 4 --retry-all-errors --retry-delay 2 \
    --connect-timeout 20 --max-time 180 \
    --user-agent "Pilot-Simulator-asset-import/1.0" \
    "https://polyfork.dev/cdn/$id.glb" \
    --output "$tmp_file"

  magic="$(LC_ALL=C head -c 4 "$tmp_file" || true)"
  if [[ "$magic" != "glTF" ]]; then
    echo "ERROR: $id did not return a valid GLB (missing glTF header)." >&2
    exit 1
  fi

  bytes="$(wc -c < "$tmp_file" | tr -d '[:space:]')"
  if (( bytes < 1024 )); then
    echo "ERROR: $id is unexpectedly small ($bytes bytes)." >&2
    exit 1
  fi

  mv -- "$tmp_file" "$output"
  tmp_file=""
  printf 'Saved: %s (%s bytes)\n' "$output" "$bytes"
  sleep 1
done

printf '\nAirport GLB files are in: %s\n' "$DEST"
printf 'The game has not been changed to use these files yet; that integration is a separate step.\n'
