#!/usr/bin/env bash
# Regenerate obstacle GLBs, previews, and reference JSON from Forma sources.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/models/forma/obstacles"
OUT="$ROOT/assets/obstacles"
PREVIEW="$ROOT/docs/previews/obstacles"
BUDGETS="$ROOT/tools/obstacle_budgets.tsv"

if ! command -v forma >/dev/null 2>&1; then
  echo "error: forma is not installed or not on PATH" >&2
  exit 1
fi

mkdir -p "$OUT" "$PREVIEW"

shopt -s nullglob
sources=("$SRC"/*.forma)
shopt -u nullglob

if [ ${#sources[@]} -eq 0 ]; then
  echo "error: no .forma sources found in $SRC" >&2
  exit 1
fi

failed=0
printf '%-30s %8s %8s %8s %8s %8s\n' "asset" "width" "depth" "height" "tris" "size"
printf '%-30s %8s %8s %8s %8s %8s\n' "-----" "-----" "-----" "------" "----" "----"

for src in "${sources[@]}"; do
  name="$(basename "$src" .forma)"
  json="$PREVIEW/$name.json"

  if ! forma eval --strict --scene --unit m \
      --out "$OUT/$name.glb" \
      --render "$PREVIEW/$name.png" \
      --draw "$PREVIEW/$name.svg" \
      --json "$src" >"$json"; then
    echo "FAIL $name (forma eval)" >&2
    failed=1
    continue
  fi

  if ! python3 - "$json" "$name" "$OUT/$name.glb" "$BUDGETS" <<'PY'
import json
import os
import sys

path, name, glb_path, budgets_path = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
with open(path, encoding="utf-8") as handle:
    data = json.load(handle)

budgets = {}
with open(budgets_path, encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 3:
            print(f"FAIL budgets: malformed line '{line}'", file=sys.stderr)
            sys.exit(1)
        budgets[parts[0]] = (int(parts[1]), int(parts[2]))

if not data.get("ok"):
    print(f"FAIL {name}: {data.get('error', 'unknown forma error')}", file=sys.stderr)
    sys.exit(1)

parts = data.get("parts", {})
if not parts:
    print(f"FAIL {name}: no parts exported", file=sys.stderr)
    sys.exit(1)

minimum = [float("inf")] * 3
maximum = [float("-inf")] * 3
tris = 0
for part_name, part in parts.items():
    if not part.get("watertight", False):
        print(f"FAIL {name}/{part_name}: not watertight", file=sys.stderr)
        sys.exit(1)
    if part.get("non_manifold_edges", 0) or part.get("non_manifold_verts", 0):
        print(f"FAIL {name}/{part_name}: non-manifold geometry", file=sys.stderr)
        sys.exit(1)
    tris += int(part.get("tris", 0))
    for axis in range(3):
        minimum[axis] = min(minimum[axis], float(part["bbox_min"][axis]))
        maximum[axis] = max(maximum[axis], float(part["bbox_max"][axis]))

size = [maximum[i] - minimum[i] for i in range(3)]
size_bytes = 0
try:
    size_bytes = os.path.getsize(glb_path)
except OSError:
    pass

if name not in budgets:
    print(f"FAIL {name}: no budget row in {budgets_path}", file=sys.stderr)
    sys.exit(1)
max_tris, max_bytes = budgets[name]
if tris > max_tris:
    print(f"FAIL {name}: {tris} triangles exceeds budget {max_tris}", file=sys.stderr)
    sys.exit(1)
if size_bytes > max_bytes:
    print(f"FAIL {name}: {size_bytes} bytes exceeds budget {max_bytes}", file=sys.stderr)
    sys.exit(1)

print(
    f"{name:<30} {size[0]:8.2f} {size[1]:8.2f} {size[2]:8.2f} {tris:8d} {size_bytes:8d}"
)
PY
  then
    failed=1
  fi
done

if [ "$failed" -ne 0 ]; then
  echo "" >&2
  echo "One or more obstacles failed. See messages above." >&2
  exit 1
fi

echo ""
echo "Obstacle build complete: ${#sources[@]} asset(s) exported to assets/obstacles/."
