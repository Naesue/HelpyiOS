#!/usr/bin/env bash
# The suite the epic's child gate (task-child-gate.sh) runs. This PC has no Swift toolchain,
# so the Swift tests only ever run in CI: the gate requires a green CI run of this exact commit.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

node scripts/check-helpy-bridge.mjs "${HELPY_VAULT:-$HOME/Documents/o1.Projets/Personnels/Helpy/vault}"

sha=$(git rev-parse HEAD)
branch=$(git branch --show-current)
passed=$(gh run list --workflow build.yml --commit "$sha" --json status,conclusion \
  --jq '[.[] | select(.status == "completed" and .conclusion == "success")] | length')

if [ "$passed" -eq 0 ]; then
  echo "no successful build.yml run for $sha. Make one:" >&2
  echo "  git push -u origin HEAD && gh workflow run build.yml --ref $branch" >&2
  echo "  gh run watch   # then run tests/run.sh again" >&2
  exit 1
fi
echo "build.yml is green for $sha"
