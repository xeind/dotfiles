#!/bin/bash
# Build the BLOOD rules in a temporary folder and compare them with the live
# karabiner.json and hyperdash/bindings.json. Never writes to the live files.
# Usage: bash blood/scripts/compare_outputs.sh

set -euo pipefail

PACKAGE="$(cd "$(dirname "$0")/.." && pwd)"
LIVE="$(dirname "$PACKAGE")"
BLOOD="$(command -v blood || echo "$HOME/.blood/bin/blood")"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir "$WORK/hyperdash"
(cd "$PACKAGE" && "$BLOOD" run -- "$WORK")

status=0
for file in karabiner.json hyperdash/bindings.json; do
  if diff <(jq -S . "$LIVE/$file") <(jq -S . "$WORK/$file"); then
    printf 'ok    %s matches\n' "$file"
  else
    printf 'FAIL  %s differs (< live, > BLOOD)\n' "$file"
    status=1
  fi
done
exit "$status"
