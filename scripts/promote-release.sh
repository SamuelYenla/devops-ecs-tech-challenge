#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || ! "$1" =~ ^[0-9a-fA-F]{40}$ ]]; then
  echo "Usage: $0 <full-40-character-git-commit-sha>" >&2
  exit 2
fi

git_sha="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
manifest="deploy/ecs-images.json"

if [[ ! -f "$manifest" ]]; then
  echo "Run this script from the repository root; $manifest was not found." >&2
  exit 1
fi

python3 - "$manifest" "$git_sha" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
tag = f"git-{sys.argv[2]}"
data = json.loads(path.read_text())
data["images"]["frontend"] = tag
data["images"]["backend"] = tag
path.write_text(json.dumps(data, indent=2) + "\n")
PY

echo "Updated $manifest to $git_sha for frontend and backend."
echo "Review the diff, commit this manifest change, and merge it to main to deploy."
